unit pascak_exec;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, syncobjs,
  pascak_engine,
  pascak_engine_constants,
  pascak_proc,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_ws_server,
  pascak_runtime_globals,
  pascak_async_tasks;


procedure InitSysLibNatives(Env: TSymbolTable);

implementation


{ ═══════════════════════════════════════════════════════════════
  Sync Exec & Policy Natives
  ═══════════════════════════════════════════════════════════════ }

function Native_SysExec(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Cmd: string;
  CmdArgs: TStringArray;
  OutStr, ErrStr: RawByteString;
  ExitCode: Integer;
  TimeoutMs: Integer;
  ResDict: TDictValue;
  ResVal: TValue;
  ErrDict: TDictValue;
begin
  if (Args.Count < 1) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139,
      'sys.exec(cmd: string, [argsArray: array], [timeoutMs: int])',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  Cmd := TValue(Args[0]).StrVal;
  CmdArgs := nil;
  TimeoutMs := 0;

  if Args.Count >= 2 then
  begin
    if TValue(Args[1]).DataType = dtArray then
      CmdArgs := ExtractStringArgs(TValue(Args[1]));
  end;

  if Args.Count >= 3 then
  begin
    if TValue(Args[2]).DataType = dtNumeric then
      TimeoutMs := Trunc(TValue(Args[2]).NumVal);
  end;

  if not ProcExec(Cmd, CmdArgs, OutStr, ErrStr, ExitCode, TimeoutMs) then
  begin
    if Pos('exec denied', ProcLastError) > 0 then
    begin
      ErrDict := TDictValue.Create;
      try
        ErrDict.SetValue('error', TValue.CreateStr(ProcLastError));
        ErrDict.SetValue('exitCode', TValue.CreateNum(-1));
        ErrDict.SetValue('denied', TValue.CreateBool(True));
        ErrDict.SetValue('stdout', TValue.CreateStr(''));
        ErrDict.SetValue('stderr', TValue.CreateStr(''));
        Result := TValue.CreateDict(ErrDict);
      except
        ErrDict.Free;
        raise;
      end;
      Exit;
    end;

    errMSG.callerror(144,
      'sys.exec gagal spawn: ' + ProcLastError,
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  ResDict := TDictValue.Create;
  try
    ResDict.SetValue('stdout', TValue.CreateStr(string(OutStr)));
    ResDict.SetValue('stderr', TValue.CreateStr(string(ErrStr)));
    ResDict.SetValue('exitCode', TValue.CreateNum(ExitCode));
    ResVal := TValue.CreateDict(ResDict);
  except
    ResDict.Free;
    raise;
  end;

  Result := ResVal;
end;

function Native_SysExecPolicy(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
  Policy: TExecPolicy;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtDict) then
  begin
    errMSG.callerror(140, 'sys.execPolicy(config) butuh 1 argumen dict',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Ctx := GetContextFromEnv(CallEnv);
  if Assigned(Ctx) and (Ctx.ExecScriptPolicyLocked) then
  begin
    errMSG.callerror(144,
      'sys.execPolicy: host telah mengunci policy — script tidak boleh override',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Policy := TExecPolicy.Create;
  try
    ApplyExecPolicyDict(Policy, TValue(Args[0]));
    ProcSetExecPolicy(Policy);
    Policy := nil;          
  finally
    Policy.Free;
  end;

  Result := TValue.CreateBool(True);
end;

function Native_SysExecWhitelist(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Cfg: TDictValue;
  V: TValue; FnArgs: TObjectList;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtArray) then
  begin
    errMSG.callerror(140, 'sys.execWhitelist(list) butuh 1 argumen array',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Cfg := TDictValue.Create;
  try
    Cfg.SetValue('mode', TValue.CreateStr('whitelist'));
    Cfg.SetValue('binaries', TValue(Args[0]).Clone);
    V := TValue.CreateDict(Cfg);
    Cfg := nil;
    
    FnArgs := TObjectList.Create(False);
    try
      FnArgs.Add(V);
      Result := Native_SysExecPolicy(FnArgs, CallEnv);
    finally
      FnArgs.Free;
      V.Free;
    end;
  except
    Cfg.Free;
    raise;
  end;
end;

function Native_SysExecAllowAll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Cfg: TDictValue;
  V: TValue; FnArgs: TObjectList;
begin
  IOLock.Acquire;
  try
    WriteLn(ErrOutput, '[SECURITY WARNING] sys.execAllowAll() — ' +
            'exec policy diset ke allow-all. JANGAN dipakai di production.');
    Flush(ErrOutput);
  finally
    IOLock.Release;
  end;

  Cfg := TDictValue.Create;
  try
    Cfg.SetValue('mode', TValue.CreateStr('allow-all'));
    V := TValue.CreateDict(Cfg);
    Cfg := nil;
    
    FnArgs := TObjectList.Create(False);
    try
      FnArgs.Add(V);
      Result := Native_SysExecPolicy(FnArgs, CallEnv);
    finally
      FnArgs.Free;
      V.Free;
    end;
  except
    Cfg.Free;
    raise;
  end;
end;

function Native_SysExecInfo(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  D: TDictValue;
  Policy: TExecPolicy;
  ModeStr: string;
  Arr: TValueList;
  I: Integer;
begin
  Policy := ProcGetExecPolicy;
  if not Assigned(Policy) then
    Exit(TValue.CreateNull);

  D := TDictValue.Create;
  try
    case Policy.Mode of
      epmDenyAll: ModeStr := 'none';
      epmWhitelist: ModeStr := 'whitelist';
      epmAllowAll: ModeStr := 'allow-all';
    else
      ModeStr := 'unknown';
    end;

    D.SetValue('mode', TValue.CreateStr(ModeStr));
    D.SetValue('maxConcurrent', TValue.CreateNum(Policy.MaxConcurrent));
    D.SetValue('maxOutputBytes', TValue.CreateNum(Policy.MaxOutputBytes));
    D.SetValue('activeProcesses', TValue.CreateNum(GetActiveProcessCount));
    D.SetValue('auditLog', TValue.CreateStr(Policy.AuditLogPath));

    Arr := TValueList.Create(True);
    try
      for I := 0 to Policy.Binaries.Count - 1 do
        Arr.Add(TValue.CreateStr(Policy.Binaries[I]));
      D.SetValue('binaries', TValue.CreateArray(Arr));
    except
      Arr.Free;
      raise;
    end;

    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Async Exec Infrastructure
  ═══════════════════════════════════════════════════════════════ }
function FindExecTask(ID: Integer): TExecTask;
var i: Integer;
begin
  Result := nil;
  if not Assigned(GExecTasks) then Exit;
  for i := 0 to GExecTasks.Count - 1 do
    if TExecTask(GExecTasks[i]).ID = ID then
      Exit(TExecTask(GExecTasks[i]));
end;

procedure RegisterExecTask(Task: TExecTask);
begin
  if not Assigned(GExecTasks) then InitExecTasks;
  GExecTasksLock.Acquire;
  try GExecTasks.Add(Task);
  finally GExecTasksLock.Release; end;
end;

procedure UnregisterExecTask(Task: TExecTask);
var i: Integer;
begin
  if not Assigned(GExecTasks) then Exit;
  GExecTasksLock.Acquire;
  try
    for i := 0 to GExecTasks.Count - 1 do
      if TExecTask(GExecTasks[i]) = Task then
      begin
        GExecTasks.Delete(i);
        Break;
      end;
  finally GExecTasksLock.Release; end;
end;

{ ═══════════════════════════════════════════════════════════════
  Async Exec Natives
  ═══════════════════════════════════════════════════════════════ }

function Native_SysExecAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Cmd: string;
  CmdArgs: TStringArray;
  Callback: TValue;
  TimeoutMs: Integer;
  Task: TExecTask;
  Ctx: TEngineContext;
begin
  if (Args.Count < 2) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'sys.execAsync(cmd, args, [callback], [timeoutMs]) butuh 2-4 argumen');
  if TValue(Args[0]).DataType <> dtString then
    raise EScriptRuntimeError.Create('sys.execAsync: cmd harus string');

  Cmd := TValue(Args[0]).StrVal;
  CmdArgs := nil;
  if TValue(Args[1]).DataType = dtArray then
    CmdArgs := ExtractStringArgs(TValue(Args[1]));

  Callback := nil;
  if Args.Count >= 3 then
    if TValue(Args[2]).DataType = dtFunction then
      Callback := TValue(Args[2]);

  TimeoutMs := 0;
  if Args.Count >= 4 then
    if TValue(Args[3]).DataType = dtNumeric then
      TimeoutMs := Trunc(TValue(Args[3]).NumVal);

  Ctx := GetContextFromEnv(CallEnv);

  InitExecTasks;

  Task := TExecTask.Create;
  Task.ID := InterlockedIncrement(GExecTaskCounter);
  Task.Cmd := Cmd;
  Task.Args := CmdArgs;
  Task.TimeoutMs := TimeoutMs;
  Task.State := EXEC_TASK_PENDING;
  Task.CallbackFired := 0;
  Task.ResultVal := nil;
  Task.Worker := nil;
  if Assigned(Callback) then
    Task.Callback := Callback.Clone
  else
    Task.Callback := nil;
  if Assigned(Ctx) then
  begin
    Ctx.Retain;
    Task.OwnerContext := Ctx;
  end
  else
    Task.OwnerContext := nil;

  Task.Worker := TExecWorkerThread.Create(Task);
  RegisterExecTask(Task);
  Task.Worker.Start;

  Result := TValue.CreateNum(Task.ID);
end;

function Native_SysExecPoll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TExecTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('sys.execPoll(taskID) butuh 1 argumen numerik');

  Task := FindExecTask(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Task) then Exit(TValue.CreateNull);
  if InterlockedCompareExchange(Task.State, 0, 0) <> EXEC_TASK_DONE then
    Exit(TValue.CreateNull);
  if Assigned(Task.ResultVal) then
    Result := Task.ResultVal.Clone
  else
    Result := TValue.CreateNull;
end;

function Native_SysExecWait(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TExecTask;
  TaskID, TimeoutMs: Integer;
  StartTime: QWord;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('sys.execWait(taskID, [timeoutMs]) butuh 1-2 argumen');

  TaskID := Trunc(TValue(Args[0]).NumVal);
  TimeoutMs := 0;
  if Args.Count = 2 then
    TimeoutMs := Trunc(TValue(Args[1]).NumVal);

  Task := FindExecTask(TaskID);
  if not Assigned(Task) then Exit(TValue.CreateNull);

  StartTime := GetTickCount64;
  while InterlockedCompareExchange(Task.State, 0, 0) <> EXEC_TASK_DONE do
  begin
    if (TimeoutMs > 0) and ((GetTickCount64 - StartTime) > QWord(TimeoutMs)) then
      Break;
    if Assigned(GWSEventLoop) then
      try GWSEventLoop.Tick(10); except end
    else
      Sleep(10);
    ProcessExecCallbacks;
  end;

  if InterlockedCompareExchange(Task.State, 0, 0) = EXEC_TASK_DONE then
  begin
    if Assigned(Task.ResultVal) then
      Result := Task.ResultVal.Clone
    else
      Result := TValue.CreateNull;
  end
  else
    Result := TValue.CreateNull;
end;

function Native_SysExecCancel(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TExecTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('sys.execCancel(taskID) butuh 1 argumen numerik');

  Task := FindExecTask(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Task) then Exit(TValue.CreateBool(False));

  if InterlockedCompareExchange(Task.State, EXEC_TASK_CANCEL,
                                 EXEC_TASK_PENDING) = EXEC_TASK_PENDING then
    Result := TValue.CreateBool(True)
  else
    Result := TValue.CreateBool(False);
end;

function Native_SysExecFree(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TExecTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('sys.execFree(taskID) butuh 1 argumen numerik');

  Task := FindExecTask(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Task) then Exit(TValue.CreateBool(False));

  UnregisterExecTask(Task);
  try Task.Free; except end;
  Result := TValue.CreateBool(True);
end;

function Native_SysExecPending(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  i, Count: Integer;
begin
  Count := 0;
  if Assigned(GExecTasks) then
  begin
    GExecTasksLock.Acquire;
    try
      for i := 0 to GExecTasks.Count - 1 do
        if InterlockedCompareExchange(TExecTask(GExecTasks[i]).State, 0, 0)
           <> EXEC_TASK_DONE then
          Inc(Count);
    finally GExecTasksLock.Release; end;
  end;
  Result := TValue.CreateNum(Count);
end;

function Native_SysArgs(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: TValueList;
  i: Integer;
begin
  Arr := TValueList.Create(True);
  try 
    // : Mulai dari 0 agar Path OS ter-capture
    for i := 0 to ParamCount do
      Arr.Add(TValue.CreateStr(ParamStr(i)));
      
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free; 
    raise;
  end;
end;

function Native_SysEnv(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  Key, Val: string;
begin
  if Args.Count <> 1 then 
    errMSG.callerror(139, 'Native_SysEnv', errMSG.xrow, errMSG.xcol); 
  
  Key := TValue(Args[0]).StrVal;
  Val := GetEnvironmentVariable(Key);
  
  if Val = '' then Result := TValue.CreateNull else Result := TValue.CreateStr(Val);
end;

function Native_SysExit(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  Code: Integer;
  E: EScriptFatalError;
begin
  Result := nil;
  Code := 0;
  if (Args.Count = 1) and (TValue(Args[0]).DataType = dtNumeric) then 
    Code := Trunc(TValue(Args[0]).NumVal);
    
  InterlockedExchange(IsShuttingDown, 1);
  
  E := EScriptFatalError.Create(
    'Script dihentikan paksa melalui sys.exit(' + IntToStr(Code) + ')');
  E.ExitCode := Code;
  raise E;
end;

function Native_SysMemoryUsage(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  MemDict: TDictValue;
  Ctx: TEngineContext;
  UsedBytes, QuotaBytes: Int64;
begin
  // ✅ FASE 1.1: context-aware
  Ctx := GetContextFromEnv(CallEnv);
  if Assigned(Ctx) and (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) then
  begin
    UsedBytes := InterlockedCompareExchange64(Ctx.MemUsage, 0, 0);
    QuotaBytes := Ctx.MemQuota;
  end
  else
  begin
    UsedBytes := InterlockedCompareExchange64(GlobalMemUsage, 0, 0);
    QuotaBytes := GlobalMemQuota;
  end;

  MemDict := TDictValue.Create;
  try
    MemDict.SetValue('used_bytes', TValue.CreateNum(UsedBytes));    
    MemDict.SetValue('quota_bytes', TValue.CreateNum(QuotaBytes));    
    
    // Kunci memori untuk menghindari Race Condition pembacaan Count
    MemLock.Acquire;
    try
      if Assigned(Gen0Objects) then MemDict.SetValue('gen0_objects', TValue.CreateNum(Gen0Objects.Count))
      else MemDict.SetValue('gen0_objects', TValue.CreateNum(0));
        
      if Assigned(Gen1Objects) then MemDict.SetValue('gen1_objects', TValue.CreateNum(Gen1Objects.Count))
      else MemDict.SetValue('gen1_objects', TValue.CreateNum(0));
    finally
      MemLock.Release;
    end;
      
    Result := TValue.CreateDict(MemDict);
  except
    MemDict.Free;
    raise;
  end;
end;

function Native_SysSpawn(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Cmd: string;
  CmdArgs: TStringArray;
  Proc: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'sys.spawn(cmd: string, [argsArray: array])',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Cmd := TValue(Args[0]).StrVal;
  CmdArgs := nil;
  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtArray then
      CmdArgs := ExtractStringArgs(TValue(Args[1]));
  
  if not ProcSpawn(Cmd, CmdArgs, Proc) then
  begin
    errMSG.callerror(144, 'sys.spawn gagal: ' + ProcLastError,
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Result := TValue.CreateNum(Proc);
end;

function Native_SysReadStdout(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Proc, MaxBytes, R: Integer;
  Data: RawByteString;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.readStdout(proc: int, [maxBytes: int])',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  MaxBytes := 4096;
  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      MaxBytes := Trunc(TValue(Args[1]).NumVal);
  
  R := ProcReadStdout(Proc, MaxBytes, Data);
  if R <= 0 then Exit(TValue.CreateStr(''));
  Result := TValue.CreateStr(string(Data));
end;

function Native_SysReadStderr(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Proc, MaxBytes, R: Integer;
  Data: RawByteString;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.readStderr(proc: int, [maxBytes: int])',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  MaxBytes := 4096;
  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      MaxBytes := Trunc(TValue(Args[1]).NumVal);
  
  R := ProcReadStderr(Proc, MaxBytes, Data);
  if R <= 0 then Exit(TValue.CreateStr(''));
  Result := TValue.CreateStr(string(Data));
end;

function Native_SysWriteStdin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Proc, R: Integer;
  S: string;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'sys.writeStdin(proc: int, data: string)',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  S := TValue(Args[1]).StrVal;
  
  // ✅ FIX: bypass AnsiString→RawByteString conversion.
  // Kirim pointer ke byte pertama langsung.
  if Length(S) > 0 then
    R := ProcWriteStdin(Proc, @S[1], Length(S))
  else
    R := 0;
    
  Result := TValue.CreateNum(R);
end;

function Native_SysCloseStdin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Proc: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.closeStdin(proc: int)',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  ProcCloseStdin(Proc);
  Result := TValue.CreateNull;
end;

function Native_SysWait(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Proc, TimeoutMs, ExitCode: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.wait(proc: int, [timeoutMs: int])',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  TimeoutMs := 0;
  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      TimeoutMs := Trunc(TValue(Args[1]).NumVal);
  
  if not ProcWait(Proc, TimeoutMs, ExitCode) then
    Exit(TValue.CreateNum(-1));
  Result := TValue.CreateNum(ExitCode);
end;

function Native_SysKill(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Proc: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.kill(proc: int)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  ProcKill(Proc);
  Result := TValue.CreateNull;
end;

function Native_SysCloseProc(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Proc: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.closeProc(proc: int)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  ProcClose(Proc);
  Result := TValue.CreateNull;
end;

function Native_SysIsRunning(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Proc: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'sys.isRunning(proc: int)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Proc := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateBool(ProcIsRunning(Proc));
end;

// sys.threadErrors() → array of strings
function Native_Sys_ThreadErrors(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: TValueList;
  i: Integer;
  Snapshot: TStringArray;
  Count: Integer;
begin
  InitThreadErrors;
  Snapshot := nil;
  Count := 0;

  GThreadErrorsLock.Acquire;
  try
    Count := GThreadErrors.Count;
    SetLength(Snapshot, Count);
    for i := 0 to Count - 1 do
      Snapshot[i] := GThreadErrors[i];
  finally
    GThreadErrorsLock.Release;
  end;

  Arr := TValueList.Create(True);
  try
    for i := 0 to Count - 1 do
      Arr.Add(TValue.CreateStr(Snapshot[i]));
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

// sys.clearThreadErrors() → void
function Native_Sys_ClearThreadErrors(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  InitThreadErrors;
  GThreadErrorsLock.Acquire;
  try
    GThreadErrors.Clear;
  finally
    GThreadErrorsLock.Release;
  end;
  Result := TValue.CreateNull;
end;

// sys.setVerboseThreadErrors(enabled) → void
function Native_Sys_SetVerboseThreadErrors(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) then
  begin
    errMSG.callerror(138, 'sys.setVerboseThreadErrors(enabled) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  GVerboseThreadErrors := TValue(Args[0]).IsTrue;
  Result := TValue.CreateNull;
end;

procedure InitSysLibNatives(Env: TSymbolTable);
var
  SysDef: TTypeDefinition;
  SysInst: TInstanceValue;
  GEnvv: TSymbolTable;
begin
  GEnvv := Env;
  SysDef := TTypeDefinition.Create('SysLib', tkClass);
  SysDef.Methods.Add('args', TVMFunction.Create);
  SysDef.Methods.Add('env', TVMFunction.Create);
  SysDef.Methods.Add('exit', TVMFunction.Create);
  SysDef.Methods.Add('memoryUsage', TVMFunction.Create);
  SysDef.Methods.Add('spawn', TVMFunction.Create);
  SysDef.Methods.Add('readStdout', TVMFunction.Create);
  SysDef.Methods.Add('readStderr', TVMFunction.Create);
  SysDef.Methods.Add('writeStdin', TVMFunction.Create);
  SysDef.Methods.Add('closeStdin', TVMFunction.Create);
  SysDef.Methods.Add('wait', TVMFunction.Create);
  SysDef.Methods.Add('kill', TVMFunction.Create);
  SysDef.Methods.Add('closeProc', TVMFunction.Create);
  SysDef.Methods.Add('isRunning', TVMFunction.Create);
  SysDef.Methods.Add('threadErrors', TVMFunction.Create);
  SysDef.Methods.Add('clearThreadErrors', TVMFunction.Create);
  SysDef.Methods.Add('setVerboseThreadErrors', TVMFunction.Create);
  SysDef.Methods.Add('exec', TVMFunction.Create);
  SysDef.Methods.Add('execPolicy', TVMFunction.Create);
  SysDef.Methods.Add('execWhitelist', TVMFunction.Create);
  SysDef.Methods.Add('execAllowAll', TVMFunction.Create);
  SysDef.Methods.Add('execInfo', TVMFunction.Create);
  SysDef.Methods.Add('execAsync', TVMFunction.Create);
  SysDef.Methods.Add('execPoll', TVMFunction.Create);
  SysDef.Methods.Add('execWait', TVMFunction.Create);
  SysDef.Methods.Add('execCancel', TVMFunction.Create);
  SysDef.Methods.Add('execFree', TVMFunction.Create);
  SysDef.Methods.Add('execPending', TVMFunction.Create);  

  SysInst := TInstanceValue.Create(SysDef);
  SysInst.Members.DefineVar('args', TValue.CreateNative(@Native_SysArgs));
  SysInst.Members.DefineVar('env', TValue.CreateNative(@Native_SysEnv));
  SysInst.Members.DefineVar('exit', TValue.CreateNative(@Native_SysExit));
  SysInst.Members.DefineVar('memoryUsage', TValue.CreateNative(@Native_SysMemoryUsage)); // Daftarkan runtime
  SysInst.Members.DefineVar('spawn',        TValue.CreateNative(@Native_SysSpawn));
  SysInst.Members.DefineVar('readStdout',   TValue.CreateNative(@Native_SysReadStdout));
  SysInst.Members.DefineVar('readStderr',   TValue.CreateNative(@Native_SysReadStderr));
  SysInst.Members.DefineVar('writeStdin',   TValue.CreateNative(@Native_SysWriteStdin));
  SysInst.Members.DefineVar('closeStdin',   TValue.CreateNative(@Native_SysCloseStdin));
  SysInst.Members.DefineVar('wait',         TValue.CreateNative(@Native_SysWait));
  SysInst.Members.DefineVar('kill',         TValue.CreateNative(@Native_SysKill));
  SysInst.Members.DefineVar('closeProc',    TValue.CreateNative(@Native_SysCloseProc));
  SysInst.Members.DefineVar('isRunning',    TValue.CreateNative(@Native_SysIsRunning));
  SysInst.Members.DefineVar('threadErrors', TValue.CreateNative(@Native_Sys_ThreadErrors));
  SysInst.Members.DefineVar('clearThreadErrors', TValue.CreateNative(@Native_Sys_ClearThreadErrors));  
  SysInst.Members.DefineVar('setVerboseThreadErrors', TValue.CreateNative(@Native_Sys_SetVerboseThreadErrors));
  SysInst.Members.DefineVar('exec',         TValue.CreateNative(@Native_SysExec));
  SysInst.Members.DefineVar('execPolicy',     TValue.CreateNative(@Native_SysExecPolicy));
  SysInst.Members.DefineVar('execWhitelist',  TValue.CreateNative(@Native_SysExecWhitelist));
  SysInst.Members.DefineVar('execAllowAll',   TValue.CreateNative(@Native_SysExecAllowAll));
  SysInst.Members.DefineVar('execInfo',       TValue.CreateNative(@Native_SysExecInfo));
  SysInst.Members.DefineVar('execAsync',    TValue.CreateNative(@Native_SysExecAsync));
  SysInst.Members.DefineVar('execPoll',     TValue.CreateNative(@Native_SysExecPoll));
  SysInst.Members.DefineVar('execWait',     TValue.CreateNative(@Native_SysExecWait));
  SysInst.Members.DefineVar('execCancel',   TValue.CreateNative(@Native_SysExecCancel));
  SysInst.Members.DefineVar('execFree',     TValue.CreateNative(@Native_SysExecFree));
  SysInst.Members.DefineVar('execPending',  TValue.CreateNative(@Native_SysExecPending));  
  GEnvv.DefineVar('sys', TValue.CreateObj(SysInst));
end;

initialization
  pascak_engine.RegisterSysLibNatives := @InitSysLibNatives;
finalization
end.