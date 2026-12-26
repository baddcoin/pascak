unit pascak_signal;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  {$IFDEF UNIX} BaseUnix, {$ENDIF}
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_vm_instruction_types,
  pascak_runtime_globals;

{ Registrasi native signal (signal.*, onShutdown) ke environment engine.
  Di-wire otomatis via initialization di bawah. }
procedure InitSignalNatives(Env: TSymbolTable);

implementation

var
  GSignalPendingINT: LongInt = 0;
  GSignalPendingTERM: LongInt = 0;
  GSignalCallbackINT: TValueList = nil;
  GSignalCallbackTERM: TValueList = nil;
  GSignalLock: TCriticalSection = nil;
  GSignalInstalled: Boolean = False;
  GShutdownHooks: TValueList = nil;
  GShutdownLock: TCriticalSection = nil;
  GShutdownRunning: LongInt = 0;

procedure HandleSigIntCdecl(sig: cint); cdecl;
begin
  // async-signal-safe: hanya atomic write
  InterlockedExchange(GSignalPendingINT, 1);
end;

procedure HandleSigTermCdecl(sig: cint); cdecl;
begin
  InterlockedExchange(GSignalPendingTERM, 1);
end;

procedure InstallSignalHandlers;
begin
  if GSignalInstalled then Exit;
  {$IFDEF UNIX}
  fpSignal(SIGINT, @HandleSigIntCdecl);
  fpSignal(SIGTERM, @HandleSigTermCdecl);
  {$ENDIF}
  GSignalInstalled := True;
end;

function InvokeSignalCallbacks(Cbs: TValueList; const SigName: string;
  CallEnv: TSymbolTable): Boolean;
var
  i: Integer;
  Snapshot: TValueList;
  Cb: TValue;
  MiniVM: TVM;
  TmpChunk: TChunk;
  Res: TValue;
begin
  Result := False;
  if (not Assigned(Cbs)) or (Cbs.Count = 0) then Exit;

  Snapshot := TValueList.Create(True);
  try
    GSignalLock.Acquire;
    try
      for i := 0 to Cbs.Count - 1 do
        Snapshot.Add(Cbs[i].Clone);
    finally
      GSignalLock.Release;
    end;

    for i := 0 to Snapshot.Count - 1 do
    begin
      Cb := Snapshot[i];
      MiniVM := nil;
      TmpChunk := nil;
      Res := nil;
      try
        if Assigned(Cb.ClosureEnv) then
          MiniVM := TVM.Create(Cb.ClosureEnv)
        else if Assigned(CallEnv) then
          MiniVM := TVM.Create(CallEnv.GetGlobal)
        else
          MiniVM := TVM.Create(nil);
        TmpChunk := TChunk.Create;
        TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(Cb.Clone));
        TmpChunk.AddInstruction(opcCall, 0);
        TmpChunk.AddInstruction(opcReturn);
        Res := MiniVM.Run(TmpChunk);
        if Assigned(Res) then Res.Free;
      except
        on E: Exception do
        begin
          if Assigned(IOLock) then
          begin
            IOLock.Acquire;
            try Writeln(ErrOutput, '[signal] handler error: ', E.Message);
            finally IOLock.Release; end;
          end;
        end;
      end;
      if Assigned(TmpChunk) then TmpChunk.Free;
      if Assigned(MiniVM) then MiniVM.Free;
    end;
  finally
    Snapshot.Free;
  end;
  Result := True;
end;

procedure CheckPendingSignals(CallEnv: TSymbolTable);
var E: EScriptFatalError;
begin
  if InterlockedExchange(GSignalPendingINT, 0) = 1 then
  begin
    if not InvokeSignalCallbacks(GSignalCallbackINT, 'SIGINT', CallEnv) then
    begin
      E := EScriptFatalError.Create('Interrupted by SIGINT');
      E.ExitCode := 130;
      raise E;
    end;
  end;

  if InterlockedExchange(GSignalPendingTERM, 0) = 1 then
  begin
    if not InvokeSignalCallbacks(GSignalCallbackTERM, 'SIGTERM', CallEnv) then
    begin
      E := EScriptFatalError.Create('Terminated by SIGTERM');
      E.ExitCode := 143;
      raise E;
    end;
  end;
