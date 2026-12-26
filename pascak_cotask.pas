unit pascak_cotask;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, fgl, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_vm_instruction_types,
  pascak_ws_server;

type
  PCoTask = ^TCoTask;
  TCoTask = record
    TaskID: Int64;
    VM: Pointer;
    State: Integer;
    WakeAt: QWord;
    FinalValue: TValue;
    ErrorMsg: string;
    Callback: TValue;
    Priority: Integer;
  end;

{ Registration via hook — called from initNativeCode }
procedure InitCoTaskNatives(Env: TSymbolTable);

{ Scheduler tick — called from TEventLoop.RunLoop/TickOnce via hook }
procedure TickCoTasks;

implementation

var
  GCoTasks: specialize TFPGMap<Int64, PCoTask> = nil;
  GCoTaskCounter: Int64 = 0;
  GCoTaskLock: TCriticalSection = nil;

procedure EnsureCoTaskInit;
begin
  if not Assigned(GCoTaskLock) then
  begin
    GCoTaskLock := TCriticalSection.Create;
    GCoTasks := specialize TFPGMap<Int64, PCoTask>.Create;
    GCoTasks.Sorted := True;
  end;
end;

function CoTaskFind(TID: Int64): PCoTask;
var
  Idx: Integer;
begin
  Result := nil;
  if not Assigned(GCoTasks) then Exit;
  Idx := GCoTasks.IndexOf(TID);
  if Idx >= 0 then Result := GCoTasks.Data[Idx];
end;

procedure CoTaskFree(T: PCoTask);
begin
  if not Assigned(T) then Exit;
  if Assigned(T^.VM) then
  begin
    try TVM(T^.VM).Free; except end;
    T^.VM := nil;
  end;
  if Assigned(T^.FinalValue) then
  begin
    T^.FinalValue.Free;
    T^.FinalValue := nil;
  end;
  if Assigned(T^.Callback) then
  begin
    T^.Callback.Free;
    T^.Callback := nil;
  end;
  Dispose(T);
end;

procedure CoTaskUnregister(TID: Int64);
var
  Idx: Integer;
begin
  if not Assigned(GCoTasks) then Exit;
  Idx := GCoTasks.IndexOf(TID);
  if Idx >= 0 then GCoTasks.Delete(Idx);
end;

procedure TickCoTasks;
var
  ReadyIDs: array of Int64;
  ReadyPriorities: array of Integer;
  TmpID: Int64;
  TmpP: Integer;
  i, j: Integer;
  T: PCoTask;
  VM: TVM;
  Res, SleepVal: TValue;
  NowTick: QWord;
  SleepMs: Integer;
  SavedCallback, SavedFinal, CbArg: TValue;
