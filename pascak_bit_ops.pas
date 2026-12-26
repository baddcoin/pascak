unit pascak_bit_ops;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, Classes, Contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_engine_constants;

{ Registrasi bit-ops natives (bitAnd, bitOr, shl, shr, toHex, toBin,
  ord, byteLen, chr, dll) ke environment engine. Di-wire via
  initialization di bawah. }
procedure InitBitOpsNatives(Env: TSymbolTable);

implementation

{ ═══════════════════════════════════════════════════════════════
  Helper
  ═══════════════════════════════════════════════════════════════ }

procedure GetTwoBitwiseArgs(Args: TObjectList; const FuncName: string;
  out Val1, Val2: Int64);
var
  d1, d2: Double;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create(
      'Bitwise Error: "' + FuncName + '" membutuhkan tepat 2 argumen numerik.');

  d1 := TValue(Args[0]).NumVal;
  d2 := TValue(Args[1]).NumVal;

  if (d1 < MIN_INT64_DBL) or (d1 > MAX_INT64_DBL) or
     (d2 < MIN_INT64_DBL) or (d2 > MAX_INT64_DBL) then
    raise EScriptRuntimeError.Create(
      'Math Error: Nilai numerik melampaui batas aman konversi bitwise (Int64).');

  Val1 := System.Trunc(d1);
  Val2 := System.Trunc(d2);
end;

{ ═══════════════════════════════════════════════════════════════
  Bitwise Operations
  ═══════════════════════════════════════════════════════════════ }

function Native_BitAnd(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitAnd', v1, v2);
  Result := TValue.CreateNum(v1 and v2);
end;

function Native_BitOr(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitOr', v1, v2);
  Result := TValue.CreateNum(v1 or v2);
end;

function Native_BitXor(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitXor', v1, v2);
  Result := TValue.CreateNum(v1 xor v2);
end;

function Native_BitNot(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  d1: Double;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create(
      'Bitwise Error: "bitNot" membutuhkan tepat 1 argumen numerik.');

  d1 := TValue(Args[0]).NumVal;

  if (d1 < MIN_INT64_DBL) or (d1 > MAX_INT64_DBL) then
    raise EScriptRuntimeError.Create(
      'Math Error: Nilai numerik melampaui batas aman konversi bitwise (Int64).');

  Result := TValue.CreateNum(not System.Trunc(d1));
end;

function Native_Shl(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'shl', v1, v2);
  if (v2 < 0) or (v2 > 63) then
    raise EScriptRuntimeError.Create(
      'Bitwise Error: Argumen shift (shl) harus antara 0 hingga 63.');
  Result := TValue.CreateNum(v1 shl v2);
end;

function Native_Shr(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'shr', v1, v2);
  if (v2 < 0) or (v2 > 63) then
    raise EScriptRuntimeError.Create(
      'Bitwise Error: Argumen shift (shr) harus antara 0 hingga 63.');
  Result := TValue.CreateNum(v1 shr v2);
end;

function Native_BitGet(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitGet', v1, v2);
  Result := TValue.CreateNum((v1 shr v2) and 1);
end;

function Native_BitSet(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitSet', v1, v2);
  Result := TValue.CreateNum(v1 or (Int64(1) shl v2));
end;

function Native_BitClear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitClear', v1, v2);
  Result := TValue.CreateNum(v1 and not (Int64(1) shl v2));
end;

function Native_BitToggle(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitToggle', v1, v2);
  Result := TValue.CreateNum(v1 xor (Int64(1) shl v2));
end;

{ ═══════════════════════════════════════════════════════════════
  Number → String conversion (hex/binary)
  ═══════════════════════════════════════════════════════════════ }

function Native_ToHex(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Num: Int64;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create(
      'toHex(number) membutuhkan 1 argumen numerik.');

  Num := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateStr(IntToHex(Num, 2));
end;

function Native_ToBin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Num: Int64;
  UNum: UInt64;
  Res: string;
  IsNeg: Boolean;
  Len: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create(
      'toBin(number) membutuhkan tepat 1 argumen numerik.');

  if (TValue(Args[0]).NumVal < MIN_INT64_DBL) or (TValue(Args[0]).NumVal > MAX_INT64_DBL) then
    raise EScriptRuntimeError.Create('Nilai melampaui batas konversi biner.');

  Num := System.Trunc(TValue(Args[0]).NumVal);
  if Num = 0 then Exit(TValue.CreateStr('0'));

  IsNeg := Num < 0;
  if IsNeg then
  begin
    if Num = Low(Int64) then
      UNum := UInt64(High(Int64)) + 1
    else
      UNum := UInt64(-Num);
  end else
    UNum := UInt64(Num);

  SetLength(Res, 64);
  Len := 64;
  while UNum > 0 do
  begin
    if (UNum and 1) = 1 then Res[Len] := '1' else Res[Len] := '0';
    UNum := UNum shr 1;
    Dec(Len);
  end;
  Res := Copy(Res, Len + 1, 64 - Len);
  if IsNeg then Res := '-' + Res;

  Result := TValue.CreateStr(Res);
end;

{ ═══════════════════════════════════════════════════════════════
  Byte operations (ord, byteLen, chr)
  ═══════════════════════════════════════════════════════════════ }

function Native_Ord(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var S: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'ord(string) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;

  S := TValue(Args[0]).StrVal;
  if Length(S) = 0 then Exit(TValue.CreateNum(0));

  Result := TValue.CreateNum(Ord(S[1]));
end;

function Native_ByteLen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'byteLen(string) membutuhkan 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;

  Result := TValue.CreateNum(Length(TValue(Args[0]).StrVal));
end;

function Native_Chr(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  N: Integer;
  C: Char;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'chr(n) membutuhkan 1 argumen numerik',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  N := Trunc(TValue(Args[0]).NumVal) and $FF;
  C := Char(N);
  Result := TValue.CreateStr(C);
end;

{ ═══════════════════════════════════════════════════════════════
  Registration
  ═══════════════════════════════════════════════════════════════ }

procedure InitBitOpsNatives(Env: TSymbolTable);
begin
  Env.DefineVar('bitAnd',    TValue.CreateNative(@Native_BitAnd),    true);
  Env.DefineVar('bitOr',     TValue.CreateNative(@Native_BitOr),     true);
  Env.DefineVar('bitXor',    TValue.CreateNative(@Native_BitXor),    true);
  Env.DefineVar('bitNot',    TValue.CreateNative(@Native_BitNot),    true);
  Env.DefineVar('shl',       TValue.CreateNative(@Native_Shl),       true);
  Env.DefineVar('shr',       TValue.CreateNative(@Native_Shr),       true);
  Env.DefineVar('bitGet',    TValue.CreateNative(@Native_BitGet),    true);
  Env.DefineVar('bitSet',    TValue.CreateNative(@Native_BitSet),    true);
  Env.DefineVar('bitClear',  TValue.CreateNative(@Native_BitClear),  true);
  Env.DefineVar('bitToggle', TValue.CreateNative(@Native_BitToggle), true);
  Env.DefineVar('toHex',     TValue.CreateNative(@Native_ToHex),     true);
  Env.DefineVar('toBin',     TValue.CreateNative(@Native_ToBin),     true);
  Env.DefineVar('ord',       TValue.CreateNative(@Native_Ord),       true);
  Env.DefineVar('byteLen',   TValue.CreateNative(@Native_ByteLen),   true);
  Env.DefineVar('chr',       TValue.CreateNative(@Native_Chr),       true);
end;

initialization
  pascak_engine.RegisterBitOpsNatives := @InitBitOpsNatives;

finalization

end.