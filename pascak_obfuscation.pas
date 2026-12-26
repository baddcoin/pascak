unit pascak_obfuscation;

{$MODE OBJFPC}{$H+}

interface
uses
  Classes, SysUtils
  {$IFDEF WINDOWS}, Windows{$ENDIF};
  
type
  TSHA256Ctx = record
    State: array[0..7] of Cardinal;
    Buffer: array[0..63] of Byte;
    BufLen: Integer;
    TotalLen: QWord;
  end;
  TAESContext = record
    RoundKey: array[0..59] of Cardinal;   // max 60 words (AES-256)
    Nr: Integer;                         // 10, 12, 14
  end;
  
  function ObfuscateString(const S: string; const Key: string = ''): string;
  function DeobfuscateString(const S: string; const Key: string = ''): string;
  function XOREncryptString(const S: string; KeyOffset: Integer): string;
  function XORDecryptString(const S: string; KeyOffset: Integer): string; inline;
 
  //  Base64 (RFC 4648)
  function Base64Encode(const Data: RawByteString): string;
  function Base64Decode(const S: string): RawByteString;
  function SecureRandomBytes(Count: Integer): RawByteString;

  function BytesToHex(const Data: RawByteString): string;
  function HexToBytes(const Hex: string): RawByteString;
  function SHA256Bytes(const Data: RawByteString): RawByteString;
  function StrToRawBytes(const S: string): RawByteString; inline;
  function RawBytesToStr(const B: RawByteString): string; inline;

const
  OBFS_KEY: array[0..15] of Byte = (
    $4A, $7B, $C3, $1F, $9E, $22, $F8, $56, 
    $A1, $3D, $88, $B4, $6F, $D2, $0E, $55
  );

  B64_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

  K256: array[0..63] of Cardinal = (
    $428A2F98, $71374491, $B5C0FBCF, $E9B5DBA5,
    $3956C25B, $59F111F1, $923F82A4, $AB1C5ED5,
    $D807AA98, $12835B01, $243185BE, $550C7DC3,
    $72BE5D74, $80DEB1FE, $9BDC06A7, $C19BF174,
    $E49B69C1, $EFBE4786, $0FC19DC6, $240CA1CC,
    $2DE92C6F, $4A7484AA, $5CB0A9DC, $76F988DA,
    $983E5152, $A831C66D, $B00327C8, $BF597FC7,
    $C6E00BF3, $D5A79147, $06CA6351, $14292967,
    $27B70A85, $2E1B2138, $4D2C6DFC, $53380D13,
    $650A7354, $766A0ABB, $81C2C92E, $92722C85,
    $A2BFE8A1, $A81A664B, $C24B8B70, $C76C51A3,
    $D192E819, $D6990624, $F40E3585, $106AA070,
    $19A4C116, $1E376C08, $2748774C, $34B0BCB5,
    $391C0CB3, $4ED8AA4A, $5B9CCA4F, $682E6FF3,
    $748F82EE, $78A5636F, $84C87814, $8CC70208,
    $90BEFFFA, $A4506CEB, $BEF9A3F7, $C67178F2
  );
  
var
  BytecodeObfuscationKey: string = 'Pascak-Default-Key-Change-Me-2024!';
  AES_IVCounter: Integer = 0;

implementation

function ObfuscateString(const S: string; const Key: string = ''): string;
var
  EffectiveKey: string;
  KeyHash, IV: Cardinal;
  i, KeyLen: Integer;
  B, KeyByte: Byte;
