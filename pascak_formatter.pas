unit pascak_formatter;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, Classes,
  pascak_runtime_types,
  pascak_file_io_helpers;

function FmtExtractFirstWord(const S: string): string;
function FmtExtractLastWord(const S: string): string;
function FmtIsLineComplete(const L: string): Boolean;
function NormalizeOperatorSpacing(const L: string): string;
function FormatPascakSource(const Source: string): string;

procedure FmtProcessFile(const Path: string; CheckOnly: Boolean;
  var ChangedCount, CheckedCount, ErrorCount: Integer);

implementation

function FmtExtractFirstWord(const S: string): string;
var i, j: Integer;
begin
  Result := '';
  i := 1;
  while (i <= Length(S)) and not (S[i] in ['a'..'z', 'A'..'Z', '_']) do Inc(i);
  j := i;
  while (j <= Length(S)) and (S[j] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) do Inc(j);
  if j > i then Result := LowerCase(Copy(S, i, j - i));
end;

function FmtExtractLastWord(const S: string): string;
var i, j: Integer;
begin
  Result := '';
  i := Length(S);
  while (i > 0) and not (S[i] in ['a'..'z', 'A'..'Z', '_']) do Dec(i);
  j := i;
  while (j > 0) and (S[j] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) do Dec(j);
  if i > j then Result := LowerCase(Copy(S, j + 1, i - j));
end;

function FmtIsLineComplete(const L: string): Boolean;
var
  LastCh: Char;
  LastW: string;
begin
  if (Length(L) >= 2) and (L[1] = '/') and (L[2] = '/') then
    Exit(True);
  if L = '' then Exit(True);
  LastCh := L[Length(L)];
  if LastCh = ';' then Exit(True);
  if LastCh = '{' then Exit(True);
  LastW := FmtExtractLastWord(L);
  if (LastW = 'begin') or (LastW = 'end') or (LastW = 'try') or
     (LastW = 'repeat') or (LastW = 'record') or (LastW = 'else') or
     (LastW = 'then') or (LastW = 'do') or (LastW = 'of') or
     (LastW = 'except') or (LastW = 'finally') then
    Exit(True);
  Result := False;
end;

function NormalizeOperatorSpacing(const L: string): string;
var
  i, Len: Integer;
  C, PrevC: Char;
  InStr: Boolean;
  Quote: Char;
  InLine, InBlk: Boolean;
  OpSet: set of Char;

  function LastNonSpace(FromPos: Integer): Char;
  var k: Integer;
  begin
    k := FromPos - 1;
    while (k >= 1) and (L[k] = ' ') do Dec(k);
    if k >= 1 then Result := L[k] else Result := #0;
  end;

  function IsCompoundAt(Idx: Integer): Boolean;
  var a, b: Char;
  begin
    Result := False;
    if (Idx < 1) or (Idx >= Len) then Exit;
    a := L[Idx]; b := L[Idx + 1];
    Result := ((a = ':') and (b = '=')) or
              ((a = '<') and ((b = '=') or (b = '>'))) or
              ((a = '>') and (b = '=')) or
              ((a = '=') and (b = '=')) or
              ((a = '!') and (b = '=')) or
              ((a = '+') and (b = '=')) or
              ((a = '-') and (b = '=')) or
              ((a = '*') and (b = '=')) or
              ((a = '/') and (b = '=')) or
              ((a = '%') and (b = '='));
  end;

  procedure StripTrailingSpaces;
  begin
    while (Length(Result) > 0) and (Result[Length(Result)] = ' ') do
      SetLength(Result, Length(Result) - 1);
  end;

