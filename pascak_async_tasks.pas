unit pascak_async_tasks;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_sandbox,
  pascak_proc,
  pascak_engine_constants,
  pascak_ws_server;

type
  TExecTask = class
  public
    ID: Integer;
    Cmd: string;
    Args: TStringArray;
    TimeoutMs: Integer;
    Callback: TValue;
    State: LongInt;
    ResultVal: TValue;
    Worker: TThread;
    OwnerContext: TEngineContext;
    CallbackFired: LongInt;
    destructor Destroy; override;
  end;

  TExecWorkerThread = class(TThread)
  private
    FTask: TExecTask;
  public
    constructor Create(ATask: TExecTask);
    procedure Execute; override;
  end;

  TFSAsyncTask = class
  public
    ID: Integer;
    Kind: Integer;
    SafePath: string;
    Data: RawByteString;
    Callback: TValue;
    State: LongInt;
    ResultVal: TValue;
    Worker: TThread;
    OwnerContext: TEngineContext;
    CallbackFired: LongInt;
    destructor Destroy; override;
  end;

  TFSAsyncWorkerThread = class(TThread)
  private
    FTask: TFSAsyncTask;
  public
    constructor Create(ATask: TFSAsyncTask);
    procedure Execute; override;
  end;

{ Hooks called from engine }
procedure InitFSAsyncNatives(FSInst: TInstanceValue);
procedure ProcessAllAsyncCallbacks;
procedure ShutdownAsyncSubsystem;

procedure InitExecTasks;
procedure ProcessExecCallbacks;

var
  GExecTasks: TList = nil;
  GExecTasksLock: TCriticalSection = nil;
  GExecTaskCounter: LongInt = 0;
  
implementation

var

  GFSAsyncTasks: TList = nil;
  GFSAsyncTasksLock: TCriticalSection = nil;
  GFSAsyncTaskCounter: LongInt = 0;

{ ═══════════════════════════════════════════════════════════════
  Exec Async — registry + callback
  ═══════════════════════════════════════════════════════════════ }

procedure InitExecTasks;
begin
  if Assigned(GExecTasksLock) then Exit;
  GExecTasksLock := TCriticalSection.Create;
  GExecTasks := TList.Create;
  GExecTaskCounter := 0;
end;

procedure FreeExecTasks;
var
  i: Integer;
  Task: TExecTask;
  Snapshot: TList;
begin
  if not Assigned(GExecTasksLock) then Exit;

  Snapshot := TList.Create;
  try
    GExecTasksLock.Acquire;
    try
      for i := 0 to GExecTasks.Count - 1 do
        Snapshot.Add(GExecTasks[i]);
      GExecTasks.Clear;
    finally
      GExecTasksLock.Release;
    end;

    for i := 0 to Snapshot.Count - 1 do
    begin
      Task := TExecTask(Snapshot[i]);
      InterlockedExchange(Task.State, EXEC_TASK_CANCEL);
    end;

    for i := 0 to Snapshot.Count - 1 do
    begin
      Task := TExecTask(Snapshot[i]);
      try Task.Free; except end;
    end;
  finally
    Snapshot.Free;
  end;

  GExecTasks.Free; GExecTasks := nil;
  GExecTasksLock.Free; GExecTasksLock := nil;
end;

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

procedure ProcessExecCallbacks;
var
  i: Integer;
  Task: TExecTask;
  ToFree: TList;
  Arg: TValue;
begin
  if not Assigned(GExecTasks) then Exit;
  if GExecTasks.Count = 0 then Exit;

  ToFree := TList.Create;
  try
    GExecTasksLock.Acquire;
    try
      for i := 0 to GExecTasks.Count - 1 do
      begin
        Task := TExecTask(GExecTasks[i]);
        if (InterlockedCompareExchange(Task.State, 0, 0) = EXEC_TASK_DONE)
           and Assigned(Task.Callback)
           and (Task.Callback.DataType = dtFunction)
           and (InterlockedCompareExchange(Task.CallbackFired, 1, 0) = 0) then
          ToFree.Add(Task);
      end;
    finally
      GExecTasksLock.Release;
    end;

    for i := 0 to ToFree.Count - 1 do
    begin
      Task := TExecTask(ToFree[i]);

      if Assigned(Task.ResultVal) then
      begin
        Arg := Task.ResultVal.Clone;
        try
          try CallWSCallback(Task.Callback, [Arg]);
          except
            on E: Exception do
              PushThreadError('execAsync callback: ' + E.Message);
          end;
        finally Arg.Free; end;
      end;

      UnregisterExecTask(Task);
      try Task.Free; except end;
    end;
  finally
    ToFree.Free;
  end;