begin
  if S = '' then
  begin
    Result := '';
    Exit;
  end;
  
  // Pilih key
  if Key <> '' then
    EffectiveKey := Key
  else
    EffectiveKey := BytecodeObfuscationKey;
  
  KeyLen := Length(EffectiveKey);
  if KeyLen = 0 then
    EffectiveKey := 'default';
    KeyLen := Length(EffectiveKey);
  
  // Derive key hash (FNV-1a) + IV unik per string
  KeyHash := 2166136261;
  for i := 1 to KeyLen do
    KeyHash := (KeyHash xor Cardinal(Ord(EffectiveKey[i]))) * Cardinal(16777619);
  
  IV := KeyHash;
  // IV berdasarkan panjang string + counter, agar string yang sama tidak
  // menghasilkan cipher yang sama (untuk pattern analysis resistance)
  IV := IV xor Cardinal(Length(S) * 2654435761);
  IV := IV xor Cardinal(AES_IVCounter);
  Inc(AES_IVCounter);
  
  // Encrypt dengan XOR stream cipher sederhana
  SetLength(Result, Length(S) + 8);   // 8 bytes untuk IV header
  
  // Tulis IV di 4 bytes pertama (little-endian)
  Result[1] := Char(IV and $FF);
  Result[2] := Char((IV shr 8) and $FF);
  Result[3] := Char((IV shr 16) and $FF);
  Result[4] := Char((IV shr 24) and $FF);
  
  // Counter initialization untuk stream
  KeyHash := IV;
  
  // Encrypt body
  for i := 1 to Length(S) do
  begin
    // Update stream key (LCG-based)
    KeyHash := KeyHash * 1664525 + 1013904223;
    
    // Mix dengan key material
    B := Ord(S[i]);
    KeyByte := Byte((KeyHash shr 16) xor 
                    (KeyHash shr 8) xor 
                    KeyHash xor
                    Ord(EffectiveKey[((i - 1) mod KeyLen) + 1]));
    B := B xor KeyByte;
    
    Result[i + 4] := Char(B);
  end;
  
  // Checksum 4 bytes terakhir (anti-tamper sederhana)
  KeyHash := 2166136261;
  for i := 1 to Length(Result) - 4 do
    KeyHash := (KeyHash xor Cardinal(Ord(Result[i]))) * Cardinal(16777619);
    
  Result[Length(Result) - 3] := Char(KeyHash and $FF);
  Result[Length(Result) - 2] := Char((KeyHash shr 8) and $FF);
  Result[Length(Result) - 1] := Char((KeyHash shr 16) and $FF);
  Result[Length(Result)]     := Char((KeyHash shr 24) and $FF);
end;

function DeobfuscateString(const S: string; const Key: string = ''): string;
var
  EffectiveKey: string;
  KeyHash, IV, StoredChecksum, ComputedChecksum: Cardinal;
  i, KeyLen, BodyLen: Integer;
  B, KeyByte: Byte;
begin
  Result := '';
  
  // Minimal 8 bytes (4 IV + 4 checksum)
  if Length(S) < 8 then Exit;
  
  // Pilih key
  if Key <> '' then
    EffectiveKey := Key
  else
    EffectiveKey := BytecodeObfuscationKey;
  
  KeyLen := Length(EffectiveKey);
  if KeyLen = 0 then
  begin
    EffectiveKey := 'default';
    KeyLen := Length(EffectiveKey);
  end;
  
  // Baca IV dari 4 byte pertama
  IV := Cardinal(Ord(S[1])) or
        (Cardinal(Ord(S[2])) shl 8) or
        (Cardinal(Ord(S[3])) shl 16) or
        (Cardinal(Ord(S[4])) shl 24);
  
  // Baca stored checksum dari 4 byte terakhir
  StoredChecksum := Cardinal(Ord(S[Length(S) - 3])) or
                    (Cardinal(Ord(S[Length(S) - 2])) shl 8) or
                    (Cardinal(Ord(S[Length(S) - 1])) shl 16) or
                    (Cardinal(Ord(S[Length(S)])) shl 24);
  
  // Verify checksum sebelum decrypt
  ComputedChecksum := 2166136261;
  for i := 1 to Length(S) - 4 do
    ComputedChecksum := (ComputedChecksum xor Cardinal(Ord(S[i]))) * Cardinal(16777619);
  
  if StoredChecksum <> ComputedChecksum then
  begin
    // Checksum mismatch — return empty (tampered atau corrupt)
    Exit;
  end;
  
  // Body length = total - 4 (IV) - 4 (checksum)
  BodyLen := Length(S) - 8;
  if BodyLen <= 0 then Exit;
  
  SetLength(Result, BodyLen);
  
  // Init stream counter
  KeyHash := IV;
  
  // Decrypt body
  for i := 1 to BodyLen do
  begin
    // Update stream key
    KeyHash := KeyHash * 1664525 + 1013904223;
    
    // Mix dengan key material
    KeyByte := Byte((KeyHash shr 16) xor 
                    (KeyHash shr 8) xor 
                    KeyHash xor
                    Ord(EffectiveKey[((i - 1) mod KeyLen) + 1]));
    
    B := Ord(S[i + 4]) xor KeyByte;
    Result[i] := Char(B);
  end;
end;

function XOREncryptString(const S: string; KeyOffset: Integer): string;
var
  i: Integer;
  B: Byte;
begin
  SetLength(Result, Length(S));
  for i := 1 to Length(S) do
  begin
    B := Ord(S[i]) xor OBFS_KEY[(i + KeyOffset) mod 16];
    Result[i] := Char(B);
  end;
