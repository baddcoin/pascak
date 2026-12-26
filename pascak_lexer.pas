unit pascak_lexer;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, pascak_token;

const
  LEXER_MAX_DIGITS = 16;
  LEXER_MAX_STRING = 1048576;

type
  TLexerErrorProc = procedure(AId: Integer; const AMessage: string; ALine, ACol: Integer);

  TLexer = class
  private
    FText: string;
    FLen: Integer;
    FPos: Integer;
    FChar: Char;
    FLine, FCol: Integer;
    FHasPendingIf: Boolean;
    procedure Advance;
    function Peek: Char;
    function ParseIdOrKeyword: TToken;
    function ParseNumber: TToken;
    function ParseString: TToken;
  public
    constructor Create(const AText: string);
    function GetNextToken: TToken;
  end;

procedure SetLexerErrorHandler(AHandler: TLexerErrorProc);
procedure SetLexerFormatSettings(const ASettings: TFormatSettings);

implementation

var
  GLexerErrorHandler: TLexerErrorProc = nil;
  GFormatSettings: TFormatSettings;

procedure SetLexerErrorHandler(AHandler: TLexerErrorProc);
begin
  GLexerErrorHandler := AHandler;
end;

procedure SetLexerFormatSettings(const ASettings: TFormatSettings);
begin
  GFormatSettings := ASettings;
end;

procedure LexerReportError(AId: Integer; const AMessage: string; ALine, ACol: Integer);
begin
  if Assigned(GLexerErrorHandler) then
    GLexerErrorHandler(AId, AMessage, ALine, ACol)
  else
    raise Exception.Create(AMessage);
end;

constructor TLexer.Create(const AText: string); 
begin 
    FText := AText; 
    FLen := Length(AText); 
    FPos := 1; 
    FLine := 1; 
    FCol := 1;  
    FHasPendingIf := False;

    if Length(FText) > 0 then 
        FChar := FText[1] 
    else FChar := #0; 
end;

procedure TLexer.Advance; 
begin
  if FChar = #10 then 
  begin 
    Inc(FLine);
    FCol := 1; 
  end else if FChar <> #13 then Inc(FCol);

  Inc(FPos);
  if FPos <= FLen then FChar := FText[FPos] else FChar := #0; // <-- GUNAKAN FLen
end;

function TLexer.Peek: Char; 
begin 
    if FPos < FLen then Result := FText[FPos+1] else Result := #0; // <-- GUNAKAN FLen
end;

function TLexer.ParseIdOrKeyword: TToken;
var 
  s: string;
  StartPos: Integer;
