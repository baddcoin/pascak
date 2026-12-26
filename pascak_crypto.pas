unit pascak_crypto;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, contnrs
  {$IFDEF WINDOWS}, Windows{$ENDIF}
  {$IFDEF UNIX}, BaseUnix{$ENDIF},
  pascak_engine, 
  pascak_obfuscation,
  pascak_error_handler,        
  pascak_runtime_types,
  pascak_sandbox,
  pascak_vm_instruction_types;  
  
type
  ECryptoError = class(Exception);
  TAESMode = (amECB, amCBC);
  TGcmBlock = array[0..15] of Byte;
  TArgon2Block = array[0..127] of QWord;

  TPoly1305Ctx = record
    R: array[0..4] of Cardinal;    // clamped r in 5×26-bit limbs
    H: array[0..4] of Cardinal;    // accumulator
    Pad: array[0..15] of Byte;     // final pad (last 16 bytes of key)
    Buf: array[0..15] of Byte;     // pending partial block
    BufLen: Integer;
  end;
  
  TBLAKE2bState = record
    H: array[0..7] of QWord;
    T: array[0..1] of QWord;
    Buf: array[0..127] of Byte;
    BufLen: Integer;
    OutLen: Integer;
  end;
  
// ════════════════════════════════════════════════════════════════
//  SHA-256
// ════════════════════════════════════════════════════════════════

// Hash raw bytes → 32-byte digest (raw)
//function SHA256Bytes(const Data: RawByteString): RawByteString;

// Hash string → hex digest (64 lowercase hex chars)
function SHA256Hex(const Data: RawByteString): string;

// ════════════════════════════════════════════════════════════════
//  HMAC-SHA256
// ════════════════════════════════════════════════════════════════

function HMACSHA256Bytes(const Key, Msg: RawByteString): RawByteString;
function HMACSHA256Hex(const Key, Msg: RawByteString): string;

// ════════════════════════════════════════════════════════════════
//  Secure Random
// ════════════════════════════════════════════════════════════════

// Cryptographically secure random bytes (dari /dev/urandom atau OS RNG)
//function SecureRandomBytes(Count: Integer): RawByteString;

// Secure random hex string (Count bytes → 2*Count hex chars)
//function SecureRandomHex(Count: Integer): string;

// ════════════════════════════════════════════════════════════════
//  Utility
// ════════════════════════════════════════════════════════════════

// Constant-time byte comparison (mitigasi timing attack).
// Return True jika semua byte sama.
function ConstantTimeEqual(const A, B: RawByteString): Boolean;

// Hex encode/decode helpers
//function BytesToHex(const Data: RawByteString): string;
//function HexToBytes(const Hex: string): RawByteString;
function AESEncrypt(const Plaintext, Key: RawByteString;
  const IV: RawByteString = '';
  Mode: TAESMode = amCBC): RawByteString;
function AESDecrypt(const Ciphertext, Key: RawByteString;
  const IV: RawByteString = '';
  Mode: TAESMode = amCBC): RawByteString;

{ ════════════════════════════════════════════════════════════════
  v1.16 — AES-GCM (NIST SP 800-38D) — AEAD mode
  ════════════════════════════════════════════════════════════════
  Return: ciphertext || tag (16-byte tag appended at end).
  Key: 16/24/32 bytes (AES-128/192/256).
  Nonce: 12 bytes (96-bit, NIST recommended).
  AAD: optional associated data (authenticated but not encrypted). }
function AESGCMEncrypt(const Plaintext, Key, Nonce, AAD: RawByteString): RawByteString;
function AESGCMDecrypt(const CiphertextWithTag, Key, Nonce, AAD: RawByteString): RawByteString;

{ ════════════════════════════════════════════════════════════════
  v1.17 — ChaCha20-Poly1305 AEAD (RFC 8439)
  ════════════════════════════════════════════════════════════════
  Key: 32 bytes. Nonce: 12 bytes. Tag: 16 bytes appended to CT. }
function ChaCha20Poly1305Encrypt(const Plaintext, Key, Nonce, AAD: RawByteString): RawByteString;
function ChaCha20Poly1305Decrypt(const CiphertextWithTag, Key, Nonce, AAD: RawByteString): RawByteString;

{ Direct primitives untuk testing / interop }
function Poly1305Mac(const Key, Msg: RawByteString): RawByteString;
function ChaCha20Block(const Key, Nonce: RawByteString; Counter: Cardinal): RawByteString;

// ════════════════════════════════════════════════════════════════
//  PBKDF2-HMAC-SHA256 (RFC 2898)
// ════════════════════════════════════════════════════════════════
//  Iterations minimum 1000 untuk production (10.000+ recommended)
function PBKDF2_SHA256(const Password, Salt: RawByteString;
    Iterations, KeyLen: Integer): RawByteString;

//  SHA-1 (RFC 3174) — legacy, pakai SHA-256 untuk new code
function SHA1Bytes(const Data: RawByteString): RawByteString;
function SHA1Hex(const Data: RawByteString): string;
{ ════════════════════════════════════════════════════════════════
  v1.15 — SHA-512 (FIPS 180-4)
  ════════════════════════════════════════════════════════════════ }
// Hash raw bytes → 64-byte digest (raw)
function SHA512Bytes(const Data: RawByteString): RawByteString;
// Hash string → hex digest (128 lowercase hex chars)
function SHA512Hex(const Data: RawByteString): string;

{ ════════════════════════════════════════════════════════════════
  v1.15 — SHA3-512 (FIPS 202, Keccak)
  ════════════════════════════════════════════════════════════════ }
// Hash raw bytes → 64-byte digest (raw)
function SHA3_512Bytes(const Data: RawByteString): RawByteString;
// Hash string → hex digest (128 lowercase hex chars)
function SHA3_512Hex(const Data: RawByteString): string;

{ ════════════════════════════════════════════════════════════════
  v1.18 — BLAKE2b (RFC 7693)
  ════════════════════════════════════════════════════════════════ }
function BLAKE2bBytes(const Data: RawByteString; OutLen: Integer = 64): RawByteString;
function BLAKE2bHex(const Data: RawByteString; OutLen: Integer = 64): string;

{ ════════════════════════════════════════════════════════════════
  v1.18 — Argon2id (RFC 9106) — memory-hard KDF
  ════════════════════════════════════════════════════════════════
  Password: any length. Salt: >= 8 bytes.
  TimeCost: >= 1. MemoryCostKB: >= 8*Parallelism. Parallelism: >= 1. }
function Argon2id(const Password, Salt: RawByteString;
                  TimeCost, MemoryCostKB, Parallelism, KeyLen: Integer): RawByteString;

procedure InitCryptoNatives(Env: TSymbolTable);

implementation
// ════════════════════════════════════════════════════════════════
//  SHA-256 Core Implementation
// ════════════════════════════════════════════════════════════════

const
  AES_SBox: array[0..255] of Byte = (
    $63,$7C,$77,$7B,$F2,$6B,$6F,$C5,$30,$01,$67,$2B,$FE,$D7,$AB,$76,
    $CA,$82,$C9,$7D,$FA,$59,$47,$F0,$AD,$D4,$A2,$AF,$9C,$A4,$72,$C0,
    $B7,$FD,$93,$26,$36,$3F,$F7,$CC,$34,$A5,$E5,$F1,$71,$D8,$31,$15,
    $04,$C7,$23,$C3,$18,$96,$05,$9A,$07,$12,$80,$E2,$EB,$27,$B2,$75,
    $09,$83,$2C,$1A,$1B,$6E,$5A,$A0,$52,$3B,$D6,$B3,$29,$E3,$2F,$84,
    $53,$D1,$00,$ED,$20,$FC,$B1,$5B,$6A,$CB,$BE,$39,$4A,$4C,$58,$CF,
    $D0,$EF,$AA,$FB,$43,$4D,$33,$85,$45,$F9,$02,$7F,$50,$3C,$9F,$A8,
    $51,$A3,$40,$8F,$92,$9D,$38,$F5,$BC,$B6,$DA,$21,$10,$FF,$F3,$D2,
    $CD,$0C,$13,$EC,$5F,$97,$44,$17,$C4,$A7,$7E,$3D,$64,$5D,$19,$73,
    $60,$81,$4F,$DC,$22,$2A,$90,$88,$46,$EE,$B8,$14,$DE,$5E,$0B,$DB,
    $E0,$32,$3A,$0A,$49,$06,$24,$5C,$C2,$D3,$AC,$62,$91,$95,$E4,$79,
    $E7,$C8,$37,$6D,$8D,$D5,$4E,$A9,$6C,$56,$F4,$EA,$65,$7A,$AE,$08,
    $BA,$78,$25,$2E,$1C,$A6,$B4,$C6,$E8,$DD,$74,$1F,$4B,$BD,$8B,$8A,
    $70,$3E,$B5,$66,$48,$03,$F6,$0E,$61,$35,$57,$B9,$86,$C1,$1D,$9E,
    $E1,$F8,$98,$11,$69,$D9,$8E,$94,$9B,$1E,$87,$E9,$CE,$55,$28,$DF,
    $8C,$A1,$89,$0D,$BF,$E6,$42,$68,$41,$99,$2D,$0F,$B0,$54,$BB,$16
  );

  AES_InvSBox: array[0..255] of Byte = (
    $52,$09,$6A,$D5,$30,$36,$A5,$38,$BF,$40,$A3,$9E,$81,$F3,$D7,$FB,
    $7C,$E3,$39,$82,$9B,$2F,$FF,$87,$34,$8E,$43,$44,$C4,$DE,$E9,$CB,
    $54,$7B,$94,$32,$A6,$C2,$23,$3D,$EE,$4C,$95,$0B,$42,$FA,$C3,$4E,
    $08,$2E,$A1,$66,$28,$D9,$24,$B2,$76,$5B,$A2,$49,$6D,$8B,$D1,$25,
    $72,$F8,$F6,$64,$86,$68,$98,$16,$D4,$A4,$5C,$CC,$5D,$65,$B6,$92,
    $6C,$70,$48,$50,$FD,$ED,$B9,$DA,$5E,$15,$46,$57,$A7,$8D,$9D,$84,
    $90,$D8,$AB,$00,$8C,$BC,$D3,$0A,$F7,$E4,$58,$05,$B8,$B3,$45,$06,
    $D0,$2C,$1E,$8F,$CA,$3F,$0F,$02,$C1,$AF,$BD,$03,$01,$13,$8A,$6B,
    $3A,$91,$11,$41,$4F,$67,$DC,$EA,$97,$F2,$CF,$CE,$F0,$B4,$E6,$73,
    $96,$AC,$74,$22,$E7,$AD,$35,$85,$E2,$F9,$37,$E8,$1C,$75,$DF,$6E,
    $47,$F1,$1A,$71,$1D,$29,$C5,$89,$6F,$B7,$62,$0E,$AA,$18,$BE,$1B,
    $FC,$56,$3E,$4B,$C6,$D2,$79,$20,$9A,$DB,$C0,$FE,$78,$CD,$5A,$F4,
    $1F,$DD,$A8,$33,$88,$07,$C7,$31,$B1,$12,$10,$59,$27,$80,$EC,$5F,
    $60,$51,$7F,$A9,$19,$B5,$4A,$0D,$2D,$E5,$7A,$9F,$93,$C9,$9C,$EF,
    $A0,$E0,$3B,$4D,$AE,$2A,$F5,$B0,$C8,$EB,$BB,$3C,$83,$53,$99,$61,
    $17,$2B,$04,$7E,$BA,$77,$D6,$26,$E1,$69,$14,$63,$55,$21,$0C,$7D
  );

  AES_Rcon: array[0..14] of Byte = (
    $01,$02,$04,$08,$10,$20,$40,$80,$1B,$36,$6C,$D8,$AB,$4D,$9A
  );
  
  KeccakRndc: array[0..23] of QWord = (
    QWord($0000000000000001), QWord($0000000000008082),
    QWord($800000000000808A), QWord($8000000080008000),
    QWord($000000000000808B), QWord($0000000080000001),
    QWord($8000000080008081), QWord($8000000000008009),
    QWord($000000000000008A), QWord($0000000000000088),
    QWord($0000000080008009), QWord($000000008000000A),
    QWord($000000008000808B), QWord($800000000000008B),
    QWord($8000000000008089), QWord($8000000000008003),
    QWord($8000000000008002), QWord($8000000000000080),
    QWord($000000000000800A), QWord($800000008000000A),
    QWord($8000000080008081), QWord($8000000000008080),
    QWord($0000000080000001), QWord($8000000080008008)
  );

  // Compact "flat" rho+pi permutation from Keccak reference
  KeccakRotc: array[0..23] of Integer = (
    1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14,
    27, 41, 56, 8, 25, 43, 62, 18, 39, 61, 20, 44
  );
  KeccakPiln: array[0..23] of Integer = (
    10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4,
    15, 23, 19, 13, 12, 2, 20, 14, 22, 9, 6, 1
  );
  
  BLAKE2bIV: array[0..7] of QWord = (
    QWord($6A09E667F3BCC908), QWord($BB67AE8584CAA73B),
    QWord($3C6EF372FE94F82B), QWord($A54FF53A5F1D36F1),
    QWord($510E527FADE682D1), QWord($9B05688C2B3E6C1F),
    QWord($1F83D9ABFB41BD6B), QWord($5BE0CD19137E2179)
  );

  BLAKE2bSigma: array[0..9, 0..15] of Integer = (
    ( 0,  1,  2,  3,  4,  5,  6,  7,  8,  9, 10, 11, 12, 13, 14, 15),
    (14, 10,  4,  8,  9, 15, 13,  6,  1, 12,  0,  2, 11,  7,  5,  3),
    (11,  8, 12,  0,  5,  2, 15, 13, 10, 14,  3,  6,  7,  1,  9,  4),
    ( 7,  9,  3,  1, 13, 12, 11, 14,  2,  6,  5, 10,  4,  0, 15,  8),
    ( 9,  0,  5,  7,  2,  4, 10, 15, 14,  1, 11, 12,  6,  8,  3, 13),
    ( 2, 12,  6, 10,  0, 11,  8,  3,  4, 13,  7,  5, 15, 14,  1,  9),
    (12,  5,  1, 15, 14, 13,  4, 10,  0,  7,  6,  3,  9,  2,  8, 11),
    (13, 11,  7, 14, 12,  1,  3,  9,  5,  0, 15,  4,  8,  6,  2, 10),
    ( 6, 15, 14,  9, 11,  3,  0,  8, 12,  2, 13,  7,  1,  4, 10,  5),
    (10,  2,  8,  4,  7,  6,  1,  5, 15, 11,  9, 14,  3, 12, 13,  0)
  );
  
  Arg2Version     = $13;    // v1.3
  Arg2TypeID      = 2;      // Argon2id
  Arg2SyncPoints  = 4;
  Arg2BlockSize   = 1024;
  Arg2BlockQWords = 128;
  
// ════════════════════════════════════════════════════════════════
//  SHA-256 Public API
// ════════════════════════════════════════════════════════════════