end;

// Decrypt = encrypt (XOR is symmetric)
function XORDecryptString(const S: string; KeyOffset: Integer): string; inline;
begin
  Result := XOREncryptString(S, KeyOffset);
end;

function Base64Encode(const Data: RawByteString): string;
var
  i, OutLen: Integer;
  B0, B1, B2: Byte;
begin
  if Length(Data) = 0 then Exit('');
  OutLen := ((Length(Data) + 2) div 3) * 4;
  SetLength(Result, OutLen);

  i := 1;
  while i <= Length(Data) do
  begin
    B0 := Byte(Data[i]);
    B1 := 0; B2 := 0;
    if i + 1 <= Length(Data) then B1 := Byte(Data[i+1]);
    if i + 2 <= Length(Data) then B2 := Byte(Data[i+2]);

    Result[((i-1) div 3) * 4 + 1] := B64_CHARS[(B0 shr 2) + 1];
    Result[((i-1) div 3) * 4 + 2] := B64_CHARS[(((B0 and 3) shl 4) or (B1 shr 4)) + 1];
    if i + 1 <= Length(Data) then
      Result[((i-1) div 3) * 4 + 3] := B64_CHARS[(((B1 and 15) shl 2) or (B2 shr 6)) + 1]
    else
      Result[((i-1) div 3) * 4 + 3] := '=';
    if i + 2 <= Length(Data) then
      Result[((i-1) div 3) * 4 + 4] := B64_CHARS[(B2 and 63) + 1]
    else
      Result[((i-1) div 3) * 4 + 4] := '=';

    Inc(i, 3);
  end;
end;

function Base64Decode(const S: string): RawByteString;
var
  i, OutLen, Idx: Integer;
  C0, C1, C2, C3: Byte;
  Clean: string;

  function DecodeChar(C: Char): Integer;
  begin
    case C of
      'A'..'Z': Result := Ord(C) - Ord('A');
      'a'..'z': Result := Ord(C) - Ord('a') + 26;
      '0'..'9': Result := Ord(C) - Ord('0') + 52;
      '+': Result := 62;
      '/': Result := 63;
      '=', #0: Result := -1;
    else
      Result := -1;
    end;
  end;

begin
  // Strip whitespace
  Clean := '';
  for i := 1 to Length(S) do
    if S[i] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '/', '='] then
      Clean := Clean + S[i];

  if Length(Clean) = 0 then Exit('');
  OutLen := (Length(Clean) div 4) * 3;
  if (Length(Clean) >= 1) and (Clean[Length(Clean)] = '=') then Dec(OutLen);
  if (Length(Clean) >= 2) and (Clean[Length(Clean)-1] = '=') then Dec(OutLen);

  SetLength(Result, OutLen);
  Idx := 0;
  i := 1;
  while i + 3 <= Length(Clean) do
  begin
    C0 := DecodeChar(Clean[i]);
    C1 := DecodeChar(Clean[i+1]);
    C2 := DecodeChar(Clean[i+2]);
    C3 := DecodeChar(Clean[i+3]);

    if Idx < OutLen then begin Result[Idx + 1] := Char((C0 shl 2) or (C1 shr 4)); Inc(Idx); end;
    if (Idx < OutLen) and (C2 >= 0) then begin Result[Idx + 1] := Char(((C1 and 15) shl 4) or (C2 shr 2)); Inc(Idx); end;
    if (Idx < OutLen) and (C3 >= 0) then begin Result[Idx + 1] := Char(((C2 and 3) shl 6) or C3); Inc(Idx); end;

    Inc(i, 4);
  end;
end;

{$IFDEF UNIX}
function ReadDevURandom(Count: Integer): RawByteString;
var
  F: TFileStream;
begin
  if Count <= 0 then Exit('');
  SetLength(Result, Count);
  
  { Try /dev/urandom first (fast, non-blocking after boot) }
  if FileExists('/dev/urandom') then
  begin
    try
      F := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
      try
        F.ReadBuffer(Result[1], Count);
      finally
        F.Free;
      end;
      Exit;
    except
      { fall through to /dev/random }
    end;
  end;
  
  { Fallback: /dev/random (may block on entropy starvation, but reliable) }
  if not FileExists('/dev/random') then
    raise Exception.Create('ReadDevURandom: neither /dev/urandom nor /dev/random available');
  
  F := TFileStream.Create('/dev/random', fmOpenRead or fmShareDenyNone);
  try
    F.ReadBuffer(Result[1], Count);
  finally
    F.Free;
  end;
