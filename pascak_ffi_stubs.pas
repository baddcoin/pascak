unit pascak_ffi_stubs;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types;

type
  TFFIStub = function(RawPtr: Pointer; A: TValueArray): TValue;

{ Lookup stub by signature string (e.g. 'ii->i', 's->i'). Returns nil if not implemented. }
function LookupFFIStub(const Sig: string): TFFIStub;

implementation

function FFIStub_ii_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a, b: Int64): Int64; cdecl;
var
  F: TFunc;
begin
  if Length(A) < 2 then
    raise EScriptRuntimeError.Create('FFI: ii->i butuh 2 argumen');

  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), Trunc(A[1].NumVal)));
end;

function FFIStub_ff_f(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a, b: Double): Double; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal, A[1].NumVal));
end;

function FFIStub_iii_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a, b, c: Int64): Int64; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), Trunc(A[1].NumVal), Trunc(A[2].NumVal)));
end;

function FFIStub_if_f(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a: Int64; b: Double): Double; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), A[1].NumVal));
end;

function FFIStub_fi_f(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a: Double; b: Int64): Double; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal, Trunc(A[1].NumVal)));
end;

function FFIStub_i_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a: Int64): Int64; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal)));
end;

function FFIStub_f_f(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a: Double): Double; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal));
end;

function FFIStub_s_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a: PAnsiChar): Int64; cdecl;
var
  F: TFunc;
  SA: AnsiString;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SA)));
end;

function FFIStub_ss_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a, b: PAnsiChar): Int64; cdecl;
var
  F: TFunc;
  SA, SB: AnsiString;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  SB := AnsiString(A[1].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SA), PAnsiChar(SB)));
end;

function FFIStub_v_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(): Int64; cdecl;
var
  F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F());
end;

function FFIStub_i_v(RawPtr: Pointer; A: TValueArray): TValue;
type
  TProc = procedure(a: Int64); cdecl;
var
  P: TProc;
begin
  P := TProc(RawPtr);
  P(Trunc(A[0].NumVal));
  Result := TValue.CreateNull;
end;


{ ====================================================================
  F-2b: Expanded FFI stubs
  
  Konvensi: 'i'=Int64, 'f'=Double, 's'=PAnsiChar, 'p'=Pointer,
            'I'=NativeUInt(size_t), 'v'=void return
  
  Semua fungsi di-call cdecl. String args diterima sebagai AnsiString
  lokal agar lifetime valid selama call. Return string di-copy ke
  string FPC sebelum scope keluar.
  ==================================================================== }

// ─── Memory management ───

function FFIStub_I_p(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(sz: NativeUInt): Pointer; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreatePtr(F(NativeUInt(Trunc(A[0].NumVal))));
end;

function FFIStub_p_v(RawPtr: Pointer; A: TValueArray): TValue;
type TProc = procedure(p: Pointer); cdecl;
var P: TProc;
begin
  P := TProc(RawPtr);
  P(A[0].PtrVal);
  Result := TValue.CreateNull;
end;

function FFIStub_pI_p(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(p: Pointer; sz: NativeUInt): Pointer; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreatePtr(F(A[0].PtrVal, NativeUInt(Trunc(A[1].NumVal))));
end;

function FFIStub_pIp_p(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(dst, src: Pointer; n: NativeUInt): Pointer; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreatePtr(F(A[0].PtrVal, A[1].PtrVal,
                               NativeUInt(Trunc(A[2].NumVal))));
end;
{
function FFIStub_pIp_v(RawPtr: Pointer; A: TValueArray): TValue;
type TProc = procedure(dst, src: Pointer; n: NativeUInt); cdecl;
var P: TProc;
begin
  P := TProc(RawPtr);
  P(A[0].PtrVal, A[1].PtrVal, NativeUInt(Trunc(A[2].NumVal)));
  Result := TValue.CreateNull;
end;}

// ─── String libc ───

function FFIStub_p_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(p: Pointer): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].PtrVal));
end;

function FFIStub_sss_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b: PAnsiChar; n: NativeUInt): Int64; cdecl;
var F: TFunc; SA, SB: AnsiString;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  SB := AnsiString(A[1].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SA), PAnsiChar(SB),
                               NativeUInt(Trunc(A[2].NumVal))));
end;

function FFIStub_ss_s(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b: PAnsiChar): PAnsiChar; cdecl;
var F: TFunc; SA, SB: AnsiString; R: PAnsiChar;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  SB := AnsiString(A[1].StrVal);
  R := F(PAnsiChar(SA), PAnsiChar(SB));
  if R = nil then Result := TValue.CreateNull
  else Result := TValue.CreateStr(string(AnsiString(R)));
end;

function FFIStub_sc_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(s: PAnsiChar; c: Integer): PAnsiChar; cdecl;
var F: TFunc; SA: AnsiString; R: PAnsiChar;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  R := F(PAnsiChar(SA), Integer(Trunc(A[1].NumVal)));
  if R = nil then Result := TValue.CreateNull
  else Result := TValue.CreateStr(string(AnsiString(R)));