function SHA256Hex(const Data: RawByteString): string;
var
  Raw: RawByteString;
begin
  Raw := SHA256Bytes(Data);
  Result := BytesToHex(Raw);
end;

// ════════════════════════════════════════════════════════════════
//  HMAC-SHA256
// ════════════════════════════════════════════════════════════════

function HMACSHA256Bytes(const Key, Msg: RawByteString): RawByteString;
const
  BLOCK_SIZE = 64;
var
  K: RawByteString;
  IPad, OPad: RawByteString;
  InnerHash, OuterHash: RawByteString;
  i, KeyLen, PadFrom: Integer;
begin
  KeyLen := Length(Key);
  
  // If key > block size, hash it to 32 bytes
  if KeyLen > BLOCK_SIZE then
  begin
    K := SHA256Bytes(Key);
    PadFrom := Length(K);   // 32
  end
  else
  begin
    K := Key;
    PadFrom := KeyLen;
  end;
  
  // ✅ FIX: ALWAYS pad K to exactly BLOCK_SIZE
  // Pakai SetLength + explicit FillChar untuk menghilangkan ambiguitas
  // zero-init RTL (terutama pada kondisi realloc in-place).
  SetLength(K, BLOCK_SIZE);
  if PadFrom < BLOCK_SIZE then
    FillChar(K[PadFrom + 1], BLOCK_SIZE - PadFrom, 0);
  
  // Build ipad and opad
  SetLength(IPad, BLOCK_SIZE);
  SetLength(OPad, BLOCK_SIZE);
  for i := 1 to BLOCK_SIZE do
  begin
    IPad[i] := Char(Byte(K[i]) xor $36);
    OPad[i] := Char(Byte(K[i]) xor $5C);
  end;
  
  InnerHash := SHA256Bytes(IPad + Msg);
  OuterHash := SHA256Bytes(OPad + InnerHash);
  
  Result := OuterHash;
end;

function HMACSHA256Hex(const Key, Msg: RawByteString): string;
begin
  Result := BytesToHex(HMACSHA256Bytes(Key, Msg));
end;

// ════════════════════════════════════════════════════════════════
//  Secure Random
// ════════════════════════════════════════════════════════════════



// ════════════════════════════════════════════════════════════════
//  Utility
// ════════════════════════════════════════════════════════════════

function ConstantTimeEqual(const A, B: RawByteString): Boolean;
var
  i: Integer;
  Diff: Byte;
begin
  if Length(A) <> Length(B) then
  begin
    // Tetap loop untuk constant-time (walaupun bisa langsung return False)
    Diff := 1;
    for i := 1 to Length(B) do
      Diff := Diff or Byte(A[1]) xor Byte(B[i]);   // dummy work
    Exit(False);
  end;
  
  Diff := 0;
  for i := 1 to Length(A) do
    Diff := Diff or (Byte(A[i]) xor Byte(B[i]));
  
  Result := (Diff = 0);
end;

// Byte access helpers
function AES_SubWord(W: Cardinal): Cardinal; inline;
var
  B0, B1, B2, B3: Byte;
begin
  B0 := AES_SBox[ W         and $FF];
  B1 := AES_SBox[(W shr  8) and $FF];
  B2 := AES_SBox[(W shr 16) and $FF];
  B3 := AES_SBox[(W shr 24) and $FF];
  Result := Cardinal(B0) or (Cardinal(B1) shl 8)
         or (Cardinal(B2) shl 16) or (Cardinal(B3) shl 24);
end;

function AES_RotWord(W: Cardinal): Cardinal; inline;
begin
  Result := (W shr 8) or (W shl 24);
end;

procedure AES_KeyExpansion(var Ctx: TAESContext;
                           Key: PByte; KeyLen: Integer);
var
  Nk, i: Integer;
  Temp: Cardinal;
  W: array[0..59] of Cardinal;
begin
  Nk := KeyLen div 4;   // 4, 6, 8
  Ctx.Nr := Nk + 6;     // 10, 12, 14

  // Copy key (little-endian words)
  for i := 0 to Nk - 1 do
    W[i] := Cardinal(Key[i*4])
         or (Cardinal(Key[i*4 + 1]) shl 8)
         or (Cardinal(Key[i*4 + 2]) shl 16)
         or (Cardinal(Key[i*4 + 3]) shl 24);

  for i := Nk to 4 * (Ctx.Nr + 1) - 1 do
  begin
    Temp := W[i - 1];
    if (i mod Nk) = 0 then
    begin
      Temp := AES_SubWord(AES_RotWord(Temp)) xor Cardinal(AES_Rcon[i div Nk - 1]);
    end
    else if (Nk > 6) and ((i mod Nk) = 4) then
      Temp := AES_SubWord(Temp);
    W[i] := W[i - Nk] xor Temp;
  end;

  for i := 0 to 4 * (Ctx.Nr + 1) - 1 do
    Ctx.RoundKey[i] := W[i];
end;

procedure AES_AddRoundKey(var State: array of Byte;
                          var Ctx: TAESContext; Round: Integer); inline;
var
  i, j: Integer;
  W: Cardinal;
begin
  for i := 0 to 3 do
  begin
    W := Ctx.RoundKey[Round * 4 + i];
    for j := 0 to 3 do
      State[i * 4 + j] := State[i * 4 + j] xor Byte((W shr (j * 8)) and $FF);
  end;
end;

procedure AES_SubBytes(var State: array of Byte); inline;
var i: Integer;
begin
  for i := 0 to 15 do
    State[i] := AES_SBox[State[i]];
end;

procedure AES_InvSubBytes(var State: array of Byte); inline;
var i: Integer;
begin
  for i := 0 to 15 do
    State[i] := AES_InvSBox[State[i]];
end;

procedure AES_ShiftRows(var State: array of Byte); inline;
var T: Byte;
begin
  // Row 1: shift left 1
  T := State[1]; State[1] := State[5]; State[5] := State[9]; State[9] := State[13]; State[13] := T;
  // Row 2: shift left 2
  T := State[2]; State[2] := State[10]; State[10] := T;
  T := State[6]; State[6] := State[14]; State[14] := T;
  // Row 3: shift left 3 (= right 1)
  T := State[15]; State[15] := State[11]; State[11] := State[7]; State[7] := State[3]; State[3] := T;
end;

procedure AES_InvShiftRows(var State: array of Byte); inline;
var T: Byte;
begin
  T := State[13]; State[13] := State[9]; State[9] := State[5]; State[5] := State[1]; State[1] := T;
  T := State[2]; State[2] := State[10]; State[10] := T;
  T := State[6]; State[6] := State[14]; State[14] := T;
  T := State[3]; State[3] := State[7]; State[7] := State[11]; State[11] := State[15]; State[15] := T;
end;

function AES_GMul(A, B: Byte): Byte; inline;
var
  P: Byte;
  i: Integer;
begin
  P := 0;
  for i := 0 to 7 do
  begin
    if (B and 1) <> 0 then P := P xor A;
    if (A and $80) <> 0 then A := (A shl 1) xor $1B
    else A := A shl 1;
    B := B shr 1;
  end;
  Result := P;
end;

procedure AES_MixColumns(var State: array of Byte); inline;
var i: Integer;
    a0, a1, a2, a3: Byte;
begin
  for i := 0 to 3 do
  begin
    a0 := State[i * 4];
    a1 := State[i * 4 + 1];
    a2 := State[i * 4 + 2];
    a3 := State[i * 4 + 3];
    State[i * 4]     := AES_GMul(a0, 2) xor AES_GMul(a1, 3) xor a2 xor a3;
    State[i * 4 + 1] := a0 xor AES_GMul(a1, 2) xor AES_GMul(a2, 3) xor a3;
    State[i * 4 + 2] := a0 xor a1 xor AES_GMul(a2, 2) xor AES_GMul(a3, 3);
    State[i * 4 + 3] := AES_GMul(a0, 3) xor a1 xor a2 xor AES_GMul(a3, 2);
  end;
end;

procedure AES_InvMixColumns(var State: array of Byte); inline;
var i: Integer;
    a0, a1, a2, a3: Byte;
begin
  for i := 0 to 3 do
  begin
    a0 := State[i * 4];
    a1 := State[i * 4 + 1];
    a2 := State[i * 4 + 2];
    a3 := State[i * 4 + 3];
    State[i * 4]     := AES_GMul(a0, 14) xor AES_GMul(a1, 11) xor AES_GMul(a2, 13) xor AES_GMul(a3, 9);
    State[i * 4 + 1] := AES_GMul(a0, 9)  xor AES_GMul(a1, 14) xor AES_GMul(a2, 11) xor AES_GMul(a3, 13);
    State[i * 4 + 2] := AES_GMul(a0, 13) xor AES_GMul(a1, 9)  xor AES_GMul(a2, 14) xor AES_GMul(a3, 11);
    State[i * 4 + 3] := AES_GMul(a0, 11) xor AES_GMul(a1, 13) xor AES_GMul(a2, 9)  xor AES_GMul(a3, 14);
  end;
end;

procedure AES_EncryptBlock(var Ctx: TAESContext;
                            InBlock: PByte; OutBlock: PByte);
var
  State: array[0..15] of Byte;
  Round: Integer;
begin
  Move(InBlock^, State[0], 16);
  AES_AddRoundKey(State, Ctx, 0);
  for Round := 1 to Ctx.Nr - 1 do
  begin
    AES_SubBytes(State);
    AES_ShiftRows(State);
    AES_MixColumns(State);
    AES_AddRoundKey(State, Ctx, Round);
  end;
  AES_SubBytes(State);
  AES_ShiftRows(State);
  AES_AddRoundKey(State, Ctx, Ctx.Nr);
  Move(State[0], OutBlock^, 16);
end;

procedure AES_DecryptBlock(var Ctx: TAESContext;
                            InBlock: PByte; OutBlock: PByte);
var
  State: array[0..15] of Byte;
  Round: Integer;
begin
  Move(InBlock^, State[0], 16);
  AES_AddRoundKey(State, Ctx, Ctx.Nr);
  for Round := Ctx.Nr - 1 downto 1 do
  begin
    AES_InvShiftRows(State);
    AES_InvSubBytes(State);
    AES_AddRoundKey(State, Ctx, Round);
    AES_InvMixColumns(State);
  end;
  AES_InvShiftRows(State);
  AES_InvSubBytes(State);
  AES_AddRoundKey(State, Ctx, 0);
  Move(State[0], OutBlock^, 16);
end;

function AESEncrypt(const Plaintext, Key: RawByteString;
                    const IV: RawByteString;
                    Mode: TAESMode): RawByteString;
var
  Ctx: TAESContext;
  KeyLen, PadLen, Blocks, i, j: Integer;
  Padded: RawByteString;
  Prev, Tmp: array[0..15] of Byte;
begin
  KeyLen := Length(Key);
  if (KeyLen <> 16) and (KeyLen <> 24) and (KeyLen <> 32) then
    raise ECryptoError.Create('AESEncrypt: key harus 16/24/32 byte');
  if (Mode = amCBC) and (Length(IV) <> 16) then
    raise ECryptoError.Create('AESEncrypt: IV harus 16 byte untuk CBC');

  AES_KeyExpansion(Ctx, @Key[1], KeyLen);

  // PKCS#7 pad
  PadLen := 16 - (Length(Plaintext) mod 16);
  SetLength(Padded, Length(Plaintext) + PadLen);
  if Length(Plaintext) > 0 then
    Move(Plaintext[1], Padded[1], Length(Plaintext));
  for i := Length(Plaintext) + 1 to Length(Padded) do
    Padded[i] := Char(PadLen);

  Blocks := Length(Padded) div 16;
  SetLength(Result, Length(Padded));

  // Init IV
  if Mode = amCBC then
    Move(IV[1], Prev[0], 16)
  else
    FillChar(Prev, 16, 0);

  for i := 0 to Blocks - 1 do
  begin
    if Mode = amCBC then
      for j := 0 to 15 do
        Tmp[j] := Byte(Padded[i * 16 + j + 1]) xor Prev[j]
    else
      for j := 0 to 15 do
        Tmp[j] := Byte(Padded[i * 16 + j + 1]);

    AES_EncryptBlock(Ctx, @Tmp[0], @Prev[0]);

    for j := 0 to 15 do
      Result[i * 16 + j + 1] := Char(Prev[j]);
  end;
end;

function AESDecrypt(const Ciphertext, Key: RawByteString;
                    const IV: RawByteString;
                    Mode: TAESMode): RawByteString;
var
  Ctx: TAESContext;
  KeyLen, Blocks, i, j, PadLen: Integer;
  Prev, Tmp, Dec: array[0..15] of Byte;
  CipherBlock: array[0..15] of Byte;
begin
  KeyLen := Length(Key);
  if (KeyLen <> 16) and (KeyLen <> 24) and (KeyLen <> 32) then
    raise ECryptoError.Create('AESDecrypt: key harus 16/24/32 byte');
  if (Length(Ciphertext) mod 16) <> 0 then
    raise ECryptoError.Create('AESDecrypt: ciphertext bukan kelipatan 16 byte');
  if Length(Ciphertext) = 0 then
    raise ECryptoError.Create('AESDecrypt: ciphertext kosong');
  if (Mode = amCBC) and (Length(IV) <> 16) then
    raise ECryptoError.Create('AESDecrypt: IV harus 16 byte untuk CBC');

  AES_KeyExpansion(Ctx, @Key[1], KeyLen);
  Blocks := Length(Ciphertext) div 16;
  SetLength(Result, Length(Ciphertext));

  if Mode = amCBC then
    Move(IV[1], Prev[0], 16)
  else
    FillChar(Prev, 16, 0);

  for i := 0 to Blocks - 1 do
  begin
    Move(Ciphertext[i * 16 + 1], CipherBlock[0], 16);

    AES_DecryptBlock(Ctx, @CipherBlock[0], @Tmp[0]);

    if Mode = amCBC then
      for j := 0 to 15 do
        Dec[j] := Tmp[j] xor Prev[j]
    else
      for j := 0 to 15 do
        Dec[j] := Tmp[j];

    for j := 0 to 15 do
      Result[i * 16 + j + 1] := Char(Dec[j]);

    Move(CipherBlock[0], Prev[0], 16);
  end;

  // Unpad PKCS#7
  PadLen := Byte(Result[Length(Result)]);
  if (PadLen < 1) or (PadLen > 16) or (PadLen > Length(Result)) then
    raise ECryptoError.Create('AESDecrypt: padding invalid');
  for i := Length(Result) - PadLen + 1 to Length(Result) do
    if Byte(Result[i]) <> PadLen then
      raise ECryptoError.Create('AESDecrypt: padding byte mismatch');
  SetLength(Result, Length(Result) - PadLen);
end;

// ════════════════════════════════════════════════════════════════
//  PBKDF2-HMAC-SHA256 (RFC 2898)
// ════════════════════════════════════════════════════════════════

function PBKDF2_SHA256(const Password, Salt: RawByteString;
                       Iterations, KeyLen: Integer): RawByteString;