end;

destructor TExecTask.Destroy;
begin
  if Assigned(ResultVal) then ResultVal.Free;
  if Assigned(Callback) then Callback.Free;
  if Assigned(Worker) then
  begin
    try Worker.WaitFor; except end;
    try Worker.Free; except end;
  end;
  if Assigned(OwnerContext) then
  begin
    OwnerContext.Release;
    OwnerContext := nil;
  end;
  inherited;
end;

constructor TExecWorkerThread.Create(ATask: TExecTask);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FTask := ATask;
end;

procedure TExecWorkerThread.Execute;
var
  OutStr, ErrStr: RawByteString;
  ExitCode: Integer;
  Dict: TDictValue;
  ResVal: TValue;
  SavedCtx: TEngineContext;
begin
  SavedCtx := GCurrentContext;
  if Assigned(FTask.OwnerContext) then
    GCurrentContext := FTask.OwnerContext;

  if not Assigned(errMSG) then
    errMSG := Terror.Create;

  ResVal := nil;

  try
    if InterlockedCompareExchange(FTask.State, EXEC_TASK_RUNNING,
                                   EXEC_TASK_PENDING) = EXEC_TASK_CANCEL then
    begin
      InterlockedExchange(FTask.State, EXEC_TASK_DONE);
      Exit;
    end;

    try
      if ProcExec(FTask.Cmd, FTask.Args, OutStr, ErrStr, ExitCode, FTask.TimeoutMs) then
      begin
        Dict := TDictValue.Create;
        try
          Dict.SetValue('exitCode', TValue.CreateNum(ExitCode));
          Dict.SetValue('stdout', TValue.CreateStr(string(OutStr)));
          Dict.SetValue('stderr', TValue.CreateStr(string(ErrStr)));
          Dict.SetValue('denied', TValue.CreateBool(False));
          ResVal := TValue.CreateDict(Dict);
        except Dict.Free; raise; end;
      end
      else
      begin
        Dict := TDictValue.Create;
        try
          Dict.SetValue('exitCode', TValue.CreateNum(-1));
          Dict.SetValue('stdout', TValue.CreateStr(''));
          Dict.SetValue('stderr', TValue.CreateStr(''));
          Dict.SetValue('denied', TValue.CreateBool(
            Pos('exec denied', ProcLastError) > 0));
          Dict.SetValue('error', TValue.CreateStr(ProcLastError));
          ResVal := TValue.CreateDict(Dict);
        except Dict.Free; raise; end;
      end;
    except
      on E: Exception do
      begin
        Dict := TDictValue.Create;
        try
          Dict.SetValue('exitCode', TValue.CreateNum(-1));
          Dict.SetValue('stdout', TValue.CreateStr(''));
          Dict.SetValue('stderr', TValue.CreateStr(''));
          Dict.SetValue('denied', TValue.CreateBool(False));
          Dict.SetValue('error', TValue.CreateStr('worker exception: ' + E.Message));
          Dict.SetValue('__worker_crash', TValue.CreateBool(True));
          Dict.SetValue('__worker_kind', TValue.CreateStr(E.ClassName));
          ResVal := TValue.CreateDict(Dict);
        except Dict.Free; raise; end;
      end;
    end;

    FTask.ResultVal := ResVal;
    ResVal := nil;
  finally
    if Assigned(ResVal) then ResVal.Free;
    InterlockedExchange(FTask.State, EXEC_TASK_DONE);
    FlushThreadTLAB;
    if Assigned(errMSG) then begin errMSG.Free; errMSG := nil; end;
    GCurrentContext := SavedCtx;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  FS Async — registry + callback
  ═══════════════════════════════════════════════════════════════ }

procedure InitFSAsyncTasks;
begin
  if Assigned(GFSAsyncTasksLock) then Exit;
  GFSAsyncTasksLock := TCriticalSection.Create;
  GFSAsyncTasks := TList.Create;
  GFSAsyncTaskCounter := 0;
