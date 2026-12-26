unit pascak_sandbox;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils,
  pascak_error_handler;

threadvar
  FileName: string;

function SafeRealPathLenient(const Path: string): string;
function GetSafeSandboxedPath(const RequestedPath: string;
  const CallerFile: string = ''): string;

implementation

{$IFDEF UNIX}
function c_realpath(path: PAnsiChar; resolved: PAnsiChar): PAnsiChar;
  cdecl; external 'c' name 'realpath';
{$ENDIF}

function SafeRealPathLenient(const Path: string): string;
var
  Dir, Name, Fallback: string;
  {$IFDEF UNIX}
  Buf: array[0..4095] of Char;
  Res: PAnsiChar;
  {$ENDIF}
  {$IFDEF WINDOWS}
  H: THandle;
  WDir, WResult: WideString;
  WBuf: array[0..8191] of WideChar;
  Ret: DWORD;
  {$ENDIF}
begin
  Dir  := ExtractFileDir(Path);
  Name := ExtractFileName(Path);
  Fallback := ExpandFileName(Path);

  if (Dir = '') or (Dir = Path) then
    Exit(Fallback);

  {$IFDEF UNIX}
  try
    Res := c_realpath(PAnsiChar(AnsiString(Dir)), @Buf[0]);
    if Res = nil then
      Exit(Fallback);
    if Name = '' then
      Result := string(AnsiString(Res))
    else
      Result := IncludeTrailingPathDelimiter(string(AnsiString(Res))) + Name;
  except
    Result := Fallback;
  end;
  {$ELSE}
    {$IFDEF WINDOWS}
    WDir := WideString(Dir);
    H := CreateFileW(PWideChar(WDir), 0,
          FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
          nil,
          OPEN_EXISTING,
          FILE_FLAG_BACKUP_SEMANTICS,
          0);
    if H = INVALID_HANDLE_VALUE then
      Exit(Fallback);
    try
      Ret := GetFinalPathNameByHandleW(H, @WBuf[0], 8192, FILE_NAME_NORMALIZED);
      if (Ret = 0) or (Ret >= 8192) then
        Exit(Fallback);
      WResult := WideString(WBuf);
      if Copy(WResult, 1, 8) = '\\?\UNC\' then
        WResult := '\\' + Copy(WResult, 9, Length(WResult) - 8)
      else if Copy(WResult, 1, 4) = '\\?\' then
        WResult := Copy(WResult, 5, Length(WResult) - 4);
      if Name = '' then
        Result := string(UTF8String(WResult))
      else
        Result := IncludeTrailingPathDelimiter(string(UTF8String(WResult))) + Name;
    finally
      CloseHandle(H);
    end;
    {$ELSE}
    Result := Fallback;
    {$ENDIF}
  {$ENDIF}
end;

function GetSafeSandboxedPath(const RequestedPath: string; const CallerFile: string = ''): string;
var
  BaseDir, ExpandedPath, CleanPath: string;
  NormBase, NormExp: string;
  i, WriteIdx: Integer;
  IsInside: Boolean;
  {$IFDEF WINDOWS}
  FileNameOnly: string;
  {$ENDIF}

  procedure ThrowSandboxError(Msg: string);
  begin
    if Assigned(errMSG) then
      errMSG.callerror(44, Msg, errMSG.xrow, errMSG.xcol)
    else
      raise EScriptFatalError.Create('Sandbox Violation: ' + Msg);
  end;

begin
  SetLength(CleanPath, Length(RequestedPath));
  WriteIdx := 0;
  for i := 1 to Length(RequestedPath) do
  begin
    if RequestedPath[i] >= #32 then
    begin
      Inc(WriteIdx);
      CleanPath[WriteIdx] := RequestedPath[i];
    end;
  end;
  SetLength(CleanPath, WriteIdx);

  {$IFDEF WINDOWS}
  if (ExtractFileDrive(CleanPath) <> '') or (Pos('\', CleanPath) = 1) or (Pos('/', CleanPath) = 1) then
    ThrowSandboxError('Akses path absolut ditolak oleh Sandbox');
  {$ELSE}
  if (Length(CleanPath) > 0) and (CleanPath[1] = '/') then
    ThrowSandboxError('Akses path absolut ditolak oleh Sandbox');
  {$ENDIF}

  if CallerFile <> '' then
    BaseDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(CallerFile)))
  else if FileName <> '' then
    BaseDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(FileName)))
  else
    BaseDir := IncludeTrailingPathDelimiter(GetCurrentDir);

  ExpandedPath := ExpandFileName(BaseDir + CleanPath);

  NormBase := ExcludeTrailingPathDelimiter(SafeRealPathLenient(BaseDir));
  NormExp  := ExcludeTrailingPathDelimiter(SafeRealPathLenient(ExpandedPath));

  IsInside := False;
  if NormExp = NormBase then
    IsInside := True
  else if (Length(NormExp) > Length(NormBase)) and (Length(NormBase) > 0) then
  begin
    {$IFDEF WINDOWS}
    if SameText(Copy(NormExp, 1, Length(NormBase)), NormBase) then
    begin
      if (NormExp[Length(NormBase) + 1] = PathDelim) or
         (NormExp[Length(NormBase) + 1] = '/') then
        IsInside := True;
    end;
    {$ELSE}
    if Copy(NormExp, 1, Length(NormBase)) = NormBase then
    begin
      if NormExp[Length(NormBase) + 1] = PathDelim then
        IsInside := True;
    end;
    {$ENDIF}
  end;

  if not IsInside then
    ThrowSandboxError('Directory Traversal Terdeteksi (Dilarang menggunakan "..")');

  {$IFDEF WINDOWS}
  FileNameOnly := UpperCase(ExtractFileName(ExpandedPath));
  if (FileNameOnly = 'CON') or (FileNameOnly = 'PRN') or (FileNameOnly = 'AUX') or
     (FileNameOnly = 'NUL') or (Pos('COM', FileNameOnly) = 1) or (Pos('LPT', FileNameOnly) = 1) then
    ThrowSandboxError('Akses perangkat I/O DOS dilarang');
  {$ENDIF}

  Result := ExpandedPath;
end;

end.