unit pascak_error_handler;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils,
  pascak_error_messages;

type
  ECompilerAbort = class(Exception);
  TCompileTraceGetter = function: string of object;

  EScriptFatalError = class(Exception)
  public
    ExitCode: Integer;
    constructor Create(const Msg: string);
  end;

  EScriptRuntimeError = class(Exception)
  public
    FormattedBanner: string;
  end;

  Terror = class
  private
    function GetPreciseSnippet(const ScriptText: string;
      ALine, ACol: Integer): string;
  public
    xcol, xrow: Integer;
    
    constructor Create;
    procedure callERROR(idMSG: Integer; objErr: string;
      ALine: Integer = -1; ACol: Integer = -1);
  end;

var
  { Callback untuk compile trace — di-set oleh TCompiler, dipanggil oleh
    Terror.callERROR saat membangun banner error. }
  GenerateCompileTraceCallback: TCompileTraceGetter = nil;

threadvar
  Script: string;
  errMSG: Terror;

function SysErrorMsgs(ndxErr: Integer): string;
procedure PascakLexerError(AId: Integer; const AMessage: string;
  ALine, ACol: Integer);

implementation

uses
  StrUtils;

function SysErrorMsgs(ndxErr: Integer): string;
begin
  Result := PascakErrorMessage(ndxErr);
end;

function Terror.GetPreciseSnippet(const ScriptText: string;
  ALine, ACol: Integer): string;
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

constructor Terror.Create;
begin
  xcol := 1;
  xrow := 1;
end;

procedure Terror.callERROR(idMSG: integer; objErr: string;
  ALine: Integer = -1; ACol: Integer = -1);
var
  msgERR, Snippet, Banner: string;
  PrintLine, PrintCol: Integer;
  E: EScriptRuntimeError;
begin
  if not Assigned(Self) then
    raise EScriptFatalError.Create('errMSG nil di callERROR: ' + objErr);

  if ALine > 0 then PrintLine := ALine else PrintLine := Self.xrow;
  if ACol  > 0 then PrintCol  := ACol  else PrintCol  := Self.xcol;

  if (idMSG >= 1) and (idMSG <= 161) then
    msgERR := SysErrorMsgs(idMSG)
  else
    msgERR := 'tidak dikenal';

  Snippet := GetPreciseSnippet(Script, PrintLine, PrintCol);

  Banner := #10 +
            '=== PASCAL SCRIPT FATAL ERROR ===' + #10 +
            'Baris : ' + IntToStr(PrintLine) +
            ' | Kolom: ' + IntToStr(PrintCol) + #10 +
            'Lokasi: ' + objErr + #10 +
            'Error : ' + msgERR + #10 +
            Snippet;

  if Assigned(GenerateCompileTraceCallback) then
    Banner := Banner + #10 + GenerateCompileTraceCallback();

  Banner := Banner + #10 + '=================================';

  if objErr <> '' then
    E := EScriptRuntimeError.Create('Interpreter Halted: ' + objErr)
  else
    E := EScriptRuntimeError.Create('Interpreter Halted: ' + msgERR);

  E.FormattedBanner := Banner;
  raise E;
end;

constructor EScriptFatalError.Create(const Msg: string);
begin
  inherited;
  ExitCode := -1;
end;

procedure PascakLexerError(AId: Integer; const AMessage: string;
  ALine, ACol: Integer);
begin
  if Assigned(errMSG) then
    errMSG.callERROR(AId, AMessage, ALine, ACol)
  else
    raise Exception.Create(AMessage);
end;

end.