end;

function Native_OnShutdown(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Cb: TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtFunction) then
  begin
    errMSG.callerror(139, 'onShutdown(fn) butuh 1 argumen fungsi',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Cb := TValue(Args[0]);
  if not Assigned(GShutdownLock) then Exit(TValue.CreateBool(False));
  GShutdownLock.Acquire;
  try
    GShutdownHooks.Add(Cb.Clone);
  finally
    GShutdownLock.Release;
  end;
  Result := TValue.CreateBool(True);
end;

procedure RunShutdownHooks(CallEnv: TSymbolTable);
var
  i, HookCount: Integer;
  Cb: TValue;
  MiniVM: TVM;
  TmpChunk: TChunk;
  Res: TValue;
  StartTime: QWord;
  TimedOut: Boolean;
begin
  if not Assigned(GShutdownHooks) or not Assigned(GShutdownLock) then Exit;
  if InterlockedCompareExchange(GShutdownRunning, 1, 0) <> 0 then Exit;

  GShutdownLock.Acquire;
  try HookCount := GShutdownHooks.Count;
  finally GShutdownLock.Release; end;
  if HookCount = 0 then Exit;

  if Assigned(IOLock) then
  begin
    IOLock.Acquire;
    try Writeln('[shutdown] running ', HookCount, ' hook(s)');
    finally IOLock.Release; end;
  end;

  for i := HookCount - 1 downto 0 do
  begin
    Cb := nil;
    GShutdownLock.Acquire;
    try
      if i < GShutdownHooks.Count then Cb := GShutdownHooks[i];
    finally GShutdownLock.Release; end;
    if not Assigned(Cb) then Continue;

    MiniVM := nil; TmpChunk := nil; Res := nil;
    TimedOut := False;
    StartTime := GetTickCount64;
    try
      if Assigned(Cb.ClosureEnv) then MiniVM := TVM.Create(Cb.ClosureEnv)
      else if Assigned(CallEnv) then MiniVM := TVM.Create(CallEnv.GetGlobal)
      else MiniVM := TVM.Create(nil);
      MiniVM.MaxExecutionTimeMs := 5000;

      TmpChunk := TChunk.Create;
      TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(Cb.Clone));
      TmpChunk.AddInstruction(opcCall, 0);
      TmpChunk.AddInstruction(opcReturn);
      Res := MiniVM.Run(TmpChunk);
      if Assigned(Res) then Res.Free;
    except
      on E: Exception do
      begin
        if (GetTickCount64 - StartTime) >= 5000 then TimedOut := True;
        if Assigned(IOLock) then
        begin
          IOLock.Acquire;
          try
            if TimedOut then
              Writeln(ErrOutput, '[shutdown] hook timeout (5s)')
            else
              Writeln(ErrOutput, '[shutdown] hook error: ', E.Message);
          finally IOLock.Release; end;
        end;
      end;
    end;
    if Assigned(TmpChunk) then TmpChunk.Free;
    if Assigned(MiniVM) then MiniVM.Free;
  end;

  InterlockedExchange(GShutdownRunning, 0);
end;

