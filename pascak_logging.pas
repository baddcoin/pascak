unit pascak_logging;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_sandbox;

{ Registrasi native logging (log.*) ke environment engine.
  Di-wire otomatis via initialization di bawah. }
procedure InitLoggingNatives(Env: TSymbolTable);

implementation

var
  IOLockRef: TCriticalSection = nil;  // borrowed dari engine (set saat init)

function LogArgsToString(Args: TObjectList): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to Args.Count - 1 do
    Result := Result + TValueToString(TValue(Args[i]), False);
end;

function Native_LogDebug(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin LogWriteInternal(0, LogArgsToString(Args)); Result := TValue.CreateNull; end;

function Native_LogInfo(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin LogWriteInternal(1, LogArgsToString(Args)); Result := TValue.CreateNull; end;

function Native_LogWarn(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin LogWriteInternal(2, LogArgsToString(Args)); Result := TValue.CreateNull; end;

function Native_LogError(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin LogWriteInternal(3, LogArgsToString(Args)); Result := TValue.CreateNull; end;

function Native_LogSetLevel(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var S: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'log.setLevel("debug|info|warn|error")',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  S := LowerCase(Trim(TValue(Args[0]).StrVal));
  if      S = 'debug' then GLogLevel := 0
  else if S = 'info'  then GLogLevel := 1
  else if S = 'warn'  then GLogLevel := 2
  else if S = 'error' then GLogLevel := 3;
  Result := TValue.CreateNull;
end;

function Native_LogSetFormat(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var S: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'log.setFormat("plain|json")', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  S := LowerCase(Trim(TValue(Args[0]).StrVal));
  if      S = 'plain' then GLogFormat := 0
  else if S = 'json'  then GLogFormat := 1;
  Result := TValue.CreateNull;
end;

function Native_LogSetOutput(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var S, P: string;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'log.setOutput("stdout|stderr|file", [path])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  S := LowerCase(Trim(TValue(Args[0]).StrVal));
  if S = 'stdout' then
  begin
    GLogOutput := 0;
    GLogFilePath := '';
  end
  else if S = 'stderr' then
  begin
    GLogOutput := 1;
    GLogFilePath := '';
  end
  else if S = 'file' then
  begin
    if (Args.Count < 2) or (TValue(Args[1]).DataType <> dtString) then
    begin
      errMSG.callerror(140, 'log.setOutput("file", path)', errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    P := TValue(Args[1]).StrVal;
    try
      P := GetSafeSandboxedPath(P);
    except
      on E: Exception do
      begin
        errMSG.callerror(144, 'log.setOutput: ' + E.Message, errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
    end;
    GLogOutput := 2;
    GLogFilePath := P;
  end;
  Result := TValue.CreateNull;
end;

procedure InitLoggingNatives(Env: TSymbolTable);
var
  LogDef: TTypeDefinition;
  LogInst: TInstanceValue;
begin
  if not Assigned(GLogLock) then
    GLogLock := TCriticalSection.Create;

  LogDef := TTypeDefinition.Create('LogLib', tkClass);
  LogDef.Methods.Add('debug',     TVMFunction.Create);
  LogDef.Methods.Add('info',      TVMFunction.Create);
  LogDef.Methods.Add('warn',      TVMFunction.Create);
  LogDef.Methods.Add('error',     TVMFunction.Create);
  LogDef.Methods.Add('setLevel',  TVMFunction.Create);
  LogDef.Methods.Add('setFormat', TVMFunction.Create);
  LogDef.Methods.Add('setOutput', TVMFunction.Create);

  LogInst := TInstanceValue.Create(LogDef);
  LogInst.Members.DefineVar('debug',     TValue.CreateNative(@Native_LogDebug));
  LogInst.Members.DefineVar('info',      TValue.CreateNative(@Native_LogInfo));
  LogInst.Members.DefineVar('warn',      TValue.CreateNative(@Native_LogWarn));
  LogInst.Members.DefineVar('error',     TValue.CreateNative(@Native_LogError));
  LogInst.Members.DefineVar('setLevel',  TValue.CreateNative(@Native_LogSetLevel));
  LogInst.Members.DefineVar('setFormat', TValue.CreateNative(@Native_LogSetFormat));
  LogInst.Members.DefineVar('setOutput', TValue.CreateNative(@Native_LogSetOutput));

  Env.DefineVar('log', TValue.CreateObj(LogInst));
end;

initialization
  pascak_engine.RegisterLoggingNatives := @InitLoggingNatives;
finalization
  if Assigned(GLogLock) then
  begin
    try GLogLock.Free; except end;
    GLogLock := nil;
  end;
end.