unit pascak_fs_natives;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, Contnrs,
  fpjson, jsonparser,
  pascak_engine,
  pascak_sandbox,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_engine_constants,
  pascak_json;

{ Registrasi file I/O natives (fileRead, fileWrite, fileAppend, fileExists,
  fileDelete, getFiles, getDirs, makeDir) ke environment engine. }
procedure InitFSNatives(Env: TSymbolTable);

implementation

{ ═══════════════════════════════════════════════════════════════
  File I/O Natives
  ═══════════════════════════════════════════════════════════════ }

function Native_FileRead(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath, ResStr: string;
  FS: TFileStream;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileRead(path) membutuhkan tepat 1 argumen string');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  if not SysUtils.FileExists(SafePath) then Exit(TValue.CreateNull);

  try
    FS := TFileStream.Create(SafePath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size > strMax then
        raise EScriptRuntimeError.Create('IO Error: Ukuran file (' + IntToStr(FS.Size) +
          ' bytes) melampaui batas maksimal string (' + IntToStr(strMax) + ' bytes)!');

      SetLength(ResStr, FS.Size);
      if FS.Size > 0 then FS.ReadBuffer(ResStr[1], FS.Size);
      Result := TValue.CreateStr(ResStr);
    finally
      FS.Free;
    end;
  except
    on E: EScriptRuntimeError do raise;
    on E: Exception do raise EScriptRuntimeError.Create('IO Error saat membaca file: ' + E.Message);
  end;
end;

function Native_FileWrite(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath, ContentStr: string;
  FS: TFileStream;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileWrite(path, content) membutuhkan tepat 2 argumen');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  ContentStr := TValueToString(TValue(Args[1]), False);

  try
    FS := TFileStream.Create(SafePath, fmCreate or fmShareDenyWrite);
    try
      if ContentStr <> '' then
        FS.WriteBuffer(ContentStr[1], Length(ContentStr));
      Result := TValue.CreateBool(True);
    finally
      FS.Free;
    end;
  except
    on E: EScriptRuntimeError do raise;
    on E: Exception do raise EScriptRuntimeError.Create('IO Error saat menulis file: ' + E.Message);
  end;
end;

function Native_FileAppend(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath, Content: string;
  FS: TFileStream;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileAppend(path, content) membutuhkan tepat 2 argumen');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  Content := TValueToString(TValue(Args[1]), False);

  try
    try
      FS := TFileStream.Create(SafePath, fmOpenReadWrite or fmShareDenyWrite);
      FS.Position := FS.Size;
    except
      FS := TFileStream.Create(SafePath, fmCreate or fmShareDenyWrite);
    end;

    try
      if Content <> '' then FS.WriteBuffer(Content[1], Length(Content));
    finally
      FS.Free;
    end;
    Result := TValue.CreateBool(True);
  except
    on E: EScriptRuntimeError do raise;
    on E: Exception do raise EScriptRuntimeError.Create('IO Error saat append file: ' + E.Message);
  end;
end;

function Native_FileExists(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileExists(path) membutuhkan tepat 1 argumen string');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  Result := TValue.CreateBool(SysUtils.FileExists(SafePath));
end;

function Native_FileDelete(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileDelete(path) membutuhkan tepat 1 argumen string');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);

  if SysUtils.FileExists(SafePath) then
    Result := TValue.CreateBool(SysUtils.DeleteFile(SafePath))
  else
    Result := TValue.CreateBool(False);
end;

{ ═══════════════════════════════════════════════════════════════
  Directory Operations
  ═══════════════════════════════════════════════════════════════ }

function Native_GetFiles(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SR: TSearchRec;
  Arr: TValueList;
  SafePath, Filter: string;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('getFiles(path, [filter]) membutuhkan 1 atau 2 argumen.');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  SafePath := IncludeTrailingPathDelimiter(SafePath);

  if Args.Count = 2 then
  begin
    Filter := TValue(Args[1]).StrVal;
    if (Pos('/', Filter) > 0) or (Pos('\', Filter) > 0) or (Pos('..', Filter) > 0) then
      raise EScriptRuntimeError.Create('Security Error: Filter pencarian tidak boleh mengandung navigasi path direktori!');
  end
  else
    Filter := '*';

  Arr := TValueList.Create(True);
  try
    if FindFirst(SafePath + Filter, faAnyFile - faDirectory, SR) = 0 then
    begin
      try
        repeat
          if (SR.Attr and faDirectory) = 0 then
            Arr.Add(TValue.CreateStr(SR.Name));
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    end;
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

function Native_GetDirs(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SR: TSearchRec;
  Arr: TValueList;
  SafePath: string;
begin
  if Args.Count <> 1 then
    raise EScriptRuntimeError.Create('getDirs(path) membutuhkan tepat 1 argumen string.');

  SafePath := IncludeTrailingPathDelimiter(GetSafeSandboxedPath(TValue(Args[0]).StrVal));
  Arr := TValueList.Create(True);

  try
    if FindFirst(SafePath + '*', faDirectory, SR) = 0 then
    begin
      try
        repeat
          if (SR.Name <> '.') and (SR.Name <> '..') and ((SR.Attr and faDirectory) <> 0) then
            Arr.Add(TValue.CreateStr(SR.Name));
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    end;
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

function Native_MakeDir(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath: string;
begin
  if Args.Count <> 1 then
    raise EScriptRuntimeError.Create('makeDir(path) membutuhkan tepat 1 argumen string.');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);

  if SysUtils.ForceDirectories(SafePath) then
    Result := TValue.CreateBool(True)
  else
    Result := TValue.CreateBool(False);
end;

{ ═══════════════════════════════════════════════════════════════
  JSON Record I/O
  ═══════════════════════════════════════════════════════════════ }

function Native_FileWriteRecord(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath: string;
  JData: TJSONData;
  SL: TStringList;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileWriteRecord(path, dataObject) membutuhkan 2 argumen');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  JData := ConvertTValueToJSON(TValue(Args[1]));
  SL := TStringList.Create;

  try
    try
      if Assigned(JData) then
        SL.Text := JData.FormatJSON
      else
        SL.Text := 'null';

      SL.SaveToFile(SafePath);
      Result := TValue.CreateBool(True);
    except
      on E: EScriptRuntimeError do raise;
      on E: Exception do raise EScriptRuntimeError.Create('IO Error saat menulis data record: ' + E.Message);
    end;
  finally
    if Assigned(JData) then JData.Free;
    SL.Free;
  end;
end;

function Native_FileReadRecord(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  SafePath, JsonText: string;
  SL: TStringList;
  JData: TJSONData;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('fileReadRecord(path) membutuhkan 1 argumen');

  SafePath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  if not SysUtils.FileExists(SafePath) then Exit(TValue.CreateNull);

  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(SafePath);
      JsonText := SL.Text;
    except
      on E: EScriptRuntimeError do raise;
      on E: Exception do raise EScriptRuntimeError.Create('IO Error saat membaca data record: ' + E.Message);
    end;
  finally
    SL.Free;
  end;

  try
    JData := GetJSON(JsonText);
    if not Assigned(JData) then Exit(TValue.CreateNull);

    try
      Result := ConvertJSONToTValue(JData, 0);
    finally
      JData.Free;
    end;
  except
    on E: EScriptRuntimeError do raise;
    on E: Exception do
      raise EScriptRuntimeError.Create('Format Record Corrupt (Bukan struktur data valid): ' + E.Message);
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Registration
  ═══════════════════════════════════════════════════════════════ }

procedure InitFSNatives(Env: TSymbolTable);
begin
  Env.DefineVar('fileRead',        TValue.CreateNative(@Native_FileRead),        true);
  Env.DefineVar('fileWrite',       TValue.CreateNative(@Native_FileWrite),       true);
  Env.DefineVar('fileAppend',      TValue.CreateNative(@Native_FileAppend),      true);
  Env.DefineVar('fileExists',      TValue.CreateNative(@Native_FileExists),      true);
  Env.DefineVar('fileDelete',      TValue.CreateNative(@Native_FileDelete),      true);
  Env.DefineVar('fileWriteRecord', TValue.CreateNative(@Native_FileWriteRecord), true);
  Env.DefineVar('fileReadRecord',  TValue.CreateNative(@Native_FileReadRecord),  true);
  Env.DefineVar('getFiles',        TValue.CreateNative(@Native_GetFiles),        true);
  Env.DefineVar('getDirs',         TValue.CreateNative(@Native_GetDirs),         true);
  Env.DefineVar('makeDir',         TValue.CreateNative(@Native_MakeDir),         true);
end;

initialization
  pascak_engine.RegisterFSNatives := @InitFSNatives;

finalization

end.