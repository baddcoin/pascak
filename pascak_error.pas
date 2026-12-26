unit pascak_error;

{$MODE OBJFPC}{$H+}


interface

uses
  Classes, SysUtils, syncobjs,
  pascak_error_messages;

type
  EScriptFatalError = class(Exception)
  public
    ExitCode: Integer;   // -1 = default (1)
    constructor Create(const Msg: string);
  end;

  EScriptRuntimeError = class(Exception)
  public
    FormattedBanner: string;
  end;

  ECompilerAbort = class(Exception);

  Terror = class
  private
    function GetPreciseSnippet(const ScriptText: string; ALine, ACol: Integer): string;
  public
    xcol, xrow: Integer;
    constructor Create;
    procedure callERROR(idMSG: Integer; objErr: string; ALine: Integer = -1; ACol: Integer = -1);
  end;

  { Hook supaya pascak_error TIDAK perlu `uses pascak_compiler`.
    pascak_compiler akan set pointer ini di initialization section-nya. }
  TCompileTraceFunc = function: string;

var
  GCompileTraceHook: TCompileTraceFunc = nil;

threadvar
  errMSG: Terror;
  Script: string;
  FileName: string;

var
  GThreadErrors: TStringList = nil;
  GThreadErrorsLock: TCriticalSection = nil;
  GVerboseThreadErrors: Boolean = False;

function  SysErrorMsgs(ndxErr: Integer): string;
procedure PushThreadError(const Msg: string);
procedure InitThreadErrors;
procedure FreeThreadErrors;
procedure RaiseIfNilErrMsg(const Msg: string); inline;

implementation

{ ── Exception ──────────────────────────────────────────────── }

constructor EScriptFatalError.Create(const Msg: string);
begin
  inherited;
  ExitCode := -1;
end;

{ ── Terror ─────────────────────────────────────────────────── }

constructor Terror.Create;
begin
  xcol := 1;
  xrow := 1;
end;

function Terror.GetPreciseSnippet(const ScriptText: string; ALine, ACol: Integer): string;
var
  Lines: TStringArray;
  TargetLine, PointerLine, NormalizedText: string;
  i: Integer;
begin
  if ScriptText = '' then Exit('  [Source tidak tersedia]');
  
  NormalizedText := StringReplace(ScriptText, #13#10, #10, [rfReplaceAll]);
  NormalizedText := StringReplace(NormalizedText, #13, #10, [rfReplaceAll]);
  Lines := NormalizedText.Split([#10]);
  
  if (ALine > 0) and (ALine <= Length(Lines)) then
  begin
    TargetLine := Lines[ALine - 1];
    
    // PERBAIKAN: Buat penunjuk tepat di kolom identifier
    PointerLine := '';
    for i := 1 to ACol - 1 do
    begin
      if i <= Length(TargetLine) then
      begin
        if TargetLine[i] = #9 then
          PointerLine := PointerLine + #9
        else
          PointerLine := PointerLine + ' ';
      end
      else
        PointerLine := PointerLine + ' ';
    end;
    PointerLine := PointerLine + '^--- [DI SINI]';
    
    Result := '  ' + TargetLine + #10 + '  ' + PointerLine;
  end else
    Result := '  [Baris tidak ditemukan di source code]';
end;

procedure Terror.callERROR(idMSG: integer; objErr: string;
  ALine: Integer = -1; ACol: Integer = -1);
var
  msgERR, Snippet, Banner, Trace: string;
  PrintLine, PrintCol: Integer;
  E: EScriptRuntimeError;
begin
  if not Assigned(Self) then
    raise EScriptFatalError.Create('errMSG nil di callERROR: ' + objErr);

  if ALine > 0 then PrintLine := ALine else PrintLine := Self.xrow;
  if ACol > 0 then PrintCol := ACol else PrintCol := Self.xcol;

  if (idMSG >= 1) and (idMSG <= 160) then
    msgERR := SysErrorMsgs(idMSG)
  else
    msgERR := 'tidak dikenal';

  Snippet := GetPreciseSnippet(Script, PrintLine, PrintCol);

  Banner := #10 +
            '=== PASCAL SCRIPT FATAL ERROR ===' + #10 +
            'Baris : ' + IntToStr(PrintLine) + ' | Kolom: ' + IntToStr(PrintCol) + #10 +
            'Lokasi: ' + objErr + #10 +
            'Error : ' + msgERR + #10 +
            Snippet;

  if Assigned(GCompileTraceHook) then
  begin
    Trace := GCompileTraceHook();
    if Trace <> '' then Banner := Banner + #10 + Trace;
  end;

  Banner := Banner + #10 + '=================================';

  if objErr <> '' then
    E := EScriptRuntimeError.Create('Interpreter Halted: ' + objErr)
  else
    E := EScriptRuntimeError.Create('Interpreter Halted: ' + msgERR);

  E.FormattedBanner := Banner;
  raise E;
end;

{ ── Helper ─────────────────────────────────────────────────── }

function SysErrorMsgs(ndxErr: integer): string;
begin
  Result := PascakErrorMessage(ndxErr);
end;

procedure PushThreadError(const Msg: string);
begin
  if not Assigned(GThreadErrors) then Exit;
  GThreadErrorsLock.Acquire;
  try
    if GThreadErrors.Count < 10000 then
      GThreadErrors.Add(Msg);
  finally
    GThreadErrorsLock.Release;
  end;
end;

procedure InitThreadErrors;
begin
  if not Assigned(GThreadErrors) then
  begin
    GThreadErrors := TStringList.Create;
    GThreadErrorsLock := TCriticalSection.Create;
  end;
end;

procedure FreeThreadErrors;
begin
  if Assigned(GThreadErrors) then
  begin
    GThreadErrors.Free;
    GThreadErrors := nil;
  end;
  if Assigned(GThreadErrorsLock) then
  begin
    GThreadErrorsLock.Free;
    GThreadErrorsLock := nil;
  end;
end;

procedure RaiseIfNilErrMsg(const Msg: string); inline;
begin
  if not Assigned(errMSG) then
    raise EScriptFatalError.Create(Msg);
end;

end.