end;

procedure FreeFSAsyncTasks;
var
  i: Integer;
  Task: TFSAsyncTask;
  Snapshot: TList;
begin
  if not Assigned(GFSAsyncTasksLock) then Exit;

  Snapshot := TList.Create;
  try
    GFSAsyncTasksLock.Acquire;
    try
      for i := 0 to GFSAsyncTasks.Count - 1 do
        Snapshot.Add(GFSAsyncTasks[i]);
      GFSAsyncTasks.Clear;
    finally
      GFSAsyncTasksLock.Release;
    end;

    for i := 0 to Snapshot.Count - 1 do
    begin
      Task := TFSAsyncTask(Snapshot[i]);
      InterlockedExchange(Task.State, EXEC_TASK_CANCEL);
    end;

    for i := 0 to Snapshot.Count - 1 do
    begin
      Task := TFSAsyncTask(Snapshot[i]);
      try Task.Free; except end;
    end;
  finally
    Snapshot.Free;
  end;

  GFSAsyncTasks.Free; GFSAsyncTasks := nil;
  GFSAsyncTasksLock.Free; GFSAsyncTasksLock := nil;
end;

function FindFSAsyncTask(ID: Integer): TFSAsyncTask;
var i: Integer;
begin
  Result := nil;
  if not Assigned(GFSAsyncTasks) then Exit;
  for i := 0 to GFSAsyncTasks.Count - 1 do
    if TFSAsyncTask(GFSAsyncTasks[i]).ID = ID then
      Exit(TFSAsyncTask(GFSAsyncTasks[i]));
end;

procedure RegisterFSAsyncTask(Task: TFSAsyncTask);
begin
  if not Assigned(GFSAsyncTasks) then InitFSAsyncTasks;
  GFSAsyncTasksLock.Acquire;
  try GFSAsyncTasks.Add(Task);
  finally GFSAsyncTasksLock.Release; end;
end;

procedure UnregisterFSAsyncTask(Task: TFSAsyncTask);
var i: Integer;
begin
  if not Assigned(GFSAsyncTasks) then Exit;
  GFSAsyncTasksLock.Acquire;
  try
    for i := 0 to GFSAsyncTasks.Count - 1 do
      if TFSAsyncTask(GFSAsyncTasks[i]) = Task then
      begin
        GFSAsyncTasks.Delete(i);
        Break;
      end;
  finally GFSAsyncTasksLock.Release; end;
end;

procedure ProcessFSAsyncCallbacks;
var
  i: Integer;
  Task: TFSAsyncTask;
  ToFree: TList;
  Arg: TValue;
begin
  if not Assigned(GFSAsyncTasks) then Exit;
  if GFSAsyncTasks.Count = 0 then Exit;

  ToFree := TList.Create;
  try
    GFSAsyncTasksLock.Acquire;
    try
      for i := 0 to GFSAsyncTasks.Count - 1 do
      begin
        Task := TFSAsyncTask(GFSAsyncTasks[i]);
        if (InterlockedCompareExchange(Task.State, 0, 0) = EXEC_TASK_DONE)
           and Assigned(Task.Callback)
           and (Task.Callback.DataType = dtFunction)
           and (InterlockedCompareExchange(Task.CallbackFired, 1, 0) = 0) then
          ToFree.Add(Task);
      end;
    finally
      GFSAsyncTasksLock.Release;
    end;

    for i := 0 to ToFree.Count - 1 do
    begin
      Task := TFSAsyncTask(ToFree[i]);

      if Assigned(Task.ResultVal) then
      begin
        Arg := Task.ResultVal.Clone;
        try
          try CallWSCallback(Task.Callback, [Arg]);
          except
            on E: Exception do
              PushThreadError('fsAsync callback: ' + E.Message);
          end;
        finally Arg.Free; end;
      end;

      UnregisterFSAsyncTask(Task);
      try Task.Free; except end;
    end;
  finally
    ToFree.Free;
  end;
end;

destructor TFSAsyncTask.Destroy;
begin
  if Assigned(ResultVal) then ResultVal.Free;
  if Assigned(Callback) then Callback.Free;
  if Assigned(Worker) then
  begin
    try Worker.WaitFor; except end;
    try Worker.Free; except end;
  end;
  if Assigned(OwnerContext) then
  begin
    OwnerContext.Release;
    OwnerContext := nil;
  end;
  inherited;