begin
  Result := '';
  Len := Length(L);
  if Len = 0 then Exit;
  OpSet := ['+', '-', '*', '/', '%', '<', '>', '=', '!'];
  InStr := False; Quote := #0;
  InLine := False; InBlk := False;

  i := 1;
  while i <= Len do
  begin
    C := L[i];

    if InStr then
    begin
      Result := Result + C;
      if (C = Quote) and ((i = 1) or (L[i - 1] <> '\')) then
        InStr := False;
      Inc(i); Continue;
    end;

    if InLine then
    begin
      Result := Result + C;
      Inc(i); Continue;
    end;

    if InBlk then
    begin
      Result := Result + C;
      if (C = '*') and (i < Len) and (L[i + 1] = '/') then
      begin
        Result := Result + '/'; Inc(i, 2); InBlk := False; Continue;
      end;
      Inc(i); Continue;
    end;

    if (C = '"') or (C = #39) then
    begin
      InStr := True; Quote := C;
      Result := Result + C; Inc(i); Continue;
    end;

    if (C = '/') and (i < Len) and (L[i + 1] = '/') then
    begin
      InLine := True;
      Result := Result + '//'; Inc(i, 2); Continue;
    end;

    if (C = '/') and (i < Len) and (L[i + 1] = '*') then
    begin
      InBlk := True;
      Result := Result + '/*'; Inc(i, 2); Continue;
    end;

    if IsCompoundAt(i) then
    begin
      StripTrailingSpaces;
      if Length(Result) > 0 then Result := Result + ' ';
      Result := Result + C + L[i + 1];
      Inc(i, 2);
      while (i <= Len) and (L[i] = ' ') do Inc(i);
      if i <= Len then Result := Result + ' ';
      Continue;
    end;

    if C in OpSet then
    begin
      if C in ['+', '-'] then
      begin
        PrevC := LastNonSpace(i);
        if (PrevC = #0) or (PrevC in ['(', '[', '{', ',', ';', ':',
             '=', '<', '>', '!', '+', '-', '*', '/', '%']) then
        begin
          Result := Result + C; Inc(i); Continue;
        end;
      end;

      StripTrailingSpaces;
      if Length(Result) > 0 then Result := Result + ' ';
      Result := Result + C;
      Inc(i);
      while (i <= Len) and (L[i] = ' ') do Inc(i);
      if i <= Len then Result := Result + ' ';
      Continue;
    end;

    Result := Result + C;
    Inc(i);
  end;
end;

function FormatPascakSource(const Source: string): string;
var
  Lines: TStringArray;
  OutLines: TStringList;
  Stack: array of TFormatBlockKind;
  StackTop, i, Indent, EffectiveIndent: Integer;
  Line, Trimmed, LowerTrimmed, FirstWord, LastWord: string;
  PrevComplete: Boolean;
  PrevBlank: Boolean;
  IsCloser: Boolean;

  procedure Push(K: TFormatBlockKind);
  begin
    if StackTop >= Length(Stack) then
      SetLength(Stack, Length(Stack) + 32);
    Stack[StackTop] := K;
    Inc(StackTop);
  end;

  function Pop: TFormatBlockKind;
  begin
    if StackTop <= 0 then Exit(fbkNone);
    Dec(StackTop);
    Result := Stack[StackTop];
  end;

  function Peek: TFormatBlockKind;
  begin
    if StackTop <= 0 then Exit(fbkNone);
    Result := Stack[StackTop - 1];
  end;

  function StripCR(const L: string): string;
  begin
    Result := L;
    if (Length(Result) > 0) and (Result[Length(Result)] = #13) then
      SetLength(Result, Length(Result) - 1);
  end;

begin
  Lines := Source.Split([#10]);
  OutLines := TStringList.Create;
  SetLength(Stack, 32);
  StackTop := 0;
  Indent := 0;
  PrevComplete := True;
  PrevBlank := False;

  try
    for i := 0 to High(Lines) do
    begin
      Line := StripCR(Lines[i]);
      Trimmed := Trim(Line);

      if Trimmed = '' then
      begin
        if (OutLines.Count > 0) and (not PrevBlank) then
        begin
          OutLines.Add('');
          PrevBlank := True;
        end;
        Continue;
      end;
      PrevBlank := False;

      Trimmed := NormalizeOperatorSpacing(Trimmed);
      LowerTrimmed := LowerCase(Trimmed);
      FirstWord := FmtExtractFirstWord(Trimmed);
      LastWord := FmtExtractLastWord(Trimmed);

      IsCloser := (FirstWord = 'end') or (FirstWord = 'until') or
                  ((Length(Trimmed) > 0) and (Trimmed[1] = '}'));
      if IsCloser then
      begin
        Pop;
        if Indent > 0 then Dec(Indent);
      end;

      EffectiveIndent := Indent;

      if (FirstWord = 'except') or (FirstWord = 'finally') then
      begin
        if EffectiveIndent > 0 then Dec(EffectiveIndent);
      end
      else if FirstWord = 'else' then
      begin
        if Peek = fbkCase then
          if EffectiveIndent > 0 then Dec(EffectiveIndent);
      end
      else if (not PrevComplete) and (Peek <> fbkBrace) and (not IsCloser) then
        Inc(EffectiveIndent);

      if EffectiveIndent < 0 then EffectiveIndent := 0;

      OutLines.Add(StringOfChar(' ', EffectiveIndent * 2) + Trimmed);

      if LastWord = 'begin' then
      begin Push(fbkBegin); Inc(Indent); end
      else if LastWord = 'try' then
      begin Push(fbkTry); Inc(Indent); end
      else if LastWord = 'repeat' then
      begin Push(fbkRepeat); Inc(Indent); end
      else if LastWord = 'record' then
      begin Push(fbkRecord); Inc(Indent); end
      else if (FirstWord = 'case') and (Pos(' of', LowerTrimmed) > 0) then
      begin Push(fbkCase); Inc(Indent); end
      else if (Length(Trimmed) > 0) and (Trimmed[Length(Trimmed)] = '{') and
              (Pos('//', Trimmed) = 0) then
      begin Push(fbkBrace); Inc(Indent); end;

      PrevComplete := FmtIsLineComplete(Trimmed);
    end;

    Result := OutLines.Text;
  finally
    OutLines.Free;
  end;
end;

procedure FmtProcessFile(const Path: string; CheckOnly: Boolean;
  var ChangedCount, CheckedCount, ErrorCount: Integer);
var
  Source, Formatted: string;
begin
  Inc(CheckedCount);
  if not FmtReadFile(Path, Source) then
  begin
    Writeln('ERROR: tidak bisa baca ', Path);
    Inc(ErrorCount);
    Exit;
  end;

  try
    Formatted := FormatPascakSource(Source);
  except
    on E: Exception do
    begin
      Writeln('ERROR: format gagal pada ', Path, ' — ', E.Message);
      Inc(ErrorCount);
      Exit;
    end;
  end;

  if Formatted = Source then
  begin
    Writeln('  OK    ', Path);
    Exit;
  end;

  Inc(ChangedCount);

  if CheckOnly then
  begin
    Writeln('  REFORMAT ', Path);
    Exit;
  end;

  if not FmtWriteFile(Path, Formatted) then
  begin
    Writeln('ERROR: tidak bisa tulis ', Path);
    Inc(ErrorCount);
    Exit;
  end;

  Writeln('  FORMAT ', Path);
end;

end.