begin
  if ((FChar = 'f') or (FChar = 'F')) and ((Peek = '"') or (Peek = '''')) then
  begin
    Advance; 
    Result := ParseString; 
    Result.Typ := ttFString; 
    Exit;
  end;
  
  StartPos := FPos;
  
  while FChar in ['a'..'z', 'A'..'Z', '0'..'9', '_'] do 
    Advance; 
  
  s := Copy(FText, StartPos, FPos - StartPos);
  Result.Str := s; 
  
  case s of
    'if':       Result.Typ := ttIf;
    'then':     Result.Typ := ttThen;
    'elif', 'elseif':
      begin
        FHasPendingIf := True;
        Result.Typ := ttElse;
        Result.Str := 'else';
      end;
    'else':     Result.Typ := ttElse;
    'case':     Result.Typ := ttCase;
    'of':       Result.Typ := ttOf;
    'while':    Result.Typ := ttWhile;
    'do':       Result.Typ := ttDo;
    'begin':    Result.Typ := ttBegin;
    'end':      Result.Typ := ttEnd;
    'var':      Result.Typ := ttVar;
    'const':    Result.Typ := ttConst;
    'enum':     Result.Typ := ttEnum;
    'function', 'method': Result.Typ := ttFunction;
    'class':    Result.Typ := ttClass;
    'record':   Result.Typ := ttRecord;
    'new':      Result.Typ := ttNew;
    'and':      Result.Typ := ttAnd;
    'or':       Result.Typ := ttOr;
    'for':      Result.Typ := ttFor;
    'to':       Result.Typ := ttTo;
    'in':       Result.Typ := ttIn;
    'return':   Result.Typ := ttReturn;
    'break':    Result.Typ := ttBreak;
    'continue': Result.Typ := ttContinue;
    'not':      Result.Typ := ttNot;
    'mod':      Result.Typ := ttMod;
    'try':      Result.Typ := ttTry;
    'catch':    Result.Typ := ttCatch;
    'finally':  Result.Typ := ttFinally;
    'true':     Result.Typ := ttTrue;
    'false':    Result.Typ := ttFalse;
    'null', 'nil': Result.Typ := ttNull; 
    'import':   Result.Typ := ttImport;
    'repeat':   Result.Typ := ttRepeat;
    'until':    Result.Typ := ttUntil;
    'lambda':   Result.Typ := ttLambda;
    'lock':     Result.Typ := ttLock;
    'yield':    Result.Typ := ttYield; 
    'defer':    Result.Typ := ttDefer; 
    'downto':   Result.Typ := ttDownto;
    'step':     Result.Typ := ttStep;
    'throw':    Result.Typ := ttThrow;  
  else
    Result.Typ := ttId;
  end;
end;

function TLexer.ParseNumber: TToken;
var 
  Combined: string;
  HasDot, HasExponent: Boolean;
begin 
  Combined := ''; 
  HasDot := False;
  HasExponent := False;

  while True do 
  begin 
    if Length(Combined) > (LEXER_MAX_DIGITS * 2) then
    begin
      LexerReportError(32, 'TLexer.ParseNumber: Ukuran angka melebih batas memori', FLine, FCol);
      Break;
    end;

    if FChar in ['0'..'9'] then
    begin
      Combined := Combined + FChar;
      Advance;
    end else 
    if (FChar = '.') and not HasDot and not HasExponent then 
    begin
      if Peek in ['0'..'9'] then
      begin
        HasDot := True;
        Combined := Combined + FChar;
        Advance;
      end else Break; 
    end else 
    if (FChar in ['e', 'E']) and not HasExponent and (Length(Combined) > 0) then
    begin
      HasExponent := True;
      Combined := Combined + FChar;
      Advance;
      if FChar in ['+', '-'] then
      begin
        Combined := Combined + FChar;
        Advance;
      end;
    end else Break; 
  end; 

  if (Length(Combined) > 0) and (Combined[1] = '.') then
    Combined := '0' + Combined;

  // PERBAIKAN LOGIKA: Pengecekan eksistensi string mencegah error TryStrToFloat pada string kosong.
  if (Combined <> '') and TryStrToFloat(Combined, Result.Num, GFormatSettings) then
  begin
    Result.Typ := ttNum;
    Result.Str := Combined;
  end else
  begin
    LexerReportError(33, 'TLexer.ParseNumber: Format angka tidak valid', FLine, FCol); 
    Result.Typ := ttNull; 
    Result.Num := 0;
    Result.Str := '0';
  end;
end;

function TLexer.ParseString: TToken;
var 
  S: string; 
  QuoteChar, C: Char;
begin 
  QuoteChar := FChar; 
  S := ''; // Serahkan alokasi memori ke FPC Internal Heap Manager
  
  Advance;   
  
  while (FChar <> #0) do 
  begin 
    if Length(S) >= LEXER_MAX_STRING then 
    begin
      LexerReportError(40, 'Buffer string internal melampaui batas', FLine, FCol);
      Break;
    end;

    if FChar = '\' then 
    begin
      Advance;
      if FChar = #0 then Break; 

      case FChar of
        'n': C := #10;
        'r': C := #13;
        't': C := #9;
        '"': C := '"';
        '''': C := '''';
        '\': C := '\';
        else C := FChar;
      end;
      
      S := S + C; // Reallocation ditangani aman oleh engine secara logaritmik
      Advance;
      Continue;    
    end;

    if FChar = QuoteChar then
    begin
      if Peek = QuoteChar then 
      begin
        S := S + QuoteChar; 
        Advance; Advance; 
        Continue;
      end else 
        Break; 
    end;
    
    S := S + FChar; 
    Advance; 
  end; 
  
  if FChar = QuoteChar then 
    Advance
  else 
    LexerReportError(20, 'TLexer.ParseString', FLine, FCol); 

  Result.Typ := ttStr; 
  Result.Str := S; 
end;

function TLexer.GetNextToken: TToken;
var 
  SkipLoop: Boolean;
  StartLine, StartCol: Integer; 
begin
  if FHasPendingIf then
  begin
    FHasPendingIf := False;
    Result.Typ := ttIf;
    Result.Str := 'if';
    Result.Num := 0;
    Result.Line := FLine;
    Result.Col := FCol - 4;
    Exit;
  end;
  SkipLoop := True;
  while SkipLoop do
  begin
    while FChar in [' ', #9, #10, #13] do Advance;

    if (FChar = '/') and (Peek = '/') then
    begin
      while (FChar <> #10) and (FChar <> #0) do Advance; 
      Continue; 
    end else
    
    if (FChar = '/') and (Peek = '*') then 
    begin
      Advance; Advance; 
      while (FChar <> #0) and not ((FChar = '*') and (Peek = '/')) do Advance;
      
      if FChar = #0 then 
      begin
        LexerReportError(28,'GetNextToken (Unclosed Block Comment)',FLine, FCol);
        SkipLoop := False; 
        Break; 
      end else
      begin
        Advance; Advance; 
        Continue; 
      end;
    end else
    begin
      SkipLoop := False; 
    end;
  end;

  StartLine := FLine;   
  StartCol  := FCol;  

  if FChar = #0 then 
  begin 
    Result.Typ := ttEOF; Result.Str := ''; Result.Line := StartLine; Result.Col := StartCol; Exit;
  end;

  if (FChar in ['0'..'9']) or ((FChar = '.') and (Peek in ['0'..'9'])) then 
  begin
    Result := ParseNumber;
    Result.Line := StartLine;
    Result.Col := StartCol;
    Exit;
  end;

  if FChar in ['a'..'z', 'A'..'Z', '_'] then 
  begin
    Result := ParseIdOrKeyword;
    Result.Line := StartLine;
    Result.Col := StartCol;
    Exit;
  end;

  if (FChar = '''') or (FChar = '"') then 
  begin
    Result := ParseString;
    Result.Line := StartLine;
    Result.Col := StartCol;
    Exit;
  end;

  Result.Str := FChar;
  Result.Line := StartLine;
  Result.Col := StartCol;

  case FChar of
    '+': if Peek = '=' then begin Advance; Result.Typ := ttPlusAssign; Result.Str := '+='; end else Result.Typ := ttPlus;
    '-': if Peek = '=' then begin Advance; Result.Typ := ttMinusAssign; Result.Str := '-='; end else Result.Typ := ttMinus;
    '*': if Peek = '=' then begin Advance; Result.Typ := ttMulAssign; Result.Str := '*='; end else Result.Typ := ttMul;
    '/': if Peek = '=' then begin Advance; Result.Typ := ttDivAssign; Result.Str := '/='; end else Result.Typ := ttDiv;
    '%': if Peek = '=' then begin Advance; Result.Typ := ttModAssign; Result.Str := '%='; end else Result.Typ := ttMod;
    '(': Result.Typ := ttLParen; 
    ')': Result.Typ := ttRParen; 
    '[': Result.Typ := ttLBracket; 
    ']': Result.Typ := ttRBracket; 
    '.': 
      begin
        // PERBAIKAN: Kembalikan ke FPos + 2.
        // FChar = Titik 1 (FPos)
        // Peek = Titik 2 (FPos + 1)
        // Titik 3 harus berada di FPos + 2
        if (Peek = '.') and (FPos + 2 <= Length(FText)) and (FText[FPos + 2] = '.') then
        begin
          Advance; Advance; 
          Result.Typ := ttSpread; 
          Result.Str := '...';
        end else 
        begin
          Result.Typ := ttDot; 
        end;
      end;
    ';': Result.Typ := ttSemiColon; 
    ',': Result.Typ := ttComma;
    '{': Result.Typ := ttLBrace;
    '}': Result.Typ := ttRBrace;
    '?': 
      begin
        if Peek = '.' then
        begin
          Advance;
          Result.Typ := ttOptionalDot;
          Result.Str := '?.';
        end
        else if Peek = '?' then
        begin
          Advance;
          Result.Typ := ttNullCoalesce;
          Result.Str := '??';
        end
        else
        begin
          Result.Typ := ttQuestion;
          Result.Str := '?';
        end;
      end;
    ':': if Peek = '=' then 
         begin 
            Advance; 
            Result.Typ := ttAssign; 
            Result.Str := ':='; 
         end else 
         begin
            Result.Typ := ttColon; 
            Result.Str := ':';
         end;   
    '=': if Peek = '=' then 
         begin 
            Advance; 
            Result.Typ := ttEqual; 
            Result.Str := '=='; 
         end else 
         begin
            Result.Typ := ttAssign; 
            Result.Str := '='; 
         end;
    '<': if Peek = '=' then begin Advance; Result.Typ := ttLessEqual; Result.Str := '<='; end 
         else if Peek = '>' then begin Advance; Result.Typ := ttNotEqual; Result.Str := '<>'; end // <-- FITUR BARU: <>
         else Result.Typ := ttLess;
    '>': if Peek = '=' then begin Advance; Result.Typ := ttGreaterEqual; Result.Str := '>='; end 
         else Result.Typ := ttGreater;
    '!': if Peek = '=' then begin Advance; Result.Typ := ttNotEqual; Result.Str := '!='; end
         else begin Result.Typ := ttNot; Result.Str := '!'; end;
    else begin 
        LexerReportError(21,'TLexer.GetNextToken',FLine, FCol); 
    end;
  end;
  
  Advance;
end;


initialization
  GFormatSettings := DefaultFormatSettings;
  GFormatSettings.DecimalSeparator := '.';

end.