end;

constructor TFSAsyncWorkerThread.Create(ATask: TFSAsyncTask);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FTask := ATask;
end;

procedure TFSAsyncWorkerThread.Execute;
var
  FS: TFileStream;
  RawData: RawByteString;
  Dict: TDictValue;
  ResVal: TValue;
  SavedCtx: TEngineContext;
  BytesCount: Int64;
begin
  SavedCtx := GCurrentContext;
  if Assigned(FTask.OwnerContext) then
    GCurrentContext := FTask.OwnerContext;

  if not Assigned(errMSG) then
    errMSG := Terror.Create;

  ResVal := nil;

  try
    if InterlockedCompareExchange(FTask.State, EXEC_TASK_RUNNING,
                                   EXEC_TASK_PENDING) = EXEC_TASK_CANCEL then
    begin
      InterlockedExchange(FTask.State, EXEC_TASK_DONE);
      Exit;
    end;

    try
      case FTask.Kind of
        FSASYNC_READ:
          begin
            if not FileExists(FTask.SafePath) then
            begin
              Dict := TDictValue.Create;
              try
                Dict.SetValue('ok', TValue.CreateBool(False));
                Dict.SetValue('error',
                  TValue.CreateStr('file not found: ' + FTask.SafePath));
                ResVal := TValue.CreateDict(Dict);
              except Dict.Free; raise; end;
            end else begin
              FS := TFileStream.Create(FTask.SafePath,
                    fmOpenRead or fmShareDenyNone);
              try
                if FS.Size > FSASYNC_MAX_READ_BYTES then
                  raise Exception.CreateFmt(
                    'file too large for async read: %d bytes (max %d)',
                    [FS.Size, FSASYNC_MAX_READ_BYTES]);
                SetLength(RawData, FS.Size);
                if FS.Size > 0 then
                  FS.ReadBuffer(RawData[1], FS.Size);
              finally
                FS.Free;
              end;

              Dict := TDictValue.Create;
              try
                Dict.SetValue('ok', TValue.CreateBool(True));
                Dict.SetValue('data', TValue.CreateStr(string(RawData)));
                Dict.SetValue('bytesRead', TValue.CreateNum(Length(RawData)));
                Dict.SetValue('path', TValue.CreateStr(FTask.SafePath));
                ResVal := TValue.CreateDict(Dict);
              except Dict.Free; raise; end;
            end;
          end;

        FSASYNC_WRITE, FSASYNC_APPEND:
          begin
            if FTask.Kind = FSASYNC_WRITE then
              FS := TFileStream.Create(FTask.SafePath,
                    fmCreate or fmShareDenyWrite)
            else
            begin
              try
                FS := TFileStream.Create(FTask.SafePath,
                      fmOpenReadWrite or fmShareDenyWrite);
                FS.Position := FS.Size;
              except
                FS := TFileStream.Create(FTask.SafePath,
                      fmCreate or fmShareDenyWrite);
              end;
            end;

            try
              BytesCount := Length(FTask.Data);
              if BytesCount > 0 then
                FS.WriteBuffer(FTask.Data[1], BytesCount);
            finally
              FS.Free;
            end;

            Dict := TDictValue.Create;
            try
              Dict.SetValue('ok', TValue.CreateBool(True));
              Dict.SetValue('bytesWritten', TValue.CreateNum(BytesCount));
              Dict.SetValue('path', TValue.CreateStr(FTask.SafePath));
              ResVal := TValue.CreateDict(Dict);
            except Dict.Free; raise; end;
          end;
      end;
    except
      on E: Exception do
      begin
        Dict := TDictValue.Create;
        try
          Dict.SetValue('ok', TValue.CreateBool(False));
          Dict.SetValue('error', TValue.CreateStr(E.Message));
          Dict.SetValue('__worker_crash', TValue.CreateBool(True));
          Dict.SetValue('__worker_kind', TValue.CreateStr(E.ClassName));
          ResVal := TValue.CreateDict(Dict);
        except Dict.Free; raise; end;
      end;
    end;

    FTask.ResultVal := ResVal;
    ResVal := nil;
  finally
    if Assigned(ResVal) then ResVal.Free;
    InterlockedExchange(FTask.State, EXEC_TASK_DONE);
    FlushThreadTLAB;
    if Assigned(errMSG) then begin errMSG.Free; errMSG := nil; end;
    GCurrentContext := SavedCtx;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Native FS async
  ═══════════════════════════════════════════════════════════════ }