end;

// ─── File I/O ───

function FFIStub_si_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(path: PAnsiChar; flags: Integer): Integer; cdecl;
var F: TFunc; SA: AnsiString;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SA), Integer(Trunc(A[1].NumVal))));
end;

function FFIStub_siI_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(path: PAnsiChar; flags: Integer; mode: NativeUInt): Integer; cdecl;
var F: TFunc; SA: AnsiString;
begin
  F := TFunc(RawPtr);
  SA := AnsiString(A[0].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SA), Integer(Trunc(A[1].NumVal)),
                               NativeUInt(Trunc(A[2].NumVal))));
end;

function FFIStub_iip_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a, b: Int64; p: Pointer): Int64; cdecl;
var
  F: TFunc;
begin
  if Length(A) < 3 then
    raise EScriptRuntimeError.Create('FFI: iip->i butuh 3 argumen');
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), Trunc(A[1].NumVal),
                               A[2].PtrVal));
end;

function FFIStub_ipI_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(fd: Integer; buf: Pointer; n: NativeUInt): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Integer(Trunc(A[0].NumVal)), A[1].PtrVal,
                               NativeUInt(Trunc(A[2].NumVal))));
end;

// ─── Pointer tricks ───

function FFIStub_p_p(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(p: Pointer): Pointer; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreatePtr(F(A[0].PtrVal));
end;
{
function FFIStub_i_p(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(n: Int64): Pointer; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreatePtr(F(Trunc(A[0].NumVal)));
end;
}
function FFIStub_ip_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(n: Int64; p: Pointer): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), A[1].PtrVal));
end;

function FFIStub_pp_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b: Pointer): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].PtrVal, A[1].PtrVal));
end;

function FFIStub_p_s(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(p: Pointer): PAnsiChar; cdecl;
var F: TFunc; R: PAnsiChar;
begin
  F := TFunc(RawPtr);
  R := F(A[0].PtrVal);
  if R = nil then Result := TValue.CreateNull
  else Result := TValue.CreateStr(string(AnsiString(R)));
end;

// ─── Multi-float ───

function FFIStub_fff_f(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b, c: Double): Double; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal, A[1].NumVal, A[2].NumVal));
end;

function FFIStub_ffff_f(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b, c, d: Double): Double; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal, A[1].NumVal, A[2].NumVal, A[3].NumVal));
end;

function FFIStub_ffp_f(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(a, b: Double; p: Pointer): Double; cdecl;
var
  F: TFunc;
begin
  if Length(A) < 3 then
    raise EScriptRuntimeError.Create('FFI: ffp->f butuh 3 argumen');
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal, A[1].NumVal, A[2].PtrVal));
end;

function FFIStub_pip_v(RawPtr: Pointer; A: TValueArray): TValue;
type
  TProc = procedure(arr: Pointer; n: Int64; cb: Pointer); cdecl;
var
  P: TProc;
begin
  if Length(A) < 3 then
    raise EScriptRuntimeError.Create('FFI: pip->v butuh 3 argumen');
  P := TProc(RawPtr);
  P(A[0].PtrVal, Trunc(A[1].NumVal), A[2].PtrVal);
  Result := TValue.CreateNull;
end;

function FFIStub_pIp_i(RawPtr: Pointer; A: TValueArray): TValue;
type
  TFunc = function(arr: Pointer; n: NativeUInt; cb: Pointer): Int64; cdecl;
var
  F: TFunc;
begin
  if Length(A) < 3 then
    raise EScriptRuntimeError.Create('FFI: pIp->i butuh 3 argumen');
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(
    F(A[0].PtrVal, NativeUInt(Trunc(A[1].NumVal)), A[2].PtrVal));
end;

// ─── Multi-int ───

function FFIStub_iiii_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b, c, d: Int64): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), Trunc(A[1].NumVal),
                               Trunc(A[2].NumVal), Trunc(A[3].NumVal)));
end;

function FFIStub_iiiii_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b, c, d, e: Int64): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), Trunc(A[1].NumVal),
                               Trunc(A[2].NumVal), Trunc(A[3].NumVal),
                               Trunc(A[4].NumVal)));
end;

function FFIStub_iiiiii_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a, b, c, d, e, f: Int64): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal), Trunc(A[1].NumVal),
      Trunc(A[2].NumVal), Trunc(A[3].NumVal),
      Trunc(A[4].NumVal), Trunc(A[5].NumVal)));
end;

// ─── Mixed misc ───

function FFIStub_i_f(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a: Int64): Double; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(Trunc(A[0].NumVal)));
end;

function FFIStub_f_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(a: Double): Int64; cdecl;
var F: TFunc;
begin
  F := TFunc(RawPtr);
  Result := TValue.CreateNum(F(A[0].NumVal));
end;

function FFIStub_v_v(RawPtr: Pointer; A: TValueArray): TValue;
type TProc = procedure(); cdecl;
var P: TProc;
begin
  P := TProc(RawPtr);
  P();
  Result := TValue.CreateNull;