function Native_SignalOn(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SigName: string;
  Cb: TValue;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtFunction) then
  begin
    errMSG.callerror(140, 'signal.on("SIGINT"|"SIGTERM", fn)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  SigName := UpperCase(Trim(TValue(Args[0]).StrVal));
  Cb := TValue(Args[1]);

  InstallSignalHandlers;

  GSignalLock.Acquire;
  try
    if SigName = 'SIGINT' then
      GSignalCallbackINT.Add(Cb.Clone)
    else if SigName = 'SIGTERM' then
      GSignalCallbackTERM.Add(Cb.Clone)
    else
    begin
      errMSG.callerror(144, 'signal.on: signal tidak didukung — ' + SigName,
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateBool(False));
    end;
  finally
    GSignalLock.Release;
  end;
  Result := TValue.CreateBool(True);
end;

function Native_SignalOff(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var SigName: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'signal.off("SIGINT"|"SIGTERM")', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  SigName := UpperCase(Trim(TValue(Args[0]).StrVal));
  GSignalLock.Acquire;
  try
    if SigName = 'SIGINT' then
      GSignalCallbackINT.Clear
    else if SigName = 'SIGTERM' then
      GSignalCallbackTERM.Clear
    else
      Exit(TValue.CreateBool(False));
  finally
    GSignalLock.Release;
  end;
  Result := TValue.CreateBool(True);
end;

function Native_SignalRaise(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var SigName: string; Sig: cint;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'signal.raise("SIGINT"|"SIGTERM")', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  SigName := UpperCase(Trim(TValue(Args[0]).StrVal));
  {$IFDEF UNIX}
  if SigName = 'SIGINT' then Sig := SIGINT
  else if SigName = 'SIGTERM' then Sig := SIGTERM
  else begin
    errMSG.callerror(144, 'signal.raise: signal tidak didukung — ' + SigName,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  fpKill(fpGetPid, Sig);
  {$ENDIF}
  Result := TValue.CreateBool(True);
end;

procedure InitSignalNatives(Env: TSymbolTable);
var
  SignalDef: TTypeDefinition;
  SignalInst: TInstanceValue;
begin
  // Lazy init globals
  if not Assigned(GSignalLock) then
    GSignalLock := TCriticalSection.Create;
  if not Assigned(GSignalCallbackINT) then
    GSignalCallbackINT := TValueList.Create(True);
  if not Assigned(GSignalCallbackTERM) then
    GSignalCallbackTERM := TValueList.Create(True);
  if not Assigned(GShutdownHooks) then
    GShutdownHooks := TValueList.Create(True);
  if not Assigned(GShutdownLock) then
    GShutdownLock := TCriticalSection.Create;

  SignalDef := TTypeDefinition.Create('SignalLib', tkClass);
  SignalDef.Methods.Add('on',    TVMFunction.Create);
  SignalDef.Methods.Add('off',   TVMFunction.Create);
  SignalDef.Methods.Add('raise', TVMFunction.Create);

  SignalInst := TInstanceValue.Create(SignalDef);
  SignalInst.Members.DefineVar('on',    TValue.CreateNative(@Native_SignalOn));
  SignalInst.Members.DefineVar('off',   TValue.CreateNative(@Native_SignalOff));
  SignalInst.Members.DefineVar('raise', TValue.CreateNative(@Native_SignalRaise));

  Env.DefineVar('signal', TValue.CreateObj(SignalInst));
  Env.DefineVar('onShutdown', TValue.CreateNative(@Native_OnShutdown), true);
end;

initialization
  pascak_engine.RegisterSignalNatives := @InitSignalNatives;
  pascak_engine.CheckPendingSignalsHook := @CheckPendingSignals;
  pascak_engine.RunShutdownHooksHook := @RunShutdownHooks;

finalization
  if Assigned(GSignalLock) then
  begin
    try GSignalLock.Free; except end;
    GSignalLock := nil;
  end;
  if Assigned(GSignalCallbackINT) then
  begin
    try GSignalCallbackINT.Free; except end;
    GSignalCallbackINT := nil;
  end;
  if Assigned(GSignalCallbackTERM) then
  begin
    try GSignalCallbackTERM.Free; except end;
    GSignalCallbackTERM := nil;
  end;
  if Assigned(GShutdownHooks) then
  begin
    try GShutdownHooks.Free; except end;
    GShutdownHooks := nil;
  end;
  if Assigned(GShutdownLock) then
  begin
    try GShutdownLock.Free; except end;
    GShutdownLock := nil;
  end;
end.