function Native_FS_ReadAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath: string;
  Callback: TValue;
  Task: TFSAsyncTask;
  Ctx: TEngineContext;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'fs.readAsync(path, [callback]) butuh 1-2 argumen');

  try
    SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('fs.readAsync: ' + E.Message);
  end;

  Callback := nil;
  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtFunction then
      Callback := TValue(Args[1]);

  Ctx := GetContextFromEnv(CallEnv);
  InitFSAsyncTasks;

  Task := TFSAsyncTask.Create;
  Task.ID := InterlockedIncrement(GFSAsyncTaskCounter);
  Task.Kind := FSASYNC_READ;
  Task.SafePath := SafePath;
  Task.Data := '';
  Task.State := EXEC_TASK_PENDING;
  Task.CallbackFired := 0;
  Task.ResultVal := nil;
  Task.Worker := nil;
  if Assigned(Callback) then Task.Callback := Callback.Clone
  else Task.Callback := nil;
  if Assigned(Ctx) then
  begin Ctx.Retain; Task.OwnerContext := Ctx; end
  else Task.OwnerContext := nil;

  Task.Worker := TFSAsyncWorkerThread.Create(Task);
  RegisterFSAsyncTask(Task);
  Task.Worker.Start;

  Result := TValue.CreateNum(Task.ID);
end;

function Native_FS_WriteAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath, DataStr: string;
  Callback: TValue;
  Task: TFSAsyncTask;
  Ctx: TEngineContext;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'fs.writeAsync(path, data, [callback]) butuh 2-3 argumen');

  try
    SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('fs.writeAsync: ' + E.Message);
  end;

  DataStr := TValue(Args[1]).StrVal;

  Callback := nil;
  if Args.Count >= 3 then
    if TValue(Args[2]).DataType = dtFunction then
      Callback := TValue(Args[2]);

  Ctx := GetContextFromEnv(CallEnv);
  InitFSAsyncTasks;

  Task := TFSAsyncTask.Create;
  Task.ID := InterlockedIncrement(GFSAsyncTaskCounter);
  Task.Kind := FSASYNC_WRITE;
  Task.SafePath := SafePath;
  Task.Data := DataStr;
  Task.State := EXEC_TASK_PENDING;
  Task.CallbackFired := 0;
  Task.ResultVal := nil;
  Task.Worker := nil;
  if Assigned(Callback) then Task.Callback := Callback.Clone
  else Task.Callback := nil;
  if Assigned(Ctx) then
  begin Ctx.Retain; Task.OwnerContext := Ctx; end
  else Task.OwnerContext := nil;

  Task.Worker := TFSAsyncWorkerThread.Create(Task);
  RegisterFSAsyncTask(Task);
  Task.Worker.Start;

  Result := TValue.CreateNum(Task.ID);
end;

function Native_FS_AppendAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath, DataStr: string;
  Callback: TValue;
  Task: TFSAsyncTask;
  Ctx: TEngineContext;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'fs.appendAsync(path, data, [callback]) butuh 2-3 argumen');

  try
    SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('fs.appendAsync: ' + E.Message);
  end;

  DataStr := TValue(Args[1]).StrVal;

  Callback := nil;
  if Args.Count >= 3 then
    if TValue(Args[2]).DataType = dtFunction then
      Callback := TValue(Args[2]);

  Ctx := GetContextFromEnv(CallEnv);
  InitFSAsyncTasks;

  Task := TFSAsyncTask.Create;
  Task.ID := InterlockedIncrement(GFSAsyncTaskCounter);
  Task.Kind := FSASYNC_APPEND;
  Task.SafePath := SafePath;
  Task.Data := DataStr;
  Task.State := EXEC_TASK_PENDING;
  Task.CallbackFired := 0;
  Task.ResultVal := nil;
  Task.Worker := nil;
  if Assigned(Callback) then Task.Callback := Callback.Clone
  else Task.Callback := nil;
  if Assigned(Ctx) then
  begin Ctx.Retain; Task.OwnerContext := Ctx; end
  else Task.OwnerContext := nil;

  Task.Worker := TFSAsyncWorkerThread.Create(Task);
  RegisterFSAsyncTask(Task);
  Task.Worker.Start;

  Result := TValue.CreateNum(Task.ID);