var
  BlockIndex, I, J, Offset, ToCopy: Integer;
  U, T, PrevU: RawByteString;
  SaltWithIdx: RawByteString;
begin
  if Iterations < 1 then
    raise ECryptoError.Create('PBKDF2: iterations minimal 1');
  if KeyLen < 1 then
    raise ECryptoError.Create('PBKDF2: keyLen minimal 1');

  SetLength(Result, KeyLen);
  Offset := 0;
  BlockIndex := 1;

  while Offset < KeyLen do
  begin
    // Salt || INT32_BE(BlockIndex)
    SaltWithIdx := Salt + Char((BlockIndex shr 24) and $FF)
                        + Char((BlockIndex shr 16) and $FF)
                        + Char((BlockIndex shr 8) and $FF)
                        + Char(BlockIndex and $FF);

    U := HMACSHA256Bytes(Password, SaltWithIdx);
    T := U;
    PrevU := U;

    for I := 2 to Iterations do
    begin
      U := HMACSHA256Bytes(Password, PrevU);
      PrevU := U;
      for J := 1 to Length(T) do
        T[J] := Char(Byte(T[J]) xor Byte(U[J]));
    end;

    ToCopy := KeyLen - Offset;
    if ToCopy > Length(T) then ToCopy := Length(T);
    Move(T[1], Result[Offset + 1], ToCopy);
    Inc(Offset, ToCopy);
    Inc(BlockIndex);
  end;
end;

// ════════════════════════════════════════════════════════════════
//  SHA-1 (RFC 3174)
// ════════════════════════════════════════════════════════════════

type
  TSHA1Ctx = record
    State: array[0..4] of Cardinal;
    Buffer: array[0..63] of Byte;
    BufLen: Integer;
    TotalLen: QWord;
  end;

procedure SHA1_Transform(var Ctx: TSHA1Ctx);
var
  W: array[0..79] of Cardinal;
  A, B, C, D, E, F, K, T: Cardinal;
  i: Integer;
begin
  for i := 0 to 15 do
    W[i] := (Cardinal(Ctx.Buffer[i*4])     shl 24)
         or (Cardinal(Ctx.Buffer[i*4 + 1]) shl 16)
         or (Cardinal(Ctx.Buffer[i*4 + 2]) shl 8)
         or  Cardinal(Ctx.Buffer[i*4 + 3]);
  for i := 16 to 79 do
  begin
    T := W[i-3] xor W[i-8] xor W[i-14] xor W[i-16];
    W[i] := (T shl 1) or (T shr 31);
  end;

  A := Ctx.State[0]; B := Ctx.State[1]; C := Ctx.State[2];
  D := Ctx.State[3]; E := Ctx.State[4];

  for i := 0 to 79 do
  begin
    if i < 20 then
    begin
      F := (B and C) or ((not B) and D); K := $5A827999;
    end else if i < 40 then
    begin
      F := B xor C xor D; K := $6ED9EBA1;
    end else if i < 60 then
    begin
      F := (B and C) or (B and D) or (C and D); K := $8F1BBCDC;
    end else
    begin
      F := B xor C xor D; K := $CA62C1D6;
    end;

    T := ((A shl 5) or (A shr 27)) + F + E + K + W[i];
    E := D; D := C; C := (B shl 30) or (B shr 2); B := A; A := T;
  end;

  Inc(Ctx.State[0], A); Inc(Ctx.State[1], B); Inc(Ctx.State[2], C);
  Inc(Ctx.State[3], D); Inc(Ctx.State[4], E);
end;

procedure SHA1_Update(var Ctx: TSHA1Ctx; Data: PByte; Len: Integer);
var i, Fill, Take: Integer;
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
      SHA1_Transform(Ctx);
      Ctx.BufLen := 0;
    end;
  end;
end;

function SHA1Bytes(const Data: RawByteString): RawByteString;
var
  Ctx: TSHA1Ctx;
  Pad: array[0..71] of Byte;
  PadLen, i: Integer;
  BitLen: QWord;
begin
  Ctx.State[0] := $67452301;
  Ctx.State[1] := $EFCDAB89;
  Ctx.State[2] := $98BADCFE;
  Ctx.State[3] := $10325476;
  Ctx.State[4] := $C3D2E1F0;
  Ctx.BufLen := 0;
  Ctx.TotalLen := 0;

  if Length(Data) > 0 then
    SHA1_Update(Ctx, @Data[1], Length(Data));
  
  // ⚠️ FIX: capture BitLen SEBELUM padding di-update.
  // TotalLen harus merefleksikan panjang data original saja.
  BitLen := Ctx.TotalLen * 8;
  
  FillChar(Pad, SizeOf(Pad), 0);
  Pad[0] := $80;
  PadLen := 56 - (Ctx.BufLen mod 64);
  if PadLen <= 0 then PadLen := PadLen + 64;
  SHA1_Update(Ctx, @Pad[0], PadLen);
  
  Pad[0] := Byte((BitLen shr 56) and $FF);  
  Pad[1] := Byte((BitLen shr 48) and $FF);
  Pad[2] := Byte((BitLen shr 40) and $FF);
  Pad[3] := Byte((BitLen shr 32) and $FF);
  Pad[4] := Byte((BitLen shr 24) and $FF);
  Pad[5] := Byte((BitLen shr 16) and $FF);
  Pad[6] := Byte((BitLen shr  8) and $FF);
  Pad[7] := Byte((BitLen       ) and $FF);
  SHA1_Update(Ctx, @Pad[0], 8);

  SetLength(Result, 20);
  for i := 0 to 4 do
  begin
    Result[i*4 + 1] := Char((Ctx.State[i] shr 24) and $FF);
    Result[i*4 + 2] := Char((Ctx.State[i] shr 16) and $FF);
    Result[i*4 + 3] := Char((Ctx.State[i] shr  8) and $FF);
    Result[i*4 + 4] := Char((Ctx.State[i]      ) and $FF);
  end;
end;

function SHA1Hex(const Data: RawByteString): string;
begin
  Result := BytesToHex(SHA1Bytes(Data));
end;

function SecureRandomHex(Count: Integer): string;
begin
  Result := BytesToHex(SecureRandomBytes(Count));
end;

// ════════════════════════════════════════════════════════════════
//  Base64 (RFC 4648)
// ════════════════════════════════════════════════════════════════

function Native_CryptoHexToBytes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Hex: string;
  Bytes: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.hexToBytes(hex) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  Hex := TValue(Args[0]).StrVal;
  Bytes := HexToBytes(Hex);
  Result := TValue.CreateStr(RawBytesToStr(Bytes));
end;

function Native_CryptoAESEncrypt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Plaintext, Key, IV, ModeStr: string;
  CipherRaw: RawByteString;
  Mode: TAESMode;