begin
  if not Assigned(GCoTasks) then Exit;

  // Phase 1: Collect ready tasks (state=0 pending / state=2 sleeping expired)
  NowTick := GetTickCount64;
  SetLength(ReadyIDs, 0);
  SetLength(ReadyPriorities, 0);

  GCoTaskLock.Acquire;
  try
    for i := 0 to GCoTasks.Count - 1 do
    begin
      T := GCoTasks.Data[i];
      if not Assigned(T) then Continue;
      if (T^.State = 0) or (T^.State = 2) then
      begin
        if NowTick >= T^.WakeAt then
        begin
          T^.State := 1;
          SetLength(ReadyIDs, Length(ReadyIDs) + 1);
          SetLength(ReadyPriorities, Length(ReadyPriorities) + 1);
          ReadyIDs[High(ReadyIDs)] := T^.TaskID;
          ReadyPriorities[High(ReadyPriorities)] := T^.Priority;
        end;
      end;
    end;
  finally
    GCoTaskLock.Release;
  end;

  if Length(ReadyIDs) = 0 then Exit;

  // Phase 2: Sort by priority descending
  for i := 0 to High(ReadyIDs) - 1 do
  begin
    for j := i + 1 to High(ReadyIDs) do
    begin
      if ReadyPriorities[j] > ReadyPriorities[i] then
      begin
        TmpID := ReadyIDs[i];
        ReadyIDs[i] := ReadyIDs[j];
        ReadyIDs[j] := TmpID;
        TmpP := ReadyPriorities[i];
        ReadyPriorities[i] := ReadyPriorities[j];
        ReadyPriorities[j] := TmpP;
      end;
    end;
  end;

  // Phase 3: Process each ready task
  for i := 0 to High(ReadyIDs) do
  begin
    T := CoTaskFind(ReadyIDs[i]);
    if not Assigned(T) then Continue;

    VM := TVM(T^.VM);
    if not Assigned(VM) then
    begin
      T^.State := 4;
      T^.ErrorMsg := 'VM hilang';
      Continue;
    end;

    Res := nil;
    try
      if VM.State = vmReady then
        Res := VM.Run(nil, True)
      else if VM.State = vmYielded then
        Res := VM.Resume(nil)
      else
      begin
        T^.State := 3;
        Continue;
      end;
    except
      on E: Exception do
      begin
        T^.State := 4;
        T^.ErrorMsg := E.Message;
        Continue;
      end;
    end;

    // Case A: task finished (VM dead)
    if VM.State = vmDead then
    begin
      T^.State := 3;
      if Assigned(Res) then
        T^.FinalValue := Res
      else
        T^.FinalValue := TValue.CreateNull;

      if Assigned(T^.Callback) and (T^.Callback.DataType = dtFunction) then
      begin
        SavedCallback := T^.Callback;  T^.Callback := nil;
        SavedFinal := T^.FinalValue;   T^.FinalValue := nil;

        CoTaskUnregister(ReadyIDs[i]);
        CoTaskFree(T);
        T := nil;

        try
          CbArg := SavedFinal.Clone;
          try
            CallWSCallback(SavedCallback, [CbArg]);
          finally
            CbArg.Free;
          end;
        except
          on E: Exception do
            PushThreadError('coThen callback: ' + E.Message);
        end;

        SavedCallback.Free;
        SavedFinal.Free;
      end;
      Continue;
    end;

    // Case B: coSleep yield
    if Assigned(Res) and (Res.DataType = dtDict) and
       Res.DictVal.HasKey('__co_sleep') then
    begin
      SleepVal := Res.DictVal.GetValueClone('__co_sleep');
      SleepMs := 0;
      if Assigned(SleepVal) and (SleepVal.DataType = dtNumeric) then
        SleepMs := Trunc(SleepVal.NumVal);
      if Assigned(SleepVal) then SleepVal.Free;
      Res.Free;

      if SleepMs < 0 then SleepMs := 0;

      T^.State := 2;
      T^.WakeAt := GetTickCount64 + QWord(SleepMs);
    end
    else
    begin
      // Case C: generic yield
      if Assigned(Res) then Res.Free;
      T^.State := 0;
      T^.WakeAt := GetTickCount64 + 10;
    end;
  end;
end;