end;

function Native_FS_PollAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TFSAsyncTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('fs.pollAsync(taskID) butuh 1 argumen numerik');

  Task := FindFSAsyncTask(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Task) then Exit(TValue.CreateNull);
  if InterlockedCompareExchange(Task.State, 0, 0) <> EXEC_TASK_DONE then
    Exit(TValue.CreateNull);

  if Assigned(Task.ResultVal) then
    Result := Task.ResultVal.Clone
  else
    Result := TValue.CreateNull;
end;

function Native_FS_WaitAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TFSAsyncTask;
  TaskID, TimeoutMs: Integer;
  StartTime: QWord;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('fs.waitAsync(taskID, [timeoutMs]) butuh 1-2 argumen');

  TaskID := Trunc(TValue(Args[0]).NumVal);
  TimeoutMs := 0;
  if Args.Count = 2 then
    TimeoutMs := Trunc(TValue(Args[1]).NumVal);

  Task := FindFSAsyncTask(TaskID);
  if not Assigned(Task) then Exit(TValue.CreateNull);

  StartTime := GetTickCount64;
  while InterlockedCompareExchange(Task.State, 0, 0) <> EXEC_TASK_DONE do
  begin
    if (TimeoutMs > 0) and ((GetTickCount64 - StartTime) > QWord(TimeoutMs)) then
      Break;
    Sleep(10);
    ProcessFSAsyncCallbacks;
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

function Native_FS_CancelAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TFSAsyncTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('fs.cancelAsync(taskID) butuh 1 argumen numerik');

  Task := FindFSAsyncTask(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Task) then Exit(TValue.CreateBool(False));

  if InterlockedCompareExchange(Task.State, EXEC_TASK_CANCEL,
                                 EXEC_TASK_PENDING) = EXEC_TASK_PENDING then
    Result := TValue.CreateBool(True)
  else
    Result := TValue.CreateBool(False);
end;

function Native_FS_FreeAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Task: TFSAsyncTask;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('fs.freeAsync(taskID) butuh 1 argumen numerik');

  Task := FindFSAsyncTask(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Task) then Exit(TValue.CreateBool(False));

  UnregisterFSAsyncTask(Task);
  try Task.Free; except end;
  Result := TValue.CreateBool(True);
end;

{ ═══════════════════════════════════════════════════════════════
  Hooks
  ═══════════════════════════════════════════════════════════════ }

procedure ProcessAllAsyncCallbacks;
begin
  try ProcessExecCallbacks; except end;
  try ProcessFSAsyncCallbacks; except end;
end;

procedure InitFSAsyncNatives(FSInst: TInstanceValue);
begin
  if not Assigned(FSInst) then Exit;
  FSInst.Members.DefineVar('readAsync',   TValue.CreateNative(@Native_FS_ReadAsync));
  FSInst.Members.DefineVar('writeAsync',  TValue.CreateNative(@Native_FS_WriteAsync));
  FSInst.Members.DefineVar('appendAsync', TValue.CreateNative(@Native_FS_AppendAsync));
  FSInst.Members.DefineVar('pollAsync',   TValue.CreateNative(@Native_FS_PollAsync));
  FSInst.Members.DefineVar('waitAsync',   TValue.CreateNative(@Native_FS_WaitAsync));
  FSInst.Members.DefineVar('cancelAsync', TValue.CreateNative(@Native_FS_CancelAsync));
  FSInst.Members.DefineVar('freeAsync',   TValue.CreateNative(@Native_FS_FreeAsync));
end;

procedure ShutdownAsyncSubsystem;
begin
  try FreeExecTasks; except end;
  try FreeFSAsyncTasks; except end;
end;

initialization
  pascak_engine.RegisterFSAsyncNatives := @InitFSAsyncNatives;
  pascak_engine.ProcessAsyncCallbacksHook := @ProcessAllAsyncCallbacks;
  pascak_engine.ShutdownAsyncSubsystem := @ShutdownAsyncSubsystem;

finalization
  ShutdownAsyncSubsystem;
end.