end;
{$ENDIF}

function SecureRandomBytes(Count: Integer): RawByteString;
begin
  if Count <= 0 then
    Exit('');
  
  {$IFDEF UNIX}
  Result := ReadDevURandom(Count);
  {$ENDIF}
  
  {$IFDEF WINDOWS}
  var
    HProv: HCRYPTPROV;
    Ok: BOOL;
  begin
    SetLength(Result, Count);
    if not CryptAcquireContextA(@HProv, nil, nil, PROV_RSA_FULL, CRYPT_VERIFYCONTEXT) then
      raise Exception.CreateFmt(
        'SecureRandomBytes: CryptAcquireContextA failed (err=%d)',
        [GetLastError]);
    try
      Ok := CryptGenRandom(HProv, DWORD(Count), PByte(@Result[1]));
      if not Ok then
        raise Exception.CreateFmt(
          'SecureRandomBytes: CryptGenRandom failed (err=%d)',
          [GetLastError]);
    finally
      CryptReleaseContext(HProv, 0);
    end;
  end;
  {$ENDIF}
  
  {$IFNDEF UNIX}
  {$IFNDEF WINDOWS}
  raise Exception.Create('SecureRandomBytes: unsupported platform');
  {$ENDIF}
  {$ENDIF}
end;

function BytesToHex(const Data: RawByteString): string;
const
  HexChars: array[0..15] of Char = '0123456789abcdef';
var
  i: Integer;
begin
  SetLength(Result, Length(Data) * 2);
  for i := 1 to Length(Data) do
  begin
    Result[(i-1)*2 + 1] := HexChars[Byte(Data[i]) shr 4];
    Result[(i-1)*2 + 2] := HexChars[Byte(Data[i]) and $0F];
  end;
end;

function HexToBytes(const Hex: string): RawByteString;
var
  i, Len: Integer;
  Hi, Lo: Byte;
  
  function HexNibble(C: Char): Byte;
  begin
    case C of
      '0'..'9': Result := Ord(C) - Ord('0');
      'a'..'f': Result := Ord(C) - Ord('a') + 10;
      'A'..'F': Result := Ord(C) - Ord('A') + 10;
    else
      Result := 0;
    end;
  end;
  
begin
  Len := Length(Hex) div 2;
  SetLength(Result, Len);
  for i := 0 to Len - 1 do
  begin
    Hi := HexNibble(Hex[i*2 + 1]);
    Lo := HexNibble(Hex[i*2 + 2]);
    Result[i + 1] := Char((Hi shl 4) or Lo);
  end;
end;

procedure SHA256_Init(var Ctx: TSHA256Ctx);
begin
  Ctx.State[0] := $6A09E667;
  Ctx.State[1] := $BB67AE85;
  Ctx.State[2] := $3C6EF372;
  Ctx.State[3] := $A54FF53A;
  Ctx.State[4] := $510E527F;
  Ctx.State[5] := $9B05688C;
  Ctx.State[6] := $1F83D9AB;
  Ctx.State[7] := $5BE0CD19;
  Ctx.BufLen := 0;
  Ctx.TotalLen := 0;
end;

function ROTR(X: Cardinal; N: Integer): Cardinal; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure SHA256_Transform(var Ctx: TSHA256Ctx);
var
  W: array[0..63] of Cardinal;
  A, B, C, D, E, F, G, H, T1, T2, S0, S1, Ch, Maj: Cardinal;
  i: Integer;