end;

// ─── Variadic prefix ───

function FFIStub_spp_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(fmt: PAnsiChar; a, b: Pointer): Integer; cdecl;
var F: TFunc; SF: AnsiString;
begin
  F := TFunc(RawPtr);
  SF := AnsiString(A[0].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SF), A[1].PtrVal, A[2].PtrVal));
end;

function FFIStub_sp_i(RawPtr: Pointer; A: TValueArray): TValue;
type TFunc = function(fmt: PAnsiChar; a: Pointer): Integer; cdecl;
var F: TFunc; SF: AnsiString;
begin
  F := TFunc(RawPtr);
  SF := AnsiString(A[0].StrVal);
  Result := TValue.CreateNum(F(PAnsiChar(SF), A[1].PtrVal));
end;

function LookupFFIStub(const Sig: string): TFFIStub;
var
  NSig: string;
begin
  NSig := StringReplace(Sig, 'C', 'p', [rfReplaceAll]);

  Result := nil;
  
  // ─── Existing (F-1) ───
  if      NSig = 'ii->i'     then Result := @FFIStub_ii_i
  else if NSig = 'ff->f'     then Result := @FFIStub_ff_f
  else if NSig = 'iii->i'    then Result := @FFIStub_iii_i
  else if NSig = 'if->f'     then Result := @FFIStub_if_f
  else if NSig = 'fi->f'     then Result := @FFIStub_fi_f
  else if NSig = 'i->i'      then Result := @FFIStub_i_i
  else if NSig = 'f->f'      then Result := @FFIStub_f_f
  else if NSig = 's->i'      then Result := @FFIStub_s_i
  else if NSig = 'ss->i'     then Result := @FFIStub_ss_i
  else if NSig = '->i'       then Result := @FFIStub_v_i
  else if NSig = 'i->v'      then Result := @FFIStub_i_v
  
  // ─── F-2b: Memory ───
  else if NSig = 'I->p'      then Result := @FFIStub_I_p
  else if NSig = 'p->v'      then Result := @FFIStub_p_v
  else if NSig = 'pI->p'     then Result := @FFIStub_pI_p
  else if NSig = 'pIp->p'    then Result := @FFIStub_pIp_p
  else if NSig = 'pIp->v'    then Result := @FFIStub_pIp_v
  
  // ─── F-2b: String ───
  else if NSig = 'p->i'      then Result := @FFIStub_p_i
  else if NSig = 'sss->i'    then Result := @FFIStub_sss_i
  else if NSig = 'ss->s'     then Result := @FFIStub_ss_s
  else if NSig = 'sc->i'     then Result := @FFIStub_sc_i
  
  // ─── F-2b: File I/O ───
  else if NSig = 'si->i'     then Result := @FFIStub_si_i
  else if NSig = 'siI->i'    then Result := @FFIStub_siI_i
  else if NSig = 'iIp->i'    then Result := @FFIStub_iIp_i
  else if NSig = 'ipI->i'    then Result := @FFIStub_ipI_i
  
  // ─── F-2b: Pointers ───
  else if NSig = 'p->p'      then Result := @FFIStub_p_p
  else if NSig = 'i->p'      then Result := @FFIStub_i_p
  else if NSig = 'ip->i'     then Result := @FFIStub_ip_i
  else if NSig = 'pp->i'     then Result := @FFIStub_pp_i
  else if NSig = 'p->s'      then Result := @FFIStub_p_s
  
  // ─── F-2b: Multi-float ───
  else if NSig = 'fff->f'    then Result := @FFIStub_fff_f
  else if NSig = 'ffff->f'   then Result := @FFIStub_ffff_f
  
  // ─── F-2b: Multi-int ───
  else if NSig = 'iiii->i'   then Result := @FFIStub_iiii_i
  else if NSig = 'iiiii->i'  then Result := @FFIStub_iiiii_i
  else if NSig = 'iiiiii->i' then Result := @FFIStub_iiiiii_i
  
  // ─── F-2b: Misc ───
  else if NSig = 'i->f'      then Result := @FFIStub_i_f
  else if NSig = 'f->i'      then Result := @FFIStub_f_i
  else if NSig = '->v'       then Result := @FFIStub_v_v
  
  // ─── F-2b: Variadic prefix ───
  else if NSig = 'sp->i'     then Result := @FFIStub_sp_i
  else if NSig = 'spp->i'    then Result := @FFIStub_spp_i
  
  // B-2: qsort-style signatures
  else if NSig = 'pip->v'    then Result := @FFIStub_pip_v
  else if NSig = 'pIp->i'    then Result := @FFIStub_pIp_i 

  // ✅ F-3a-3: callback dispatch (pointer di posisi terakhir = cb)
  else if NSig = 'iip->i'    then Result := @FFIStub_iip_i
  else if NSig = 'ffp->f'    then Result := @FFIStub_ffp_f;  
end;

end.