begin
  if (Args.Count < 2) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'crypto.aesEncrypt(data, key, [iv], [mode]) butuh 2-4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'crypto.aesEncrypt: data dan key harus string');

  Plaintext := TValue(Args[0]).StrVal;
  Key := TValue(Args[1]).StrVal;
  IV := '';
  Mode := amCBC;

  if Args.Count >= 3 then
  begin
    if TValue(Args[2]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.aesEncrypt: iv harus string');
    IV := TValue(Args[2]).StrVal;
  end;

  if Args.Count >= 4 then
  begin
    if TValue(Args[3]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.aesEncrypt: mode harus string');
    ModeStr := LowerCase(TValue(Args[3]).StrVal);
    if ModeStr = 'ecb' then Mode := amECB
    else if ModeStr = 'cbc' then Mode := amCBC
    else raise EScriptRuntimeError.Create('crypto.aesEncrypt: mode harus "cbc" atau "ecb"');
  end;

  try
    CipherRaw := AESEncrypt(RawByteString(Plaintext), RawByteString(Key),
                            RawByteString(IV), Mode);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.aesEncrypt: ' + E.Message);
  end;
  Result := TValue.CreateStr(string(CipherRaw));
end;

function Native_CryptoAESDecrypt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ciphertext, Key, IV, ModeStr: string;
  PlainRaw: RawByteString;
  Mode: TAESMode;
begin
  if (Args.Count < 2) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'crypto.aesDecrypt(data, key, [iv], [mode]) butuh 2-4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'crypto.aesDecrypt: data dan key harus string');

  Ciphertext := TValue(Args[0]).StrVal;
  Key := TValue(Args[1]).StrVal;
  IV := '';
  Mode := amCBC;

  if Args.Count >= 3 then
  begin
    if TValue(Args[2]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.aesDecrypt: iv harus string');
    IV := TValue(Args[2]).StrVal;
  end;

  if Args.Count >= 4 then
  begin
    if TValue(Args[3]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.aesDecrypt: mode harus string');
    ModeStr := LowerCase(TValue(Args[3]).StrVal);
    if ModeStr = 'ecb' then Mode := amECB
    else if ModeStr = 'cbc' then Mode := amCBC
    else raise EScriptRuntimeError.Create('crypto.aesDecrypt: mode harus "cbc" atau "ecb"');
  end;

  try
    PlainRaw := AESDecrypt(RawByteString(Ciphertext), RawByteString(Key),
                            RawByteString(IV), Mode);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.aesDecrypt: ' + E.Message);
  end;
  Result := TValue.CreateStr(string(PlainRaw));
end;

function Native_CryptoAESGCMEncrypt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  AAD: RawByteString;
  CT: RawByteString;
begin
  if (Args.Count < 3) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'crypto.aesGcmEncrypt(plaintext, key, nonce, [aad]) butuh 3-4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'crypto.aesGcmEncrypt: plaintext/key/nonce harus string');

  if Args.Count = 4 then
  begin
    if TValue(Args[3]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.aesGcmEncrypt: aad harus string');
    AAD := RawByteString(TValue(Args[3]).StrVal);
  end
  else
    AAD := '';

  try
    CT := AESGCMEncrypt(
            RawByteString(TValue(Args[0]).StrVal),
            RawByteString(TValue(Args[1]).StrVal),
            RawByteString(TValue(Args[2]).StrVal),
            AAD);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.aesGcmEncrypt: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(CT));
end;

function Native_CryptoAESGCMDecrypt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  AAD: RawByteString;
  PT: RawByteString;
begin
  if (Args.Count < 3) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'crypto.aesGcmDecrypt(ct_with_tag, key, nonce, [aad]) butuh 3-4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'crypto.aesGcmDecrypt: ct/key/nonce harus string');

  if Args.Count = 4 then
  begin
    if TValue(Args[3]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.aesGcmDecrypt: aad harus string');
    AAD := RawByteString(TValue(Args[3]).StrVal);
  end
  else
    AAD := '';

  try
    PT := AESGCMDecrypt(
            RawByteString(TValue(Args[0]).StrVal),
            RawByteString(TValue(Args[1]).StrVal),
            RawByteString(TValue(Args[2]).StrVal),
            AAD);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.aesGcmDecrypt: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(PT));
end;

function Native_CryptoPBKDF2(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Password, Salt: string;
  Iterations, KeyLen: Integer;
  Derived: RawByteString;
begin
  if Args.Count <> 4 then
    raise EScriptRuntimeError.Create(
      'crypto.pbkdf2Sha256(password, salt, iterations, keyLen) butuh 4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtNumeric) or
     (TValue(Args[3]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create(
      'crypto.pbkdf2Sha256: password/salt string, iterations/keyLen numeric');

  Password := TValue(Args[0]).StrVal;
  Salt := TValue(Args[1]).StrVal;
  Iterations := Trunc(TValue(Args[2]).NumVal);
  KeyLen := Trunc(TValue(Args[3]).NumVal);

  try
    Derived := PBKDF2_SHA256(RawByteString(Password), RawByteString(Salt),
                              Iterations, KeyLen);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.pbkdf2Sha256: ' + E.Message);
  end;
  Result := TValue.CreateStr(string(Derived));
end;

function Native_CryptoSHA1Hex(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('crypto.sha1Hex(data) butuh 1 argumen string');
  Result := TValue.CreateStr(SHA1Hex(RawByteString(TValue(Args[0]).StrVal)));
end;

function Native_CryptoB64Encode(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('crypto.base64Encode(data) butuh 1 argumen string');
  Result := TValue.CreateStr(Base64Encode(RawByteString(TValue(Args[0]).StrVal)));
end;

function Native_CryptoB64Decode(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Raw: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('crypto.base64Decode(s) butuh 1 argumen string');
  Raw := Base64Decode(TValue(Args[0]).StrVal);
  Result := TValue.CreateStr(string(Raw));
end;

function Native_CryptoSHA256(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Data: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.sha256(s) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  Result := TValue.CreateStr(SHA256Hex(Data));
end;

function Native_CryptoSHA256Bytes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Data, Hash: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.sha256Bytes(s) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  Hash := SHA256Bytes(Data);
  Result := TValue.CreateStr(RawBytesToStr(Hash));
end;

function Native_CryptoHmacSHA256(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Key, Msg: RawByteString;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'crypto.hmacSha256(key, msg) membutuhkan 2 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  Key := StrToRawBytes(TValue(Args[0]).StrVal);
  Msg := StrToRawBytes(TValue(Args[1]).StrVal);
  Result := TValue.CreateStr(HMACSHA256Hex(Key, Msg));
end;

function Native_CryptoRandomBytes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  N: Integer;
  Bytes: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'crypto.randomBytes(n) membutuhkan 1 argumen numerik',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  N := Trunc(TValue(Args[0]).NumVal);
  if (N < 0) or (N > 1024 * 1024) then
  begin
    errMSG.callerror(138, 'crypto.randomBytes: n harus 0..1048576',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  Bytes := SecureRandomBytes(N);
  Result := TValue.CreateStr(RawBytesToStr(Bytes));
end;

function Native_CryptoRandomHex(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  N: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'crypto.randomHex(n) membutuhkan 1 argumen numerik',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  N := Trunc(TValue(Args[0]).NumVal);
  if (N < 0) or (N > 1024 * 1024) then
  begin
    errMSG.callerror(138, 'crypto.randomHex: n harus 0..1048576',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  
  Result := TValue.CreateStr(SecureRandomHex(N));
end;

function Native_CryptoConstantTimeEqual(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  A, B: RawByteString;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'crypto.constantTimeEqual(a, b) membutuhkan 2 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  A := StrToRawBytes(TValue(Args[0]).StrVal);
  B := StrToRawBytes(TValue(Args[1]).StrVal);
  Result := TValue.CreateBool(ConstantTimeEqual(A, B));
end;

// ════════════════════════════════════════════════════════════════
//  SHA-512 Core Implementation (FIPS 180-4)
// ════════════════════════════════════════════════════════════════

type
  TSHA512Ctx = record
    State: array[0..7] of QWord;
    Buffer: array[0..127] of Byte;
    BufLen: Integer;
    TotalLen: QWord;   // low 64 bits of bit-length (sufficient for practical use)
  end;

const
  K512: array[0..79] of QWord = (
    QWord($428A2F98D728AE22), QWord($7137449123EF65CD),
    QWord($B5C0FBCFEC4D3B2F), QWord($E9B5DBA58189DBBC),
    QWord($3956C25BF348B538), QWord($59F111F1B605D019),
    QWord($923F82A4AF194F9B), QWord($AB1C5ED5DA6D8118),
    QWord($D807AA98A3030242), QWord($12835B0145706FBE),
    QWord($243185BE4EE4B28C), QWord($550C7DC3D5FFB4E2),
    QWord($72BE5D74F27B896F), QWord($80DEB1FE3B1696B1),
    QWord($9BDC06A725C71235), QWord($C19BF174CF692694),
    QWord($E49B69C19EF14AD2), QWord($EFBE4786384F25E3),
    QWord($0FC19DC68B8CD5B5), QWord($240CA1CC77AC9C65),
    QWord($2DE92C6F592B0275), QWord($4A7484AA6EA6E483),
    QWord($5CB0A9DCBD41FBD4), QWord($76F988DA831153B5),
    QWord($983E5152EE66DFAB), QWord($A831C66D2DB43210),
    QWord($B00327C898FB213F), QWord($BF597FC7BEEF0EE4),
    QWord($C6E00BF33DA88FC2), QWord($D5A79147930AA725),
    QWord($06CA6351E003826F), QWord($142929670A0E6E70),
    QWord($27B70A8546D22FFC), QWord($2E1B21385C26C926),
    QWord($4D2C6DFC5AC42AED), QWord($53380D139D95B3DF),
    QWord($650A73548BAF63DE), QWord($766A0ABB3C77B2A8),
    QWord($81C2C92E47EDAEE6), QWord($92722C851482353B),
    QWord($A2BFE8A14CF10364), QWord($A81A664BBC423001),
    QWord($C24B8B70D0F89791), QWord($C76C51A30654BE30),
    QWord($D192E819D6EF5218), QWord($D69906245565A910),
    QWord($F40E35855771202A), QWord($106AA07032BBD1B8),
    QWord($19A4C116B8D2D0C8), QWord($1E376C085141AB53),
    QWord($2748774CDF8EEB99), QWord($34B0BCB5E19B48A8),
    QWord($391C0CB3C5C95A63), QWord($4ED8AA4AE3418ACB),
    QWord($5B9CCA4F7763E373), QWord($682E6FF3D6B2B8A3),
    QWord($748F82EE5DEFB2FC), QWord($78A5636F43172F60),
    QWord($84C87814A1F0AB72), QWord($8CC702081A6439EC),
    QWord($90BEFFFA23631E28), QWord($A4506CEBDE82BDE9),
    QWord($BEF9A3F7B2C67915), QWord($C67178F2E372532B),
    QWord($CA273ECEEA26619C), QWord($D186B8C721C0C207),
    QWord($EADA7DD6CDE0EB1E), QWord($F57D4F7FEE6ED178),
    QWord($06F067AA72176FBA), QWord($0A637DC5A2C898A6),
    QWord($113F9804BEF90DAE), QWord($1B710B35131C471B),
    QWord($28DB77F523047D84), QWord($32CAAB7B40C72493),
    QWord($3C9EBE0A15C9BEBC), QWord($431D67C49C100D4C),
    QWord($4CC5D4BECB3E42B6), QWord($597F299CFC657E2A),
    QWord($5FCB6FAB3AD6FAEC), QWord($6C44198C4A475817)
  );

function ROTR64(X: QWord; N: Integer): QWord; inline;
begin
  Result := (X shr N) or (X shl (64 - N));
end;

procedure SHA512_Init(var Ctx: TSHA512Ctx);
begin
  Ctx.State[0] := QWord($6A09E667F3BCC908);
  Ctx.State[1] := QWord($BB67AE8584CAA73B);
  Ctx.State[2] := QWord($3C6EF372FE94F82B);
  Ctx.State[3] := QWord($A54FF53A5F1D36F1);
  Ctx.State[4] := QWord($510E527FADE682D1);
  Ctx.State[5] := QWord($9B05688C2B3E6C1F);
  Ctx.State[6] := QWord($1F83D9ABFB41BD6B);
  Ctx.State[7] := QWord($5BE0CD19137E2179);
  Ctx.BufLen := 0;
  Ctx.TotalLen := 0;
end;

procedure SHA512_Transform(var Ctx: TSHA512Ctx);
var
  W: array[0..79] of QWord;
  A, B, C, D, E, F, G, H: QWord;
  T1, T2, S0, S1, Ch, Maj: QWord;
  i: Integer;
begin
  for i := 0 to 15 do
    W[i] := (QWord(Ctx.Buffer[i*8])     shl 56)
         or (QWord(Ctx.Buffer[i*8 + 1]) shl 48)
         or (QWord(Ctx.Buffer[i*8 + 2]) shl 40)
         or (QWord(Ctx.Buffer[i*8 + 3]) shl 32)
         or (QWord(Ctx.Buffer[i*8 + 4]) shl 24)
         or (QWord(Ctx.Buffer[i*8 + 5]) shl 16)
         or (QWord(Ctx.Buffer[i*8 + 6]) shl 8)
         or  QWord(Ctx.Buffer[i*8 + 7]);

  for i := 16 to 79 do
  begin
    S0 := ROTR64(W[i-15], 1) xor ROTR64(W[i-15], 8) xor (W[i-15] shr 7);
    S1 := ROTR64(W[i-2], 19) xor ROTR64(W[i-2], 61) xor (W[i-2] shr 6);
    W[i] := W[i-16] + S0 + W[i-7] + S1;
  end;

  A := Ctx.State[0]; B := Ctx.State[1]; C := Ctx.State[2]; D := Ctx.State[3];
  E := Ctx.State[4]; F := Ctx.State[5]; G := Ctx.State[6]; H := Ctx.State[7];

  for i := 0 to 79 do
  begin
    S1 := ROTR64(E, 14) xor ROTR64(E, 18) xor ROTR64(E, 41);
    Ch := (E and F) xor ((not E) and G);
    T1 := H + S1 + Ch + K512[i] + W[i];
    S0 := ROTR64(A, 28) xor ROTR64(A, 34) xor ROTR64(A, 39);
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

procedure SHA512_Update(var Ctx: TSHA512Ctx; Data: PByte; Len: Integer);
var
  i, Fill, Take: Integer;
begin
  Inc(Ctx.TotalLen, QWord(Len));
  i := 0;
  while i < Len do
  begin
    Fill := 128 - Ctx.BufLen;
    Take := Len - i;
    if Take > Fill then Take := Fill;
    Move(Data[i], Ctx.Buffer[Ctx.BufLen], Take);
    Inc(Ctx.BufLen, Take);
    Inc(i, Take);
    if Ctx.BufLen = 128 then
    begin
      SHA512_Transform(Ctx);
      Ctx.BufLen := 0;
    end;
  end;
end;

procedure SHA512_Final(var Ctx: TSHA512Ctx; out Digest: array of Byte);
var
  Pad: array[0..127] of Byte;
  PadLen, i: Integer;
  BitLenLo, BitLenHi: QWord;
begin
  FillChar(Pad, SizeOf(Pad), 0);
  Pad[0] := $80;

  PadLen := 112 - (Ctx.BufLen mod 128);
  if PadLen <= 0 then PadLen := PadLen + 128;

  BitLenLo := Ctx.TotalLen * 8;
  BitLenHi := 0;   // practical limit: 2^64 bytes max input

  SHA512_Update(Ctx, @Pad[0], PadLen);

  // 16-byte big-endian bit length: high 8 bytes (zeros) + low 8 bytes
  Pad[0]  := Byte((BitLenHi shr 56) and $FF);
  Pad[1]  := Byte((BitLenHi shr 48) and $FF);
  Pad[2]  := Byte((BitLenHi shr 40) and $FF);
  Pad[3]  := Byte((BitLenHi shr 32) and $FF);
  Pad[4]  := Byte((BitLenHi shr 24) and $FF);
  Pad[5]  := Byte((BitLenHi shr 16) and $FF);
  Pad[6]  := Byte((BitLenHi shr  8) and $FF);
  Pad[7]  := Byte((BitLenHi      ) and $FF);
  Pad[8]  := Byte((BitLenLo shr 56) and $FF);
  Pad[9]  := Byte((BitLenLo shr 48) and $FF);
  Pad[10] := Byte((BitLenLo shr 40) and $FF);
  Pad[11] := Byte((BitLenLo shr 32) and $FF);
  Pad[12] := Byte((BitLenLo shr 24) and $FF);
  Pad[13] := Byte((BitLenLo shr 16) and $FF);
  Pad[14] := Byte((BitLenLo shr  8) and $FF);
  Pad[15] := Byte((BitLenLo      ) and $FF);
  SHA512_Update(Ctx, @Pad[0], 16);

  for i := 0 to 7 do
  begin
    Digest[i*8]     := Byte((Ctx.State[i] shr 56) and $FF);
    Digest[i*8 + 1] := Byte((Ctx.State[i] shr 48) and $FF);
    Digest[i*8 + 2] := Byte((Ctx.State[i] shr 40) and $FF);
    Digest[i*8 + 3] := Byte((Ctx.State[i] shr 32) and $FF);
    Digest[i*8 + 4] := Byte((Ctx.State[i] shr 24) and $FF);
    Digest[i*8 + 5] := Byte((Ctx.State[i] shr 16) and $FF);
    Digest[i*8 + 6] := Byte((Ctx.State[i] shr  8) and $FF);
    Digest[i*8 + 7] := Byte((Ctx.State[i]      ) and $FF);
  end;
end;

function SHA512Bytes(const Data: RawByteString): RawByteString;
var
  Ctx: TSHA512Ctx;
  Digest: array[0..63] of Byte;
begin
  SHA512_Init(Ctx);
  if Length(Data) > 0 then
    SHA512_Update(Ctx, @Data[1], Length(Data));
  SHA512_Final(Ctx, Digest);
  SetLength(Result, 64);
  Move(Digest[0], Result[1], 64);
end;

function SHA512Hex(const Data: RawByteString): string;
begin
  Result := BytesToHex(SHA512Bytes(Data));
end;

function ROTL64(X: QWord; N: Integer): QWord; inline;
begin
  Result := (X shl N) or (X shr (64 - N));
end;

procedure KeccakF1600(var St: array of QWord);
var
  Round, i, j: Integer;
  Bc: array[0..4] of QWord;
  T: QWord;
begin
  for Round := 0 to 23 do
  begin
    // Theta
    for i := 0 to 4 do
      Bc[i] := St[i] xor St[i+5] xor St[i+10] xor St[i+15] xor St[i+20];
    for i := 0 to 4 do
    begin
      T := Bc[(i+4) mod 5] xor ROTL64(Bc[(i+1) mod 5], 1);   // D[i]
      for j := 0 to 4 do
        St[j*5 + i] := St[j*5 + i] xor T;
    end;
    
    // Rho + Pi
    T := St[1];
    for i := 0 to 23 do
    begin
      j := KeccakPiln[i];
      Bc[0] := St[j];
      St[j] := ROTL64(T, KeccakRotc[i]);
      T := Bc[0];
    end;

    // Chi
    for j := 0 to 4 do
    begin
      for i := 0 to 4 do
        Bc[i] := St[i + 5*j];
      for i := 0 to 4 do
        St[i + 5*j] := Bc[i] xor ((not Bc[(i+1) mod 5]) and Bc[(i+2) mod 5]);
    end;

    // Iota
    St[0] := St[0] xor KeccakRndc[Round];
  end;
end;

function SHA3_512Bytes(const Data: RawByteString): RawByteString;
const
  RATE_BYTES = 72;   // 576 bits = 72 bytes (SHA3-512 rate)
  RATE_LANES = 9;    // 72 / 8
var
  St: array[0..24] of QWord;
  Block: array[0..RATE_BYTES-1] of Byte;
  DataLen, BlockStart, i, j, k: Integer;
  T: QWord;
begin
  DataLen := Length(Data);
  FillChar(St, SizeOf(St), 0);

  // Absorb full blocks (72 bytes each)
  BlockStart := 1;
  while BlockStart + RATE_BYTES - 1 <= DataLen do
  begin
    for i := 0 to RATE_BYTES - 1 do
      Block[i] := Ord(Data[BlockStart + i]);
    for j := 0 to RATE_LANES - 1 do
    begin
      T := 0;
      for k := 0 to 7 do
        T := T or (QWord(Block[j*8 + k]) shl (k*8));
      St[j] := St[j] xor T;
    end;
    KeccakF1600(St);
    Inc(BlockStart, RATE_BYTES);
  end;

  // Last partial block (or empty block if input is rate-aligned)
  FillChar(Block, RATE_BYTES, 0);
  i := 0;
  while BlockStart + i <= DataLen do
  begin
    Block[i] := Ord(Data[BlockStart + i]);
    Inc(i);
  end;
  Block[i] := $06;                          // SHA3 domain separator (FIPS 202)
  Block[RATE_BYTES - 1] := Block[RATE_BYTES - 1] or $80;   // pad10*1 final bit

  for j := 0 to RATE_LANES - 1 do
  begin
    T := 0;
    for k := 0 to 7 do
      T := T or (QWord(Block[j*8 + k]) shl (k*8));
    St[j] := St[j] xor T;
  end;
  KeccakF1600(St);

  // Squeeze 64 bytes (fits in single rate block since 64 < 72)
  SetLength(Result, 64);
  for j := 0 to 7 do
  begin
    Result[j*8 + 1] := Char(Byte(St[j]));
    Result[j*8 + 2] := Char(Byte(St[j] shr 8));
    Result[j*8 + 3] := Char(Byte(St[j] shr 16));
    Result[j*8 + 4] := Char(Byte(St[j] shr 24));
    Result[j*8 + 5] := Char(Byte(St[j] shr 32));
    Result[j*8 + 6] := Char(Byte(St[j] shr 40));
    Result[j*8 + 7] := Char(Byte(St[j] shr 48));
    Result[j*8 + 8] := Char(Byte(St[j] shr 56));
  end;
end;

function SHA3_512Hex(const Data: RawByteString): string;
begin
  Result := BytesToHex(SHA3_512Bytes(Data));
end;

function Load64LE(P: PByte): QWord; inline;
begin
  Result := QWord(P[0]) or (QWord(P[1]) shl 8) or (QWord(P[2]) shl 16) or
            (QWord(P[3]) shl 24) or (QWord(P[4]) shl 32) or (QWord(P[5]) shl 40) or
            (QWord(P[6]) shl 48) or (QWord(P[7]) shl 56);
end;

procedure Store64LE(P: PByte; V: QWord); inline;
begin
  P[0] := Byte(V and $FF);
  P[1] := Byte((V shr 8) and $FF);
  P[2] := Byte((V shr 16) and $FF);
  P[3] := Byte((V shr 24) and $FF);
  P[4] := Byte((V shr 32) and $FF);
  P[5] := Byte((V shr 40) and $FF);
  P[6] := Byte((V shr 48) and $FF);
  P[7] := Byte((V shr 56) and $FF);
end;

function ROTR64b2b(X: QWord; N: Integer): QWord; inline;
begin
  Result := (X shr N) or (X shl (64 - N));
end;

procedure BLAKE2bG(var V: array of QWord; a, b, c, d: Integer; X, Y: QWord); inline;
begin
  V[a] := V[a] + V[b] + X;   V[d] := ROTR64b2b(V[d] xor V[a], 32);
  V[c] := V[c] + V[d];       V[b] := ROTR64b2b(V[b] xor V[c], 24);
  V[a] := V[a] + V[b] + Y;   V[d] := ROTR64b2b(V[d] xor V[a], 16);
  V[c] := V[c] + V[d];       V[b] := ROTR64b2b(V[b] xor V[c], 63);
end;

procedure BLAKE2bCompress(var S: TBLAKE2bState; Block: PByte; LastBlock: Boolean);
var
  V: array[0..15] of QWord;
  M: array[0..15] of QWord;
  i, R: Integer;
begin
  for i := 0 to 15 do
    M[i] := Load64LE(Block + i*8);

  for i := 0 to 7 do V[i] := S.H[i];
  for i := 0 to 7 do V[i+8] := BLAKE2bIV[i];

  V[12] := V[12] xor S.T[0];
  V[13] := V[13] xor S.T[1];
  if LastBlock then V[14] := not V[14];

  for R := 0 to 11 do
  begin
    BLAKE2bG(V, 0, 4,  8, 12, M[BLAKE2bSigma[R mod 10][ 0]], M[BLAKE2bSigma[R mod 10][ 1]]);
    BLAKE2bG(V, 1, 5,  9, 13, M[BLAKE2bSigma[R mod 10][ 2]], M[BLAKE2bSigma[R mod 10][ 3]]);
    BLAKE2bG(V, 2, 6, 10, 14, M[BLAKE2bSigma[R mod 10][ 4]], M[BLAKE2bSigma[R mod 10][ 5]]);
    BLAKE2bG(V, 3, 7, 11, 15, M[BLAKE2bSigma[R mod 10][ 6]], M[BLAKE2bSigma[R mod 10][ 7]]);
    BLAKE2bG(V, 0, 5, 10, 15, M[BLAKE2bSigma[R mod 10][ 8]], M[BLAKE2bSigma[R mod 10][ 9]]);
    BLAKE2bG(V, 1, 6, 11, 12, M[BLAKE2bSigma[R mod 10][10]], M[BLAKE2bSigma[R mod 10][11]]);
    BLAKE2bG(V, 2, 7,  8, 13, M[BLAKE2bSigma[R mod 10][12]], M[BLAKE2bSigma[R mod 10][13]]);
    BLAKE2bG(V, 3, 4,  9, 14, M[BLAKE2bSigma[R mod 10][14]], M[BLAKE2bSigma[R mod 10][15]]);
  end;

  for i := 0 to 7 do
    S.H[i] := S.H[i] xor V[i] xor V[i+8];
end;

procedure BLAKE2bInit(var S: TBLAKE2bState; OutLen: Integer);
var i: Integer;
begin
  if (OutLen < 1) or (OutLen > 64) then
    raise ECryptoError.Create('BLAKE2b: OutLen harus 1..64');
  for i := 0 to 7 do S.H[i] := BLAKE2bIV[i];
  S.H[0] := S.H[0] xor QWord($01010000) xor QWord(OutLen);
  S.T[0] := 0; S.T[1] := 0;
  S.BufLen := 0;
  S.OutLen := OutLen;
end;

procedure BLAKE2bUpdate(var S: TBLAKE2bState; Data: PByte; Len: Integer);
var
  i, Fill, Take: Integer;
begin
  i := 0;
  while i < Len do
  begin
    if S.BufLen = 128 then
    begin
      S.T[0] := S.T[0] + 128;
      if S.T[0] < 128 then Inc(S.T[1]);
      BLAKE2bCompress(S, @S.Buf[0], False);
      S.BufLen := 0;
    end;
    Fill := 128 - S.BufLen;
    Take := Len - i;
    if Take > Fill then Take := Fill;
    Move(Data[i], S.Buf[S.BufLen], Take);
    Inc(S.BufLen, Take);
    Inc(i, Take);
  end;
end;

procedure BLAKE2bFinal(var S: TBLAKE2bState; OutDigest: PByte);
var
  Full: array[0..63] of Byte;
  i, j: Integer;
begin
  S.T[0] := S.T[0] + QWord(S.BufLen);
  if S.T[0] < QWord(S.BufLen) then Inc(S.T[1]);
  FillChar(S.Buf[S.BufLen], 128 - S.BufLen, 0);
  BLAKE2bCompress(S, @S.Buf[0], True);
  for i := 0 to 7 do
    for j := 0 to 7 do
      Full[i*8 + j] := Byte((S.H[i] shr (j*8)) and $FF);
  Move(Full[0], OutDigest^, S.OutLen);
end;

function BLAKE2bCore(Data: PByte; DataLen: Integer; OutLen: Integer): RawByteString;
var
  S: TBLAKE2bState;
begin
  BLAKE2bInit(S, OutLen);
  if DataLen > 0 then
    BLAKE2bUpdate(S, Data, DataLen);
  SetLength(Result, OutLen);
  BLAKE2bFinal(S, @Result[1]);
end;

function BLAKE2bBytes(const Data: RawByteString; OutLen: Integer = 64): RawByteString;
begin
  if Length(Data) = 0 then
    Result := BLAKE2bCore(nil, 0, OutLen)
  else
    Result := BLAKE2bCore(@Data[1], Length(Data), OutLen);
end;

function BLAKE2bHex(const Data: RawByteString; OutLen: Integer = 64): string;
begin
  Result := BytesToHex(BLAKE2bBytes(Data, OutLen));
end;

function fBlaMka(x, y: QWord): QWord; inline;
begin
  Result := (x + y) + (QWord(2) * QWord(Cardinal(x)) * QWord(Cardinal(y)));
end;

procedure Argon2G(var a, b, c, d: QWord); inline;
begin
  a := fBlaMka(a, b); d := ROTR64b2b(d xor a, 32);
  c := fBlaMka(c, d); b := ROTR64b2b(b xor c, 24);
  a := fBlaMka(a, b); d := ROTR64b2b(d xor a, 16);
  c := fBlaMka(c, d); b := ROTR64b2b(b xor c, 63);
end;

procedure Argon2Round16(var v0, v1, v2, v3, v4, v5, v6, v7,
                        v8, v9, v10, v11, v12, v13, v14, v15: QWord); inline;
begin
  Argon2G(v0, v4, v8,  v12); Argon2G(v1, v5, v9,  v13);
  Argon2G(v2, v6, v10, v14); Argon2G(v3, v7, v11, v15);
  Argon2G(v0, v5, v10, v15); Argon2G(v1, v6, v11, v12);
  Argon2G(v2, v7, v8,  v13); Argon2G(v3, v4, v9,  v14);
end;

procedure Argon2FillBlock(PrevBlock, RefBlock, NextBlock: PByte; WithXor: Boolean);
var
  R, Tmp: array[0..127] of QWord;
  i: Integer;
  NextOld: QWord;
begin
  for i := 0 to 127 do
    R[i] := Load64LE(RefBlock + i*8) xor Load64LE(PrevBlock + i*8);
  for i := 0 to 127 do
    Tmp[i] := R[i];
  if WithXor then
    for i := 0 to 127 do
    begin
      NextOld := Load64LE(NextBlock + i*8);
      Tmp[i] := Tmp[i] xor NextOld;
    end;

  for i := 0 to 7 do
    Argon2Round16(R[16*i], R[16*i+1], R[16*i+2], R[16*i+3],
                  R[16*i+4], R[16*i+5], R[16*i+6], R[16*i+7],
                  R[16*i+8], R[16*i+9], R[16*i+10], R[16*i+11],
                  R[16*i+12], R[16*i+13], R[16*i+14], R[16*i+15]);

  for i := 0 to 7 do
    Argon2Round16(R[2*i], R[2*i+1], R[2*i+16], R[2*i+17],
                  R[2*i+32], R[2*i+33], R[2*i+48], R[2*i+49],
                  R[2*i+64], R[2*i+65], R[2*i+80], R[2*i+81],
                  R[2*i+96], R[2*i+97], R[2*i+112], R[2*i+113]);

  for i := 0 to 127 do
    Store64LE(NextBlock + i*8, Tmp[i] xor R[i]);
end;

function Argon2HPrime(OutLen: Integer; const InData: RawByteString): RawByteString;
var
  V, InPrefix, ChunkOut: RawByteString;
  i, R, Remainder, OldLen: Integer;
begin
  SetLength(InPrefix, 4 + Length(InData));
  InPrefix[1] := Char(OutLen and $FF);
  InPrefix[2] := Char((OutLen shr 8) and $FF);
  InPrefix[3] := Char((OutLen shr 16) and $FF);
  InPrefix[4] := Char((OutLen shr 24) and $FF);
  if Length(InData) > 0 then
    Move(InData[1], InPrefix[5], Length(InData));

  { Selalu hitung BLAKE2b-512 (64-byte) — sesuai RFC 9106 §3.3.
    BLAKE2b parameter block mengandung digest_length, sehingga
    BLAKE2b-N(X) != BLAKE2b-512(X)[:N]. }
  V := BLAKE2bCore(@InPrefix[1], Length(InPrefix), 64);

  { Short output — truncate V }
  if OutLen <= 64 then
  begin
    SetLength(V, OutLen);
    Exit(V);
  end;

  { Long output — chain 32-byte blocks, final block full 64 bytes }
  R := (OutLen + 31) div 32 - 2;
  SetLength(Result, R * 32);
  Move(V[1], Result[1], 32);

  for i := 2 to R do
  begin
    ChunkOut := BLAKE2bCore(@V[1], 64, 64);   // BLAKE2b-512(V) — hash penuh
    V := ChunkOut;
    Move(V[1], Result[(i-1)*32 + 1], 32);
  end;

  Remainder := OutLen - R * 32;
  ChunkOut := BLAKE2bCore(@V[1], 64, 64);     // BLAKE2b-512(V) — hash penuh
  OldLen := Length(Result);
  SetLength(Result, OutLen);
  Move(ChunkOut[1], Result[OldLen + 1], Remainder);
end;

function Argon2id(const Password, Salt: RawByteString;
                  TimeCost, MemoryCostKB, Parallelism, KeyLen: Integer): RawByteString;
var
  H0, H0Data, FinalBlock, FinalC: RawByteString;
  MemBlocks, MemBlocksAligned, LaneLen, SegLen: Integer;
  Memory: array of TArgon2Block;
  B, TmpBlock: TArgon2Block;
  PrevBlock, RefBlock, NextBlock: PByte;
  ZeroBlock, InputBlock, AddressBlock: TArgon2Block;
  p, pass, slice, idx, Index_, RefLane, RefIndex, k: Integer;
  PseudoRand: QWord;
  SameLane: Boolean;

  procedure AppendLE32(var Dst: RawByteString; V: Cardinal);
  var OldLen: Integer;
  begin
    OldLen := Length(Dst);
    SetLength(Dst, OldLen + 4);
    Dst[OldLen + 1] := Char(V and $FF);
    Dst[OldLen + 2] := Char((V shr 8) and $FF);
    Dst[OldLen + 3] := Char((V shr 16) and $FF);
    Dst[OldLen + 4] := Char((V shr 24) and $FF);
  end;

  procedure AppendBytes(var Dst: RawByteString; const S: RawByteString);
  begin
    AppendLE32(Dst, Cardinal(Length(S)));
    if Length(S) > 0 then
      Dst := Dst + S;
  end;

  function IndexAlpha(pass_, slice_, index_: Integer; pseudo_rand: Cardinal;
                      same_lane_: Boolean): Cardinal;
  var
    ref_area_size, rel_pos, start_pos, abs_pos: QWord;
  begin
    if pass_ = 0 then
    begin
      if slice_ = 0 then
      begin
        if index_ <= 0 then
          ref_area_size := 0
        else
          ref_area_size := QWord(index_ - 1);
      end
      else if same_lane_ then
        ref_area_size := QWord(slice_) * QWord(SegLen) + QWord(index_) - 1
      else
        ref_area_size := QWord(slice_) * QWord(SegLen) -
                         QWord(Ord(index_ = 0));
    end
    else
    begin
      if same_lane_ then
        ref_area_size := QWord(LaneLen - SegLen) + QWord(index_) - 1
      else
        ref_area_size := QWord(LaneLen - SegLen) - QWord(Ord(index_ = 0));
    end;

    rel_pos := QWord(pseudo_rand);
    rel_pos := (rel_pos * rel_pos) shr 32;
    if ref_area_size > 0 then
      rel_pos := ref_area_size - 1 - ((ref_area_size * rel_pos) shr 32)
    else
      rel_pos := 0;

    start_pos := 0;
    if pass_ <> 0 then
    begin
      if slice_ = Arg2SyncPoints - 1 then
        start_pos := 0
      else
        start_pos := QWord(slice_ + 1) * QWord(SegLen);
    end;

    abs_pos := (start_pos + rel_pos) mod QWord(LaneLen);
    Result := Cardinal(abs_pos);
  end;

  procedure NextAddresses;
  begin
    Inc(InputBlock[6]);
    Argon2FillBlock(@ZeroBlock[0], @InputBlock[0], @AddressBlock[0], False);
    Argon2FillBlock(@ZeroBlock[0], @AddressBlock[0], @AddressBlock[0], False);
  end;

begin
  if TimeCost < 1 then
    raise ECryptoError.Create('Argon2id: TimeCost minimal 1');
  if MemoryCostKB < 8 * Parallelism then
    raise ECryptoError.Create('Argon2id: MemoryCostKB minimal 8*Parallelism');
  if Parallelism < 1 then
    raise ECryptoError.Create('Argon2id: Parallelism minimal 1');
  if KeyLen < 4 then
    raise ECryptoError.Create('Argon2id: KeyLen minimal 4');
  if Length(Salt) < 8 then
    raise ECryptoError.Create('Argon2id: Salt minimal 8 byte');
  if MemoryCostKB > 4194304 then
    raise ECryptoError.Create('Argon2id: MemoryCostKB > 4 GB tidak didukung');

  MemBlocksAligned := 4 * Parallelism * (MemoryCostKB div (4 * Parallelism));
  LaneLen := MemBlocksAligned div Parallelism;
  SegLen := LaneLen div Arg2SyncPoints;
  MemBlocks := MemBlocksAligned;

  H0Data := '';
  AppendLE32(H0Data, Cardinal(Parallelism));
  AppendLE32(H0Data, Cardinal(KeyLen));
  AppendLE32(H0Data, Cardinal(MemoryCostKB));
  AppendLE32(H0Data, Cardinal(TimeCost));
  AppendLE32(H0Data, Cardinal(Arg2Version));
  AppendLE32(H0Data, Cardinal(Arg2TypeID));
  AppendBytes(H0Data, Password);
  AppendBytes(H0Data, Salt);
  AppendBytes(H0Data, '');
  AppendBytes(H0Data, '');
  H0 := BLAKE2bCore(@H0Data[1], Length(H0Data), 64);

  SetLength(Memory, MemBlocks);
  FillChar(Memory[0], MemBlocks * SizeOf(TArgon2Block), 0);

  for p := 0 to Parallelism - 1 do
    for k := 0 to 1 do
    begin
      FinalBlock := H0;
      AppendLE32(FinalBlock, Cardinal(k));
      AppendLE32(FinalBlock, Cardinal(p));
      FinalC := Argon2HPrime(1024, FinalBlock);
      Move(FinalC[1], Memory[p * LaneLen + k], 1024);
    end;

  for pass := 0 to TimeCost - 1 do
    for slice := 0 to Arg2SyncPoints - 1 do
      for p := 0 to Parallelism - 1 do
      begin
        if (pass = 0) and (slice < 2) then
        begin
          FillChar(ZeroBlock, SizeOf(ZeroBlock), 0);
          FillChar(InputBlock, SizeOf(InputBlock), 0);
          InputBlock[0] := QWord(pass);
          InputBlock[1] := QWord(p);
          InputBlock[2] := QWord(slice);
          InputBlock[3] := QWord(MemBlocksAligned);
          InputBlock[4] := QWord(TimeCost);
          InputBlock[5] := QWord(Arg2TypeID);
          NextAddresses;
        end;

        for idx := 0 to SegLen - 1 do
        begin
          if (pass = 0) and (slice = 0) and (idx < 2) then
            Continue;

          Index_ := slice * SegLen + idx;
          PrevBlock := PByte(@Memory[p * LaneLen + ((Index_ - 1 + LaneLen) mod LaneLen)]);

          if (pass = 0) and (slice < 2) then
          begin
            if (idx > 0) and ((idx mod 128) = 0) then
              NextAddresses;
            PseudoRand := AddressBlock[idx mod 128];
          end
          else
            PseudoRand := Load64LE(PrevBlock);

          if Parallelism = 1 then
          begin
            RefLane := p;
            SameLane := True;
          end
          else if (pass = 0) and (slice = 0) then
          begin
            RefLane := p;
            SameLane := True;
          end
          else
          begin
            RefLane := Integer((PseudoRand shr 32) mod QWord(Parallelism));
            SameLane := (RefLane = p);
          end;

          RefIndex := Integer(IndexAlpha(pass, slice, idx,
                           Cardinal(PseudoRand and $FFFFFFFF), SameLane));
          RefBlock := PByte(@Memory[RefLane * LaneLen + RefIndex]);
          NextBlock := PByte(@Memory[p * LaneLen + Index_]);

          Argon2FillBlock(PrevBlock, RefBlock, NextBlock, pass > 0);
        end;
      end;

  FillChar(B, SizeOf(B), 0);
  for p := 0 to Parallelism - 1 do
    for k := 0 to 127 do
      B[k] := B[k] xor Memory[p * LaneLen + LaneLen - 1][k];

  SetLength(FinalC, 1024);
  Move(B[0], FinalC[1], 1024);
  Result := Argon2HPrime(KeyLen, FinalC);
end;

function Native_CryptoBLAKE2b(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  OutLen: Integer;
  Data, Hash: RawByteString;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('crypto.blake2b(data, [outlen]) butuh 1-2 argumen');
  if TValue(Args[0]).DataType <> dtString then
    raise EScriptRuntimeError.Create('crypto.blake2b: data harus string');
  OutLen := 64;
  if Args.Count = 2 then
  begin
    if TValue(Args[1]).DataType <> dtNumeric then
      raise EScriptRuntimeError.Create('crypto.blake2b: outlen harus numeric');
    OutLen := Trunc(TValue(Args[1]).NumVal);
  end;
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  try
    Hash := BLAKE2bBytes(Data, OutLen);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.blake2b: ' + E.Message);
  end;
  Result := TValue.CreateStr(BytesToHex(Hash));
end;

function Native_CryptoBLAKE2bBytes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  OutLen: Integer;
  Data, Hash: RawByteString;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('crypto.blake2bBytes(data, [outlen]) butuh 1-2 argumen');
  if TValue(Args[0]).DataType <> dtString then
    raise EScriptRuntimeError.Create('crypto.blake2bBytes: data harus string');
  OutLen := 64;
  if Args.Count = 2 then
  begin
    if TValue(Args[1]).DataType <> dtNumeric then
      raise EScriptRuntimeError.Create('crypto.blake2bBytes: outlen harus numeric');
    OutLen := Trunc(TValue(Args[1]).NumVal);
  end;
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  try
    Hash := BLAKE2bBytes(Data, OutLen);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.blake2bBytes: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(Hash));
end;

function Native_CryptoArgon2id(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Password, Salt, Hash: RawByteString;
  TimeCost, MemoryKB, Parallelism, KeyLen: Integer;
begin
  if (Args.Count < 4) or (Args.Count > 6) then
    raise EScriptRuntimeError.Create(
      'crypto.argon2id(password, salt, timeCost, memKB, [parallelism], [keyLen]) butuh 4-6 argumen');
  if TValue(Args[0]).DataType <> dtString then
    raise EScriptRuntimeError.Create('crypto.argon2id: password harus string');
  if TValue(Args[1]).DataType <> dtString then
    raise EScriptRuntimeError.Create('crypto.argon2id: salt harus string');
  if TValue(Args[2]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('crypto.argon2id: timeCost harus numeric');
  if TValue(Args[3]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('crypto.argon2id: memCostKB harus numeric');

  Password := StrToRawBytes(TValue(Args[0]).StrVal);
  Salt := StrToRawBytes(TValue(Args[1]).StrVal);
  TimeCost := Trunc(TValue(Args[2]).NumVal);
  MemoryKB := Trunc(TValue(Args[3]).NumVal);
  Parallelism := 1;
  KeyLen := 32;

  if Args.Count >= 5 then
    if TValue(Args[4]).DataType = dtNumeric then
      Parallelism := Trunc(TValue(Args[4]).NumVal);
  if Args.Count >= 6 then
    if TValue(Args[5]).DataType = dtNumeric then
      KeyLen := Trunc(TValue(Args[5]).NumVal);

  try
    Hash := Argon2id(Password, Salt, TimeCost, MemoryKB, Parallelism, KeyLen);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.argon2id: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(Hash));
end;

function Native_CryptoSHA512(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Data: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.sha512(s) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  Result := TValue.CreateStr(SHA512Hex(Data));
end;

function Native_CryptoSHA512Bytes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Data, Hash: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.sha512Bytes(s) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  Hash := SHA512Bytes(Data);
  Result := TValue.CreateStr(RawBytesToStr(Hash));
end;

function Native_CryptoSHA3_512(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Data: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.sha3_512(s) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  Result := TValue.CreateStr(SHA3_512Hex(Data));
end;

function Native_CryptoSHA3_512Bytes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Data, Hash: RawByteString;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'crypto.sha3_512Bytes(s) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Data := StrToRawBytes(TValue(Args[0]).StrVal);
  Hash := SHA3_512Bytes(Data);
  Result := TValue.CreateStr(RawBytesToStr(Hash));
end;

{ GF(2^128) multiplication in GCM.
  Polynomial: x^128 + x^7 + x^2 + x + 1.
  Bits numbered MSB-first (bit 0 = MSB of byte 0). }
procedure GF128Mul(const X, Y: TGcmBlock; out Z: TGcmBlock);
var
  XH, XL, VH, VL, ZH, ZL: QWord;
  i: Integer;
  VBit: Boolean;
begin
  // Load X and Y as two big-endian QWords
  XH := 0; XL := 0; VH := 0; VL := 0;
  for i := 0 to 7 do
  begin
    XH := (XH shl 8) or QWord(X[i]);
    XL := (XL shl 8) or QWord(X[8 + i]);
    VH := (VH shl 8) or QWord(Y[i]);
    VL := (VL shl 8) or QWord(Y[8 + i]);
  end;

  ZH := 0; ZL := 0;

  for i := 0 to 127 do
  begin
    // Extract X's bit i (MSB-first)
    if i < 64 then
    begin
      if ((XH shr (63 - i)) and 1) <> 0 then
      begin
        ZH := ZH xor VH;
        ZL := ZL xor VL;
      end;
    end
    else
    begin
      if ((XL shr (127 - i)) and 1) <> 0 then
      begin
        ZH := ZH xor VH;
        ZL := ZL xor VL;
      end;
    end;

    // Capture V's LSB (old bit 127) before shift
    VBit := (VL and 1) <> 0;

    // V := V >> 1 (128-bit right shift)
    VL := (VL shr 1) or (VH shl 63);
    VH := VH shr 1;

    // If old bit 127 was 1, apply reduction
    if VBit then
      VH := VH xor QWord($E100000000000000);
  end;

  // Store Z as big-endian
  for i := 0 to 7 do
  begin
    Z[i] := Byte((ZH shr (56 - i*8)) and $FF);
    Z[8 + i] := Byte((ZL shr (56 - i*8)) and $FF);
  end;
end;

{ Increment the last 32 bits of a block (mod 2^32, big-endian). }
procedure GcmInc32(var Block: TGcmBlock);
var
  Counter: Cardinal;
begin
  Counter := (Cardinal(Block[12]) shl 24) or
             (Cardinal(Block[13]) shl 16) or
             (Cardinal(Block[14]) shl 8) or
              Cardinal(Block[15]);
  Inc(Counter);
  Block[12] := Byte((Counter shr 24) and $FF);
  Block[13] := Byte((Counter shr 16) and $FF);
  Block[14] := Byte((Counter shr 8) and $FF);
  Block[15] := Byte(Counter and $FF);
end;

{ GHASH step: GH := (GH xor Data) * H }
procedure GcmGHASH(var GH: TGcmBlock; const H: TGcmBlock; const Data: TGcmBlock);
var
  T: TGcmBlock;
  i: Integer;
begin
  for i := 0 to 15 do
    T[i] := GH[i] xor Data[i];
  GF128Mul(T, H, GH);
end;

function AESGCMEncrypt(const Plaintext, Key, Nonce, AAD: RawByteString): RawByteString;
var
  Ctx: TAESContext;
  H, J0, CB, KS, GH, Tag, EncTag, BlockBuf: TGcmBlock;
  CT: RawByteString;
  i, j, AADOff, CTOff, CTLenBytes: Integer;
  AADLen, CTLen: QWord;
begin
  if (Length(Key) <> 16) and (Length(Key) <> 24) and (Length(Key) <> 32) then
    raise ECryptoError.Create('AES-GCM: key harus 16/24/32 byte');
  if Length(Nonce) <> 12 then
    raise ECryptoError.Create('AES-GCM: nonce harus 12 byte');

  AES_KeyExpansion(Ctx, @Key[1], Length(Key));

  // H = E(K, 0^128)
  FillChar(H, 16, 0);
  AES_EncryptBlock(Ctx, @H[0], @H[0]);

  // J0 = Nonce || 0x00000001 (12-byte nonce + 4-byte counter)
  Move(Nonce[1], J0[0], 12);
  J0[12] := 0; J0[13] := 0; J0[14] := 0; J0[15] := 1;

  // GCTR: encrypt plaintext (counter starts at inc32(J0))
  Move(J0[0], CB[0], 16);
  SetLength(CT, Length(Plaintext));
  i := 1;
  while i <= Length(Plaintext) do
  begin
    GcmInc32(CB);
    AES_EncryptBlock(Ctx, @CB[0], @KS[0]);
    for j := 0 to 15 do
      if i + j <= Length(Plaintext) then
        CT[i + j] := Char(Byte(Plaintext[i + j]) xor KS[j]);
    Inc(i, 16);
  end;

  // GHASH: AAD || 0-pad || CT || 0-pad || [AAD_bits(8B BE)] [CT_bits(8B BE)]
  FillChar(GH, 16, 0);

  // Process AAD
  AADOff := 1;
  while AADOff <= Length(AAD) do
  begin
    FillChar(BlockBuf, 16, 0);
    for j := 0 to 15 do
      if AADOff + j <= Length(AAD) then
        BlockBuf[j] := Byte(AAD[AADOff + j]);
    GcmGHASH(GH, H, BlockBuf);
    Inc(AADOff, 16);
  end;

  // Process CT
  CTOff := 1;
  while CTOff <= Length(CT) do
  begin
    FillChar(BlockBuf, 16, 0);
    for j := 0 to 15 do
      if CTOff + j <= Length(CT) then
        BlockBuf[j] := Byte(CT[CTOff + j]);
    GcmGHASH(GH, H, BlockBuf);
    Inc(CTOff, 16);
  end;

  // Length block: AAD bit-length (8B BE) || CT bit-length (8B BE)
  AADLen := QWord(Length(AAD)) * 8;
  CTLen := QWord(Length(CT)) * 8;
  FillChar(BlockBuf, 16, 0);
  for j := 0 to 7 do
  begin
    BlockBuf[j] := Byte((AADLen shr (56 - j*8)) and $FF);
    BlockBuf[8 + j] := Byte((CTLen shr (56 - j*8)) and $FF);
  end;
  GcmGHASH(GH, H, BlockBuf);

  // Tag = GHASH xor E(K, J0)
  AES_EncryptBlock(Ctx, @J0[0], @EncTag[0]);
  for j := 0 to 15 do
    Tag[j] := GH[j] xor EncTag[j];

  // Result = CT || Tag
  CTLenBytes := Length(CT);
  SetLength(Result, CTLenBytes + 16);
  if CTLenBytes > 0 then
    Move(CT[1], Result[1], CTLenBytes);
  Move(Tag[0], Result[CTLenBytes + 1], 16);
end;

function AESGCMDecrypt(const CiphertextWithTag, Key, Nonce, AAD: RawByteString): RawByteString;
var
  Ctx: TAESContext;
  H, J0, CB, KS, GH, Tag, ComputedTag, EncTag, BlockBuf: TGcmBlock;
  CT: RawByteString;
  i, j, AADOff, CTOff, CTLenBytes: Integer;
  AADLen, CTLen: QWord;
  Diff: Byte;
begin
  if (Length(Key) <> 16) and (Length(Key) <> 24) and (Length(Key) <> 32) then
    raise ECryptoError.Create('AES-GCM: key harus 16/24/32 byte');
  if Length(Nonce) <> 12 then
    raise ECryptoError.Create('AES-GCM: nonce harus 12 byte');
  if Length(CiphertextWithTag) < 16 then
    raise ECryptoError.Create('AES-GCM: ciphertext terlalu pendek (butuh 16 byte tag)');

  // Split CT and Tag
  CTLenBytes := Length(CiphertextWithTag) - 16;
  SetLength(CT, CTLenBytes);
  if CTLenBytes > 0 then
    Move(CiphertextWithTag[1], CT[1], CTLenBytes);
  Move(CiphertextWithTag[CTLenBytes + 1], Tag[0], 16);

  AES_KeyExpansion(Ctx, @Key[1], Length(Key));

  // H = E(K, 0^128)
  FillChar(H, 16, 0);
  AES_EncryptBlock(Ctx, @H[0], @H[0]);

  // J0 = Nonce || 0x00000001
  Move(Nonce[1], J0[0], 12);
  J0[12] := 0; J0[13] := 0; J0[14] := 0; J0[15] := 1;

  // Compute GHASH tag from AAD and CT
  FillChar(GH, 16, 0);

  AADOff := 1;
  while AADOff <= Length(AAD) do
  begin
    FillChar(BlockBuf, 16, 0);
    for j := 0 to 15 do
      if AADOff + j <= Length(AAD) then
        BlockBuf[j] := Byte(AAD[AADOff + j]);
    GcmGHASH(GH, H, BlockBuf);
    Inc(AADOff, 16);
  end;

  CTOff := 1;
  while CTOff <= Length(CT) do
  begin
    FillChar(BlockBuf, 16, 0);
    for j := 0 to 15 do
      if CTOff + j <= Length(CT) then
        BlockBuf[j] := Byte(CT[CTOff + j]);
    GcmGHASH(GH, H, BlockBuf);
    Inc(CTOff, 16);
  end;

  AADLen := QWord(Length(AAD)) * 8;
  CTLen := QWord(Length(CT)) * 8;
  FillChar(BlockBuf, 16, 0);
  for j := 0 to 7 do
  begin
    BlockBuf[j] := Byte((AADLen shr (56 - j*8)) and $FF);
    BlockBuf[8 + j] := Byte((CTLen shr (56 - j*8)) and $FF);
  end;
  GcmGHASH(GH, H, BlockBuf);

  // Compute expected tag
  AES_EncryptBlock(Ctx, @J0[0], @EncTag[0]);
  for j := 0 to 15 do
    ComputedTag[j] := GH[j] xor EncTag[j];

  // Constant-time tag comparison
  Diff := 0;
  for j := 0 to 15 do
    Diff := Diff or (Tag[j] xor ComputedTag[j]);
  if Diff <> 0 then
    raise ECryptoError.Create('AES-GCM: tag tidak valid (authentication failed)');

  // Decrypt CT via GCTR (symmetric)
  Move(J0[0], CB[0], 16);
  SetLength(Result, CTLenBytes);
  i := 1;
  while i <= CTLenBytes do
  begin
    GcmInc32(CB);
    AES_EncryptBlock(Ctx, @CB[0], @KS[0]);
    for j := 0 to 15 do
      if i + j <= CTLenBytes then
        Result[i + j] := Char(Byte(CT[i + j]) xor KS[j]);
    Inc(i, 16);
  end;
end;

// ════════════════════════════════════════════════════════════════
//  ChaCha20 Core (RFC 8439)
// ════════════════════════════════════════════════════════════════

function Rotl32(X: Cardinal; N: Integer): Cardinal; inline;
begin
  Result := (X shl N) or (X shr (32 - N));
end;

function Load32LE(P: PByte): Cardinal; inline;
begin
  Result := Cardinal(P[0]) or (Cardinal(P[1]) shl 8) or
            (Cardinal(P[2]) shl 16) or (Cardinal(P[3]) shl 24);
end;

procedure Store32LE(P: PByte; V: Cardinal); inline;
begin
  P[0] := Byte(V and $FF);
  P[1] := Byte((V shr 8) and $FF);
  P[2] := Byte((V shr 16) and $FF);
  P[3] := Byte((V shr 24) and $FF);
end;

procedure ChaChaQR(var S: array of Cardinal; a, b, c, d: Integer); inline;
begin
  S[a] := S[a] + S[b]; S[d] := Rotl32(S[d] xor S[a], 16);
  S[c] := S[c] + S[d]; S[b] := Rotl32(S[b] xor S[c], 12);
  S[a] := S[a] + S[b]; S[d] := Rotl32(S[d] xor S[a], 8);
  S[c] := S[c] + S[d]; S[b] := Rotl32(S[b] xor S[c], 7);
end;

procedure ChaCha20BlockFunc(Key: PByte; Nonce: PByte; Counter: Cardinal;
                            Block: PByte);
var
  St, Init: array[0..15] of Cardinal;
  i, R: Integer;
begin
  St[0] := $61707865; St[1] := $3320646E; St[2] := $79622D32; St[3] := $6B206574;
  for i := 0 to 7 do
    St[4 + i] := Load32LE(Key + i*4);
  St[12] := Counter;
  for i := 0 to 2 do
    St[13 + i] := Load32LE(Nonce + i*4);

  Init := St;

  for R := 0 to 9 do
  begin
    ChaChaQR(St, 0, 4,  8, 12);
    ChaChaQR(St, 1, 5,  9, 13);
    ChaChaQR(St, 2, 6, 10, 14);
    ChaChaQR(St, 3, 7, 11, 15);
    ChaChaQR(St, 0, 5, 10, 15);
    ChaChaQR(St, 1, 6, 11, 12);
    ChaChaQR(St, 2, 7,  8, 13);
    ChaChaQR(St, 3, 4,  9, 14);
  end;

  for i := 0 to 15 do
    St[i] := St[i] + Init[i];

  for i := 0 to 15 do
    Store32LE(Block + i*4, St[i]);
end;

function ChaCha20Block(const Key, Nonce: RawByteString; Counter: Cardinal): RawByteString;
begin
  if Length(Key) <> 32 then
    raise ECryptoError.Create('ChaCha20: key harus 32 byte');
  if Length(Nonce) <> 12 then
    raise ECryptoError.Create('ChaCha20: nonce harus 12 byte');

  SetLength(Result, 64);
  ChaCha20BlockFunc(@Key[1], @Nonce[1], Counter, @Result[1]);
end;

// ════════════════════════════════════════════════════════════════
//  Poly1305 MAC (RFC 8439 §2.5) — 26-bit limb arithmetic
// ════════════════════════════════════════════════════════════════

procedure Poly1305Init(var Ctx: TPoly1305Ctx; Key: PByte);
var
  t0, t1, t2, t3: Cardinal;
begin
  t0 := Load32LE(Key + 0);
  t1 := Load32LE(Key + 4);
  t2 := Load32LE(Key + 8);
  t3 := Load32LE(Key + 12);

  { Donna's shifted approach — mask constants only valid for THIS method.
    Bug fix dari implementasi lama yang menggunakan overlapping loads
    (Load(K+3), Load(K+6), ...) dengan mask yang sama. }
  Ctx.R[0] := t0 and $3FFFFFF;
  Ctx.R[1] := ((t0 shr 26) or (t1 shl 6)) and $3FFFF03;
  Ctx.R[2] := ((t1 shr 20) or (t2 shl 12)) and $3FFC0FF;
  Ctx.R[3] := ((t2 shr 14) or (t3 shl 18)) and $3F03FFF;
  Ctx.R[4] := (t3 shr 8) and $00FFFFF;

  Move(Key[16], Ctx.Pad[0], 16);
  Ctx.H[0] := 0; Ctx.H[1] := 0; Ctx.H[2] := 0; Ctx.H[3] := 0; Ctx.H[4] := 0;
  Ctx.BufLen := 0;
end;

procedure Poly1305ProcessBlock(var Ctx: TPoly1305Ctx; Block: PByte; Hibit: Boolean);
var
  h0, h1, h2, h3, h4: Cardinal;
  r0, r1, r2, r3, r4: Cardinal;
  s1, s2, s3, s4: Cardinal;
  n0, n1, n2, n3, n4: Cardinal;
  d0, d1, d2, d3, d4: QWord;
  c: QWord;
  t: Cardinal;
begin
  h0 := Ctx.H[0]; h1 := Ctx.H[1]; h2 := Ctx.H[2]; h3 := Ctx.H[3]; h4 := Ctx.H[4];
  r0 := Ctx.R[0]; r1 := Ctx.R[1]; r2 := Ctx.R[2]; r3 := Ctx.R[3]; r4 := Ctx.R[4];
  s1 := r1 * 5; s2 := r2 * 5; s3 := r3 * 5; s4 := r4 * 5;

  // n = block as LE 128-bit
  t := Load32LE(Block + 0);
  n0 := t and $3FFFFFF;
  t := Load32LE(Block + 3);
  n1 := (t shr 2) and $3FFFFFF;
  t := Load32LE(Block + 6);
  n2 := (t shr 4) and $3FFFFFF;
  t := Load32LE(Block + 9);
  n3 := (t shr 6) and $3FFFFFF;
  t := Load32LE(Block + 12);
  n4 := (t shr 8);
  if Hibit then
    n4 := n4 or (Cardinal(1) shl 24);   // + 2^128 in limb 4

  h0 := h0 + n0; h1 := h1 + n1; h2 := h2 + n2; h3 := h3 + n3; h4 := h4 + n4;

  d0 := QWord(h0)*r0 + QWord(h1)*s4 + QWord(h2)*s3 + QWord(h3)*s2 + QWord(h4)*s1;
  d1 := QWord(h0)*r1 + QWord(h1)*r0 + QWord(h2)*s4 + QWord(h3)*s3 + QWord(h4)*s2;
  d2 := QWord(h0)*r2 + QWord(h1)*r1 + QWord(h2)*r0 + QWord(h3)*s4 + QWord(h4)*s3;
  d3 := QWord(h0)*r3 + QWord(h1)*r2 + QWord(h2)*r1 + QWord(h3)*r0 + QWord(h4)*s4;
  d4 := QWord(h0)*r4 + QWord(h1)*r3 + QWord(h2)*r2 + QWord(h3)*r1 + QWord(h4)*r0;

  c := d0 shr 26; h0 := Cardinal(d0 and $3FFFFFF);
  d1 := d1 + c; c := d1 shr 26; h1 := Cardinal(d1 and $3FFFFFF);
  d2 := d2 + c; c := d2 shr 26; h2 := Cardinal(d2 and $3FFFFFF);
  d3 := d3 + c; c := d3 shr 26; h3 := Cardinal(d3 and $3FFFFFF);
  d4 := d4 + c; c := d4 shr 26; h4 := Cardinal(d4 and $3FFFFFF);
  h0 := h0 + Cardinal(c) * 5; c := h0 shr 26; h0 := h0 and $3FFFFFF;
  h1 := h1 + Cardinal(c);

  Ctx.H[0] := h0; Ctx.H[1] := h1; Ctx.H[2] := h2; Ctx.H[3] := h3; Ctx.H[4] := h4;
end;

procedure Poly1305Update(var Ctx: TPoly1305Ctx; Data: PByte; Len: Integer);
var
  i, Take, Fill: Integer;
begin
  i := 0;
  while i < Len do
  begin
    Fill := 16 - Ctx.BufLen;
    Take := Len - i;
    if Take > Fill then Take := Fill;
    Move(Data[i], Ctx.Buf[Ctx.BufLen], Take);
    Inc(Ctx.BufLen, Take);
    Inc(i, Take);
    if Ctx.BufLen = 16 then
    begin
      Poly1305ProcessBlock(Ctx, @Ctx.Buf[0], True);
      Ctx.BufLen := 0;
    end;
  end;
end;

procedure Poly1305Final(var Ctx: TPoly1305Ctx; out Tag: array of Byte);
var
  h0, h1, h2, h3, h4: Cardinal;
  g0, g1, g2, g3, g4: Cardinal;
  c: Cardinal;
  mask: Cardinal;
  w0, w1, w2, w3: Cardinal;
  p0, p1, p2, p3: Cardinal;
  f, carry: QWord;
  Block: array[0..15] of Byte;
begin
  // Process pending partial block
  if Ctx.BufLen > 0 then
  begin
    FillChar(Block, 16, 0);
    Move(Ctx.Buf[0], Block[0], Ctx.BufLen);
    Block[Ctx.BufLen] := 1;
    Poly1305ProcessBlock(Ctx, @Block[0], False);
  end;

  h0 := Ctx.H[0]; h1 := Ctx.H[1]; h2 := Ctx.H[2]; h3 := Ctx.H[3]; h4 := Ctx.H[4];

  // Full carry chain
  c := h1 shr 26; h1 := h1 and $3FFFFFF;
  h2 := h2 + c; c := h2 shr 26; h2 := h2 and $3FFFFFF;
  h3 := h3 + c; c := h3 shr 26; h3 := h3 and $3FFFFFF;
  h4 := h4 + c; c := h4 shr 26; h4 := h4 and $3FFFFFF;
  h0 := h0 + c * 5; c := h0 shr 26; h0 := h0 and $3FFFFFF;
  h1 := h1 + c;

  // g = h - p (p = 2^130 - 5)
  g0 := h0 + 5; c := g0 shr 26; g0 := g0 and $3FFFFFF;
  g1 := h1 + c; c := g1 shr 26; g1 := g1 and $3FFFFFF;
  g2 := h2 + c; c := g2 shr 26; g2 := g2 and $3FFFFFF;
  g3 := h3 + c; c := g3 shr 26; g3 := g3 and $3FFFFFF;
  g4 := h4 + c - (Cardinal(1) shl 26);

  // Select h if h < p, else g
  mask := (g4 shr 31) - 1;
  g0 := g0 and mask; g1 := g1 and mask; g2 := g2 and mask; g3 := g3 and mask; g4 := g4 and mask;
  mask := not mask;
  h0 := (h0 and mask) or g0;
  h1 := (h1 and mask) or g1;
  h2 := (h2 and mask) or g2;
  h3 := (h3 and mask) or g3;
  h4 := (h4 and mask) or g4;

  // Pack 26-bit limbs into 4×32-bit LE words
  w0 := h0 or ((h1 and $3F) shl 26);
  w1 := (h1 shr 6) or ((h2 and $FFF) shl 20);
  w2 := (h2 shr 12) or ((h3 and $3FFFF) shl 14);
  w3 := (h3 shr 18) or (h4 shl 8);

  p0 := Load32LE(@Ctx.Pad[0]);
  p1 := Load32LE(@Ctx.Pad[4]);
  p2 := Load32LE(@Ctx.Pad[8]);
  p3 := Load32LE(@Ctx.Pad[12]);

  f := QWord(w0) + QWord(p0); w0 := Cardinal(f); carry := f shr 32;
  f := QWord(w1) + QWord(p1) + carry; w1 := Cardinal(f); carry := f shr 32;
  f := QWord(w2) + QWord(p2) + carry; w2 := Cardinal(f); carry := f shr 32;
  f := QWord(w3) + QWord(p3) + carry; w3 := Cardinal(f);

  Store32LE(@Tag[0], w0);
  Store32LE(@Tag[4], w1);
  Store32LE(@Tag[8], w2);
  Store32LE(@Tag[12], w3);
end;

function Poly1305Mac(const Key, Msg: RawByteString): RawByteString;
var
  Ctx: TPoly1305Ctx;
  Tag: array[0..15] of Byte;
begin
  if Length(Key) <> 32 then
    raise ECryptoError.Create('Poly1305: key harus 32 byte');
  Poly1305Init(Ctx, @Key[1]);
  if Length(Msg) > 0 then
    Poly1305Update(Ctx, @Msg[1], Length(Msg));
  Poly1305Final(Ctx, Tag);
  SetLength(Result, 16);
  Move(Tag[0], Result[1], 16);
end;

// ════════════════════════════════════════════════════════════════
//  ChaCha20-Poly1305 AEAD (RFC 8439 §2.8)
// ════════════════════════════════════════════════════════════════

procedure ChaCha20XORStream(Key: PByte; Nonce: PByte; StartCounter: Cardinal;
                            InData: PByte; OutData: PByte; Len: Integer);
var
  Counter: Cardinal;
  KS: array[0..63] of Byte;
  i, Offset, Take: Integer;
begin
  Counter := StartCounter;
  Offset := 0;
  while Offset < Len do
  begin
    ChaCha20BlockFunc(Key, Nonce, Counter, @KS[0]);
    Take := Len - Offset;
    if Take > 64 then Take := 64;
    for i := 0 to Take - 1 do
      OutData[Offset + i] := Byte(InData[Offset + i]) xor KS[i];
    Inc(Offset, Take);
    Inc(Counter);
  end;
end;

procedure GcmPolyPad16(var Ctx: TPoly1305Ctx; Len: Integer);
var
  PadLen: Integer;
  Zeros: array[0..15] of Byte;
begin
  PadLen := (16 - (Len mod 16)) mod 16;
  if PadLen > 0 then
  begin
    FillChar(Zeros, PadLen, 0);
    Poly1305Update(Ctx, @Zeros[0], PadLen);
  end;
end;

function ChaCha20Poly1305Encrypt(const Plaintext, Key, Nonce, AAD: RawByteString): RawByteString;
var
  OtkBlock, Tag: array[0..63] of Byte;
  Tag16: array[0..15] of Byte;
  Pctx: TPoly1305Ctx;
  CT: RawByteString;
  LenBuf: array[0..15] of Byte;
  i: Integer;
  AADLen, CTLen: QWord;
begin
  if Length(Key) <> 32 then
    raise ECryptoError.Create('ChaCha20-Poly1305: key harus 32 byte');
  if Length(Nonce) <> 12 then
    raise ECryptoError.Create('ChaCha20-Poly1305: nonce harus 12 byte');

  // OTK = ChaCha20(key, nonce, counter=0)[0..31]
  ChaCha20BlockFunc(@Key[1], @Nonce[1], 0, @OtkBlock[0]);
  Poly1305Init(Pctx, @OtkBlock[0]);

  // CT = ChaCha20(key, nonce, counter=1+) XOR PT
  SetLength(CT, Length(Plaintext));
  if Length(Plaintext) > 0 then
    ChaCha20XORStream(@Key[1], @Nonce[1], 1, @Plaintext[1], @CT[1], Length(Plaintext));

  // MAC input: AAD || pad16(AAD) || CT || pad16(CT) || LE64(aadLen) || LE64(ctLen)
  if Length(AAD) > 0 then
    Poly1305Update(Pctx, @AAD[1], Length(AAD));
  GcmPolyPad16(Pctx, Length(AAD));

  if Length(CT) > 0 then
    Poly1305Update(Pctx, @CT[1], Length(CT));
  GcmPolyPad16(Pctx, Length(CT));

  AADLen := QWord(Length(AAD));
  CTLen := QWord(Length(CT));
  for i := 0 to 7 do
    LenBuf[i] := Byte((AADLen shr (i*8)) and $FF);
  for i := 0 to 7 do
    LenBuf[8 + i] := Byte((CTLen shr (i*8)) and $FF);
  Poly1305Update(Pctx, @LenBuf[0], 16);

  Poly1305Final(Pctx, Tag16);

  SetLength(Result, Length(CT) + 16);
  if Length(CT) > 0 then
    Move(CT[1], Result[1], Length(CT));
  Move(Tag16[0], Result[Length(CT) + 1], 16);
end;

function ChaCha20Poly1305Decrypt(const CiphertextWithTag, Key, Nonce, AAD: RawByteString): RawByteString;
var
  OtkBlock: array[0..63] of Byte;
  Tag16, ExpTag: array[0..15] of Byte;
  Pctx: TPoly1305Ctx;
  CT: RawByteString;
  LenBuf: array[0..15] of Byte;
  i, CTLen: Integer;
  AADLen, CTLenQ: QWord;
  Diff: Byte;
begin
  if Length(Key) <> 32 then
    raise ECryptoError.Create('ChaCha20-Poly1305: key harus 32 byte');
  if Length(Nonce) <> 12 then
    raise ECryptoError.Create('ChaCha20-Poly1305: nonce harus 12 byte');
  if Length(CiphertextWithTag) < 16 then
    raise ECryptoError.Create('ChaCha20-Poly1305: ciphertext terlalu pendek');

  CTLen := Length(CiphertextWithTag) - 16;
  SetLength(CT, CTLen);
  if CTLen > 0 then
    Move(CiphertextWithTag[1], CT[1], CTLen);
  Move(CiphertextWithTag[CTLen + 1], Tag16[0], 16);

  ChaCha20BlockFunc(@Key[1], @Nonce[1], 0, @OtkBlock[0]);
  Poly1305Init(Pctx, @OtkBlock[0]);

  if Length(AAD) > 0 then
    Poly1305Update(Pctx, @AAD[1], Length(AAD));
  GcmPolyPad16(Pctx, Length(AAD));

  if CTLen > 0 then
    Poly1305Update(Pctx, @CT[1], CTLen);
  GcmPolyPad16(Pctx, CTLen);

  AADLen := QWord(Length(AAD));
  CTLenQ := QWord(CTLen);
  for i := 0 to 7 do
    LenBuf[i] := Byte((AADLen shr (i*8)) and $FF);
  for i := 0 to 7 do
    LenBuf[8 + i] := Byte((CTLenQ shr (i*8)) and $FF);
  Poly1305Update(Pctx, @LenBuf[0], 16);

  Poly1305Final(Pctx, ExpTag);

  Diff := 0;
  for i := 0 to 15 do
    Diff := Diff or (Tag16[i] xor ExpTag[i]);
  if Diff <> 0 then
    raise ECryptoError.Create('ChaCha20-Poly1305: tag tidak valid');

  SetLength(Result, CTLen);
  if CTLen > 0 then
    ChaCha20XORStream(@Key[1], @Nonce[1], 1, @CT[1], @Result[1], CTLen);
end;

// ─────────────────────── Natives ───────────────────────

function Native_CryptoChaCha20Poly1305Encrypt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  AAD, CT: RawByteString;
begin
  if (Args.Count < 3) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'crypto.chacha20Poly1305Encrypt(pt, key, nonce, [aad]) butuh 3-4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'crypto.chacha20Poly1305Encrypt: pt/key/nonce harus string');

  AAD := '';
  if Args.Count = 4 then
  begin
    if TValue(Args[3]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.chacha20Poly1305Encrypt: aad harus string');
    AAD := RawByteString(TValue(Args[3]).StrVal);
  end;

  try
    CT := ChaCha20Poly1305Encrypt(
            RawByteString(TValue(Args[0]).StrVal),
            RawByteString(TValue(Args[1]).StrVal),
            RawByteString(TValue(Args[2]).StrVal),
            AAD);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.chacha20Poly1305Encrypt: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(CT));
end;

function Native_CryptoChaCha20Poly1305Decrypt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  AAD, PT: RawByteString;
begin
  if (Args.Count < 3) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create(
      'crypto.chacha20Poly1305Decrypt(ct||tag, key, nonce, [aad]) butuh 3-4 argumen');
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) then
    raise EScriptRuntimeError.Create(
      'crypto.chacha20Poly1305Decrypt: ct/key/nonce harus string');

  AAD := '';
  if Args.Count = 4 then
  begin
    if TValue(Args[3]).DataType <> dtString then
      raise EScriptRuntimeError.Create('crypto.chacha20Poly1305Decrypt: aad harus string');
    AAD := RawByteString(TValue(Args[3]).StrVal);
  end;

  try
    PT := ChaCha20Poly1305Decrypt(
            RawByteString(TValue(Args[0]).StrVal),
            RawByteString(TValue(Args[1]).StrVal),
            RawByteString(TValue(Args[2]).StrVal),
            AAD);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.chacha20Poly1305Decrypt: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(PT));
end;

function Native_CryptoPoly1305(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Tag: RawByteString;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('crypto.poly1305(key, msg) butuh 2 argumen string');
  try
    Tag := Poly1305Mac(
             RawByteString(TValue(Args[0]).StrVal),
             RawByteString(TValue(Args[1]).StrVal));
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.poly1305: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(Tag));
end;

function Native_CryptoChaCha20Block(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Blk: RawByteString;
begin
  if (Args.Count <> 3) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('crypto.chacha20Block(key, nonce, counter) butuh 3 argumen');
  try
    Blk := ChaCha20Block(
             RawByteString(TValue(Args[0]).StrVal),
             RawByteString(TValue(Args[1]).StrVal),
             Cardinal(Trunc(TValue(Args[2]).NumVal)));
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('crypto.chacha20Block: ' + E.Message);
  end;
  Result := TValue.CreateStr(RawBytesToStr(Blk));
end;

procedure InitCryptoNatives(Env: TSymbolTable);
var
  CryptoDef : TTypeDefinition;
  CryptoInst : TInstanceValue;
  GEnvv: TSymbolTable;
begin
  GEnvv := Env;

  CryptoDef := TTypeDefinition.Create('CryptoLib', tkClass);
  CryptoDef.Methods.Add('sha256', TVMFunction.Create);
  CryptoDef.Methods.Add('sha256Bytes', TVMFunction.Create);
  CryptoDef.Methods.Add('hmacSha256', TVMFunction.Create);
  CryptoDef.Methods.Add('randomBytes', TVMFunction.Create);
  CryptoDef.Methods.Add('randomHex', TVMFunction.Create);
  CryptoDef.Methods.Add('constantTimeEqual', TVMFunction.Create);
  CryptoDef.Methods.Add('hexToBytes', TVMFunction.Create);
  CryptoDef.Methods.Add('aesEncrypt', TVMFunction.Create);
  CryptoDef.Methods.Add('aesDecrypt', TVMFunction.Create);
  CryptoDef.Methods.Add('aesGcmEncrypt', TVMFunction.Create);
  CryptoDef.Methods.Add('aesGcmDecrypt', TVMFunction.Create);  
  CryptoDef.Methods.Add('chacha20Poly1305Encrypt', TVMFunction.Create);
  CryptoDef.Methods.Add('chacha20Poly1305Decrypt', TVMFunction.Create);
  CryptoDef.Methods.Add('poly1305', TVMFunction.Create);
  CryptoDef.Methods.Add('chacha20Block', TVMFunction.Create);  
  CryptoDef.Methods.Add('pbkdf2Sha256', TVMFunction.Create);
  CryptoDef.Methods.Add('sha1Hex', TVMFunction.Create);
  CryptoDef.Methods.Add('base64Encode', TVMFunction.Create);
  CryptoDef.Methods.Add('base64Decode', TVMFunction.Create);  
  CryptoDef.Methods.Add('sha512', TVMFunction.Create);
  CryptoDef.Methods.Add('sha512Bytes', TVMFunction.Create);
  CryptoDef.Methods.Add('sha3_512', TVMFunction.Create);
  CryptoDef.Methods.Add('sha3_512Bytes', TVMFunction.Create);  
  CryptoDef.Methods.Add('blake2b', TVMFunction.Create);
  CryptoDef.Methods.Add('blake2bBytes', TVMFunction.Create);
  CryptoDef.Methods.Add('argon2id', TVMFunction.Create);

  CryptoInst := TInstanceValue.Create(CryptoDef);
  CryptoInst.Members.DefineVar('sha256', TValue.CreateNative(@Native_CryptoSHA256));
  CryptoInst.Members.DefineVar('sha256Bytes', TValue.CreateNative(@Native_CryptoSHA256Bytes));
  CryptoInst.Members.DefineVar('hmacSha256', TValue.CreateNative(@Native_CryptoHmacSHA256));
  CryptoInst.Members.DefineVar('randomBytes', TValue.CreateNative(@Native_CryptoRandomBytes));
  CryptoInst.Members.DefineVar('randomHex', TValue.CreateNative(@Native_CryptoRandomHex));
  CryptoInst.Members.DefineVar('constantTimeEqual', TValue.CreateNative(@Native_CryptoConstantTimeEqual));
  CryptoInst.Members.DefineVar('hexToBytes', TValue.CreateNative(@Native_CryptoHexToBytes));
  CryptoInst.Members.DefineVar('aesEncrypt', TValue.CreateNative(@Native_CryptoAESEncrypt));
  CryptoInst.Members.DefineVar('aesDecrypt', TValue.CreateNative(@Native_CryptoAESDecrypt));
  CryptoInst.Members.DefineVar('aesGcmEncrypt', TValue.CreateNative(@Native_CryptoAESGCMEncrypt));
  CryptoInst.Members.DefineVar('aesGcmDecrypt', TValue.CreateNative(@Native_CryptoAESGCMDecrypt));  
  CryptoInst.Members.DefineVar('chacha20Poly1305Encrypt', TValue.CreateNative(@Native_CryptoChaCha20Poly1305Encrypt));
  CryptoInst.Members.DefineVar('chacha20Poly1305Decrypt', TValue.CreateNative(@Native_CryptoChaCha20Poly1305Decrypt));
  CryptoInst.Members.DefineVar('poly1305', TValue.CreateNative(@Native_CryptoPoly1305));
  CryptoInst.Members.DefineVar('chacha20Block', TValue.CreateNative(@Native_CryptoChaCha20Block));  
  CryptoInst.Members.DefineVar('pbkdf2Sha256', TValue.CreateNative(@Native_CryptoPBKDF2));
  CryptoInst.Members.DefineVar('sha1Hex', TValue.CreateNative(@Native_CryptoSHA1Hex));
  CryptoInst.Members.DefineVar('base64Encode', TValue.CreateNative(@Native_CryptoB64Encode));
  CryptoInst.Members.DefineVar('base64Decode', TValue.CreateNative(@Native_CryptoB64Decode));
  CryptoInst.Members.DefineVar('sha512', TValue.CreateNative(@Native_CryptoSHA512));
  CryptoInst.Members.DefineVar('sha512Bytes', TValue.CreateNative(@Native_CryptoSHA512Bytes));
  CryptoInst.Members.DefineVar('sha3_512', TValue.CreateNative(@Native_CryptoSHA3_512));
  CryptoInst.Members.DefineVar('sha3_512Bytes', TValue.CreateNative(@Native_CryptoSHA3_512Bytes));  
  CryptoInst.Members.DefineVar('blake2b', TValue.CreateNative(@Native_CryptoBLAKE2b));
  CryptoInst.Members.DefineVar('blake2bBytes', TValue.CreateNative(@Native_CryptoBLAKE2bBytes));
  CryptoInst.Members.DefineVar('argon2id', TValue.CreateNative(@Native_CryptoArgon2id));  

  GEnvv.DefineVar('crypto', TValue.CreateObj(CryptoInst));
end;

initialization
  pascak_engine.RegisterCrypto2Natives := @InitCryptoNatives;
finalization

end.