function Native_CoSpawn(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TargetFunc: TValue;
  CoVM: TVM;
  T: PCoTask;
  TID: Int64;
  Priority: Integer;
begin
  EnsureCoTaskInit;

  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtFunction) then
  begin
    errMSG.callerror(140, 'coSpawn(fn, [priority])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Priority := 0;
  if Args.Count = 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      Priority := Trunc(TValue(Args[1]).NumVal);

  TargetFunc := TValue(Args[0]);
  if not Assigned(TargetFunc.FuncVal) then
  begin
    errMSG.callerror(144, 'coSpawn: fungsi tidak valid', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  CoVM := TVM.Create(CallEnv.GetGlobal);
  CoVM.InitAsCoroutine(TargetFunc, CallEnv.GetGlobal);

  TID := InterlockedIncrement64(GCoTaskCounter);

  New(T);
  T^.TaskID := TID;
  T^.VM := Pointer(CoVM);
  T^.State := 0;
  T^.WakeAt := GetTickCount64;
  T^.FinalValue := nil;
  T^.ErrorMsg := '';
  T^.Callback := nil;
  T^.Priority := Priority;

  GCoTaskLock.Acquire;
  try
    GCoTasks.Add(TID, T);
  finally
    GCoTaskLock.Release;
  end;

  Result := TValue.CreateNum(TID);
end;

function Native_CoWait(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TID: Int64;
  TimeoutMs: Integer;
  StartTick: QWord;
  T: PCoTask;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'coWait(taskID, [timeoutMs])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  TID := Trunc(TValue(Args[0]).NumVal);
  TimeoutMs := 0;
  if Args.Count = 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      TimeoutMs := Trunc(TValue(Args[1]).NumVal);

  StartTick := GetTickCount64;

  repeat
    TickCoTasks;
    T := CoTaskFind(TID);
    if not Assigned(T) then
      Exit(TValue.CreateNull);
    if T^.State = 3 then
    begin
      if Assigned(T^.FinalValue) then
        Result := T^.FinalValue.Clone
      else
        Result := TValue.CreateNull;
      CoTaskUnregister(TID);
      CoTaskFree(T);
      Exit;
    end;
    if T^.State = 4 then
    begin
      CoTaskUnregister(TID);
      CoTaskFree(T);
      Exit(TValue.CreateNull);
    end;
    if (TimeoutMs > 0) and
       ((GetTickCount64 - StartTick) > QWord(TimeoutMs)) then
      Exit(TValue.CreateNull);
    Sleep(10);
  until False;
end;

function Native_CoWaitAll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  i: Integer;
  StartTick: QWord;
  TimeoutMs: Integer;
  AnyPending: Boolean;
  T: PCoTask;
begin
  TimeoutMs := 0;
  if (Args.Count = 1) and (TValue(Args[0]).DataType = dtNumeric) then
    TimeoutMs := Trunc(TValue(Args[0]).NumVal);

  StartTick := GetTickCount64;

  repeat
    TickCoTasks;
    AnyPending := False;

    GCoTaskLock.Acquire;
    try
      i := 0;
      while i < GCoTasks.Count do
      begin
        T := GCoTasks.Data[i];
        if not Assigned(T) then
        begin
          GCoTasks.Delete(i);
          Continue;
        end;
        if (T^.State = 3) or (T^.State = 4) then
        begin
          CoTaskFree(T);
          GCoTasks.Delete(i);
          Continue;
        end;
        AnyPending := True;
        Inc(i);
      end;
    finally
      GCoTaskLock.Release;
    end;

    if not AnyPending then Break;
    if (TimeoutMs > 0) and
       ((GetTickCount64 - StartTick) > QWord(TimeoutMs)) then
      Break;
    Sleep(10);
  until False;

  Result := TValue.CreateNull;
end;

function Native_CoCount(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  i, Count: Integer;
  T: PCoTask;
begin
  Count := 0;
  if Assigned(GCoTasks) then
  begin
    GCoTaskLock.Acquire;
    try
      for i := 0 to GCoTasks.Count - 1 do
      begin
        T := GCoTasks.Data[i];
        if Assigned(T) and ((T^.State = 0) or (T^.State = 1) or (T^.State = 2)) then
          Inc(Count);
      end;
    finally
      GCoTaskLock.Release;
    end;
  end;
  Result := TValue.CreateNum(Count);
end;

function Native_CoThen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TID: Int64;
  T: PCoTask;
  Cb: TValue;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtFunction) then
  begin
    errMSG.callerror(140, 'coThen(taskID, fn)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  TID := Trunc(TValue(Args[0]).NumVal);
  Cb := TValue(Args[1]);

  T := CoTaskFind(TID);
  if not Assigned(T) then Exit(TValue.CreateBool(False));

  if T^.State = 3 then
  begin
    try
      if Assigned(T^.FinalValue) then
        CallWSCallback(Cb, [T^.FinalValue.Clone])
      else
        CallWSCallback(Cb, [TValue.CreateNull]);
    except
      on E: Exception do
        PushThreadError('coThen immediate: ' + E.Message);
    end;
    CoTaskUnregister(TID);
    CoTaskFree(T);
    Exit(TValue.CreateBool(True));
  end;

  if T^.State = 4 then
  begin
    CoTaskUnregister(TID);
    CoTaskFree(T);
    Exit(TValue.CreateBool(False));
  end;

  if Assigned(T^.Callback) then
    T^.Callback.Free;
  T^.Callback := Cb.Clone;

  Result := TValue.CreateBool(True);
end;

function Native_CoJoin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TIDsArr: TValue;
  ResultsArr: TValueList;
  TimeoutMs: Integer;
  i: Integer;
  TID: Int64;
  StartTick: QWord;
  AllDone: Boolean;
  T: PCoTask;
  Snapshot: array of Int64;
  SnapshotCount: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtArray) then
  begin
    errMSG.callerror(139, 'coJoin([taskIDs], [timeoutMs])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  TIDsArr := TValue(Args[0]);
  TimeoutMs := 0;
  if Args.Count = 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      TimeoutMs := Trunc(TValue(Args[1]).NumVal);

  TIDsArr.ArrayVal.FLock.Acquire;
  try
    SnapshotCount := TIDsArr.ArrayVal.Count;
    SetLength(Snapshot, SnapshotCount);
    for i := 0 to SnapshotCount - 1 do
      if Assigned(TIDsArr.ArrayVal[i]) and
         (TIDsArr.ArrayVal[i].DataType = dtNumeric) then
        Snapshot[i] := Trunc(TIDsArr.ArrayVal[i].NumVal)
      else
        Snapshot[i] := -1;
  finally
    TIDsArr.ArrayVal.FLock.Release;
  end;

  StartTick := GetTickCount64;

  repeat
    TickCoTasks;

    AllDone := True;
    for i := 0 to SnapshotCount - 1 do
    begin
      if Snapshot[i] < 0 then Continue;
      T := CoTaskFind(Snapshot[i]);
      if Assigned(T) and ((T^.State = 0) or (T^.State = 1) or (T^.State = 2)) then
      begin
        AllDone := False;
        Break;
      end;
    end;

    if AllDone then Break;
    if (TimeoutMs > 0) and
       ((GetTickCount64 - StartTick) > QWord(TimeoutMs)) then
      Break;
    Sleep(10);
  until False;

  ResultsArr := TValueList.Create(True);
  try
    for i := 0 to SnapshotCount - 1 do
    begin
      if Snapshot[i] < 0 then
      begin
        ResultsArr.Add(TValue.CreateNull);
        Continue;
      end;
      T := CoTaskFind(Snapshot[i]);
      if Assigned(T) and (T^.State = 3) then
      begin
        if Assigned(T^.FinalValue) then
          ResultsArr.Add(T^.FinalValue.Clone)
        else
          ResultsArr.Add(TValue.CreateNull);
        CoTaskUnregister(Snapshot[i]);
        CoTaskFree(T);
      end
      else
        ResultsArr.Add(TValue.CreateNull);
    end;
    Result := TValue.CreateArray(ResultsArr);
  except
    ResultsArr.Free;
    raise;
  end;
end;

function Native_CoStatus(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TID: Int64;
  T: PCoTask;
  S: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'coStatus(taskID)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr('unknown'));
  end;
  TID := Trunc(TValue(Args[0]).NumVal);
  T := CoTaskFind(TID);
  if not Assigned(T) then Exit(TValue.CreateStr('unknown'));
  case T^.State of
    0: S := 'pending';
    1: S := 'running';
    2: S := 'sleeping';
    3: S := 'done';
    4: S := 'error';
  else
    S := 'unknown';
  end;
  Result := TValue.CreateStr(S);
end;

function Native_CoResult(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TID: Int64;
  T: PCoTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'coResult(taskID)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  TID := Trunc(TValue(Args[0]).NumVal);
  T := CoTaskFind(TID);
  if not Assigned(T) then Exit(TValue.CreateNull);

  if (T^.State = 0) or (T^.State = 1) or (T^.State = 2) then
    Exit(TValue.CreateNull);

  if T^.State = 4 then
  begin
    CoTaskUnregister(TID);
    CoTaskFree(T);
    Exit(TValue.CreateNull);
  end;

  if Assigned(T^.FinalValue) then
    Result := T^.FinalValue.Clone
  else
    Result := TValue.CreateNull;
  CoTaskUnregister(TID);
  CoTaskFree(T);
end;

function Native_CoCancel(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TID: Int64;
  T: PCoTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'coCancel(taskID)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  TID := Trunc(TValue(Args[0]).NumVal);
  T := CoTaskFind(TID);
  if not Assigned(T) then Exit(TValue.CreateBool(False));

  CoTaskUnregister(TID);
  CoTaskFree(T);
  Result := TValue.CreateBool(True);
end;

procedure InitCoTaskNatives(Env: TSymbolTable);
begin
  EnsureCoTaskInit;

  Env.DefineVar('coSpawn',  TValue.CreateNative(@Native_CoSpawn), true);
  Env.DefineVar('coSleep',  TValue.CreateNative(@Native_CoSpawn), true);  // dummy — preserves old behavior
  Env.DefineVar('coWait',   TValue.CreateNative(@Native_CoWait), true);
  Env.DefineVar('coWaitAll',TValue.CreateNative(@Native_CoWaitAll), true);
  Env.DefineVar('coCount',  TValue.CreateNative(@Native_CoCount), true);
  Env.DefineVar('coCancel', TValue.CreateNative(@Native_CoCancel), true);
  Env.DefineVar('coJoin',   TValue.CreateNative(@Native_CoJoin), true);
  Env.DefineVar('coThen',   TValue.CreateNative(@Native_CoThen), true);
  Env.DefineVar('coStatus', TValue.CreateNative(@Native_CoStatus), true);
  Env.DefineVar('coResult', TValue.CreateNative(@Native_CoResult), true);
end;

initialization
  pascak_engine.RegisterCoTaskNatives := @InitCoTaskNatives;
  pascak_engine.TickCoTasksHook := @TickCoTasks;

finalization
  if Assigned(GCoTaskLock) then
  begin
    GCoTaskLock.Acquire;
    try
      if Assigned(GCoTasks) then
      begin
        while GCoTasks.Count > 0 do
        begin
          CoTaskFree(GCoTasks.Data[0]);
          GCoTasks.Delete(0);
        end;
        GCoTasks.Free;
        GCoTasks := nil;
      end;
    finally
      GCoTaskLock.Release;
    end;
    GCoTaskLock.Free;
    GCoTaskLock := nil;
  end;
end.