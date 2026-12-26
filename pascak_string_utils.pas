unit pascak_string_utils;

{$MODE OBJFPC}{$H+}

interface

  function GetUTF8CharLen(const S: string; StartIdx: Integer): Integer; inline;
  function Helper_GetUTF8Length(const S: string): Integer; inline;
  function StrEndsWith(const S, Suffix: string): Boolean; inline;

  
implementation

function GetUTF8CharLen(const S: string; StartIdx: Integer): Integer; inline;
var
  B: Byte;
begin
  if (StartIdx < 1) or (StartIdx > Length(S)) then Exit(1); // <-- PERBAIKAN: Tambahan StartIdx < 1

  B := Ord(S[StartIdx]);
  if (B and $80) = 0 then Result := 1
  else if (B and $E0) = $C0 then Result := 2
  else if (B and $F0) = $E0 then Result := 3
  else if (B and $F8) = $F0 then Result := 4
  else Result := 1; 
end;

function Helper_GetUTF8Length(const S: string): Integer; inline;
var
  i: Integer;
begin
  Result := 0;
  i := 1;
  while i <= Length(S) do
  begin
    Inc(i, GetUTF8CharLen(S, i));
    Inc(Result);
  end;
end;

// EndsWith helper (FPC StrUtils punya di versi baru, tapi aman pakai manual)
function StrEndsWith(const S, Suffix: string): Boolean; inline;
var
  L, SL: Integer;
begin
  L := Length(S);
  SL := Length(Suffix);
  if SL > L then Exit(False);
  Result := Copy(S, L - SL + 1, SL) = Suffix;
end;

end.