begin
  for i := 0 to 15 do
    W[i] := (Cardinal(Ctx.Buffer[i*4])     shl 24)
         or (Cardinal(Ctx.Buffer[i*4 + 1]) shl 16)
         or (Cardinal(Ctx.Buffer[i*4 + 2]) shl 8)
         or  Cardinal(Ctx.Buffer[i*4 + 3]);
  
  for i := 16 to 63 do
  begin
    S0 := ROTR(W[i-15], 7) xor ROTR(W[i-15], 18) xor (W[i-15] shr 3);
    S1 := ROTR(W[i-2], 17) xor ROTR(W[i-2], 19) xor (W[i-2] shr 10);
    W[i] := W[i-16] + S0 + W[i-7] + S1;
  end;
  
  A := Ctx.State[0]; B := Ctx.State[1]; C := Ctx.State[2]; D := Ctx.State[3];
  E := Ctx.State[4]; F := Ctx.State[5]; G := Ctx.State[6]; H := Ctx.State[7];
  
  for i := 0 to 63 do
  begin
    S1 := ROTR(E, 6) xor ROTR(E, 11) xor ROTR(E, 25);
    Ch := (E and F) xor ((not E) and G);
    T1 := H + S1 + Ch + K256[i] + W[i];
    S0 := ROTR(A, 2) xor ROTR(A, 13) xor ROTR(A, 22);
    Maj := (A and B) xor (A and C) xor (B and C);
    T2 := S0 + Maj;
    
    H := G; G := F; F := E; E := D + T1;
    D := C; C := B; B := A; A := T1 + T2;
  end;
  
  Ctx.State[0] := Ctx.State[0] + A;
  Ctx.State[1] := Ctx.State[1] + B;
  Ctx.State[2] := Ctx.State[2] + C;
  Ctx.State[3] := Ctx.State[3] + D;
  Ctx.State[4] := Ctx.State[4] + E;
  Ctx.State[5] := Ctx.State[5] + F;
  Ctx.State[6] := Ctx.State[6] + G;
  Ctx.State[7] := Ctx.State[7] + H;
end;

procedure SHA256_Update(var Ctx: TSHA256Ctx; Data: PByte; Len: Integer);
var
  i: Integer;
  Fill, Take: Integer;
begin
  Inc(Ctx.TotalLen, QWord(Len));
  
  i := 0;
  while i < Len do
  begin
    Fill := 64 - Ctx.BufLen;
    Take := Len - i;
    if Take > Fill then Take := Fill;
    
    Move(Data[i], Ctx.Buffer[Ctx.BufLen], Take);
    Inc(Ctx.BufLen, Take);
    Inc(i, Take);
    
    if Ctx.BufLen = 64 then
    begin
      SHA256_Transform(Ctx);
      Ctx.BufLen := 0;
    end;
  end;
end;

procedure SHA256_Final(var Ctx: TSHA256Ctx; out Digest: array of Byte);
var
  Pad: array[0..71] of Byte;
  PadLen, i: Integer;
  BitLen: QWord;
begin
  // Padding: 0x80, zeros, then 8-byte big-endian bit length
  FillChar(Pad, SizeOf(Pad), 0);
  Pad[0] := $80;
  
  PadLen := 56 - (Ctx.BufLen mod 64);
  if PadLen <= 0 then PadLen := PadLen + 64;
  
  BitLen := Ctx.TotalLen * 8;
  
  SHA256_Update(Ctx, @Pad[0], PadLen);
  
  // Encode BitLen as big-endian 8 bytes
  Pad[0] := Byte((BitLen shr 56) and $FF);
  Pad[1] := Byte((BitLen shr 48) and $FF);
  Pad[2] := Byte((BitLen shr 40) and $FF);
  Pad[3] := Byte((BitLen shr 32) and $FF);
  Pad[4] := Byte((BitLen shr 24) and $FF);
  Pad[5] := Byte((BitLen shr 16) and $FF);
  Pad[6] := Byte((BitLen shr  8) and $FF);
  Pad[7] := Byte((BitLen       ) and $FF);
  SHA256_Update(Ctx, @Pad[0], 8);
  
  // Output as big-endian
  for i := 0 to 7 do
  begin
    Digest[i*4]     := Byte((Ctx.State[i] shr 24) and $FF);
    Digest[i*4 + 1] := Byte((Ctx.State[i] shr 16) and $FF);
    Digest[i*4 + 2] := Byte((Ctx.State[i] shr  8) and $FF);
    Digest[i*4 + 3] := Byte((Ctx.State[i]      ) and $FF);
  end;
end;

function SHA256Bytes(const Data: RawByteString): RawByteString;
var
  Ctx: TSHA256Ctx;
  Digest: array[0..31] of Byte;
begin
  SHA256_Init(Ctx);
  if Length(Data) > 0 then
    SHA256_Update(Ctx, @Data[1], Length(Data));
  SHA256_Final(Ctx, Digest);
  SetLength(Result, 32);
  Move(Digest[0], Result[1], 32);
end;

// Helper: TValue string → RawByteString tanpa codepage conversion
function StrToRawBytes(const S: string): RawByteString; inline;
begin
  SetLength(Result, Length(S));
  if Length(S) > 0 then
    Move(S[1], Result[1], Length(S));
end;

// Helper: RawByteString → string tanpa codepage conversion
function RawBytesToStr(const B: RawByteString): string; inline;
begin
  SetLength(Result, Length(B));
  if Length(B) > 0 then
    Move(B[1], Result[1], Length(B));
end;

end.
