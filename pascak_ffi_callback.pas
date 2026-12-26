unit pascak_ffi_callback;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, 
  dynlibs, fgl, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_runtime_globals,
  pascak_vm_instruction_types,
  pascak_ffi_types;

type
  TCallbackContext = class
  public
    CifPtr: Pointer;
    ClosurePtr: Pointer;
    CodePtr: Pointer;
    VMFunc: TValue;
    Sig: string;
    ArgCount: Integer;
    RetType: Pffi_type;
    ArgTypes: array of Pffi_type;
    RetKind: TFFIRetType;
    ArgKinds: TFFIArgTypeArray;
    OwnerContext: TEngineContext;
    StringBuf: Pointer;
    StringBufSize: Integer;
    InvokeCount: Int64;
    destructor Destroy; override;
  end;

  TCallbackMap = specialize TFPGMap<PtrUInt, TCallbackContext>;

var
  { libffi loader state }
  GLibFFI: TLibHandle = NilHandle;
  GFFIAvailable: Boolean = False;
  GFFILock: TCriticalSection = nil;
  
  fp_ffi_prep_cif: Tffi_prep_cif = nil;
  fp_ffi_call: Tffi_call = nil;
  fp_ffi_prep_closure_loc: Tffi_prep_closure_loc = nil;
  fp_ffi_closure_alloc: Tffi_closure_alloc = nil;
  fp_ffi_closure_free: Tffi_closure_free = nil;
  
  GFFITypeVoid: Pffi_type = nil;
  GFFITypeUint8: Pffi_type = nil;
  GFFITypeSint8: Pffi_type = nil;
  GFFITypeUint16: Pffi_type = nil;
  GFFITypeSint16: Pffi_type = nil;
  GFFITypeUint32: Pffi_type = nil;
  GFFITypeSint32: Pffi_type = nil;
  GFFITypeUint64: Pffi_type = nil;
  GFFITypeSint64: Pffi_type = nil;
  GFFITypeFloat: Pffi_type = nil;
  GFFITypeDouble: Pffi_type = nil;
  GFFITypePointer: Pffi_type = nil;
  GFFIDetectedABI: Integer = -1;
  
  GCallbackRegistry: TCallbackMap = nil;
  GCallbackLock: TCriticalSection = nil;

function InitLibFFI: Boolean;
function DetectFFIABI: Integer;
function FFIArgTypeToPffiType(AT: TFFIArgType): Pffi_type;
function FFIRetTypeToPffiType(RT: TFFIRetType): Pffi_type;
function ParseFFISignature(const Sig: string;
  out ArgTypes: TFFIArgTypeArray;
  out RetType: TFFIRetType;
  out ArgCount: Integer): Boolean;
function PAnsiCharToVMStr(P: PAnsiChar): string; inline;

{ Hook — called from engine initNativeCode to register dll.* callback natives }
procedure InitFFICallbackNatives(DLLInst: TInstanceValue);

{ Shutdown — called from runScript finally (optional, for cleanup) }
procedure ShutdownFFICallback;

implementation

destructor TCallbackContext.Destroy;
begin
  if Assigned(ClosurePtr) and Assigned(fp_ffi_closure_free) then
  begin
    try fp_ffi_closure_free(ClosurePtr); except end;
    ClosurePtr := nil;
    CodePtr := nil;
  end;
  
  if Assigned(CifPtr) then
  begin
    FreeMem(CifPtr);
    CifPtr := nil;
  end;
  
  // ✅ F-3a-4: free string buffer
  if Assigned(StringBuf) then
  begin
    FreeMem(StringBuf);
    StringBuf := nil;
    StringBufSize := 0;
  end;
  
  SetLength(ArgTypes, 0);
  SetLength(ArgKinds, 0);
  
  if Assigned(VMFunc) then
  begin
    VMFunc.Free;
    VMFunc := nil;
  end;
  
  if Assigned(OwnerContext) then
  begin
    OwnerContext.Release;
    OwnerContext := nil;
  end;
  
  inherited;
end;

function CtxEnsureStringBuf(Ctx: TCallbackContext; const S: string): Pointer;
var
  Needed: Integer;
begin
  Needed := Length(S) + 1;   // + null terminator
  if Needed < 16 then Needed := 16;   // minimum alloc
  
  if (Ctx.StringBuf = nil) or (Ctx.StringBufSize < Needed) then
  begin
    if Assigned(Ctx.StringBuf) then
      FreeMem(Ctx.StringBuf);
    GetMem(Ctx.StringBuf, Needed);
    Ctx.StringBufSize := Needed;
  end;
  
  if Length(S) > 0 then
    Move(S[1], Ctx.StringBuf^, Length(S));
  PByte(PByte(Ctx.StringBuf) + Length(S))^ := 0;
  
  Result := Ctx.StringBuf;
end;

function InitLibFFI: Boolean;
const
  LIBS: array[0..7] of string = (
    'libffi.so.8',    // Termux modern / Ubuntu 22+
    'libffi.so.7',    // Ubuntu 20
    'libffi.so.6',    // Ubuntu 18
    'libffi.so',      // dev symlink
    '/data/data/com.termux/files/usr/lib/libffi.so',
    '/usr/lib/x86_64-linux-gnu/libffi.so.8',
    '/usr/lib/aarch64-linux-gnu/libffi.so.8',
    '/usr/lib/libffi.so.8'
  );
var
  i: Integer;
  H: TLibHandle;
begin
  if not Assigned(GFFILock) then
  begin
    GFFILock := TCriticalSection.Create;
  end;
  
  GFFILock.Acquire;
  try
    if GFFIAvailable then Exit(True);
    if GLibFFI <> NilHandle then Exit(False);   // sudah dicoba, gagal
    
    H := NilHandle;
    for i := Low(LIBS) to High(LIBS) do
    begin
      H := LoadLibrary(LIBS[i]);
      if H <> NilHandle then Break;
    end;
    
    if H = NilHandle then
    begin
      GLibFFI := NilHandle;
      GFFIAvailable := False;
      Exit(False);
    end;
    
    // Bind function pointers
    Pointer(fp_ffi_prep_cif) := GetProcAddress(H, 'ffi_prep_cif');
    Pointer(fp_ffi_call) := GetProcAddress(H, 'ffi_call');
    Pointer(fp_ffi_prep_closure_loc) := GetProcAddress(H, 'ffi_prep_closure_loc');
    Pointer(fp_ffi_closure_alloc) := GetProcAddress(H, 'ffi_closure_alloc');
    Pointer(fp_ffi_closure_free) := GetProcAddress(H, 'ffi_closure_free');
    
    // Bind data symbols (ffi_type_* — address of descriptor)
    GFFITypeVoid    := GetProcAddress(H, 'ffi_type_void');
    GFFITypeUint8   := GetProcAddress(H, 'ffi_type_uint8');
    GFFITypeSint8   := GetProcAddress(H, 'ffi_type_sint8');
    GFFITypeUint16  := GetProcAddress(H, 'ffi_type_uint16');
    GFFITypeSint16  := GetProcAddress(H, 'ffi_type_sint16');
    GFFITypeUint32  := GetProcAddress(H, 'ffi_type_uint32');
    GFFITypeSint32  := GetProcAddress(H, 'ffi_type_sint32');
    GFFITypeUint64  := GetProcAddress(H, 'ffi_type_uint64');
    GFFITypeSint64  := GetProcAddress(H, 'ffi_type_sint64');
    GFFITypeFloat   := GetProcAddress(H, 'ffi_type_float');
    GFFITypeDouble  := GetProcAddress(H, 'ffi_type_double');
    GFFITypePointer := GetProcAddress(H, 'ffi_type_pointer');
    
    // Validasi: yang paling penting adalah pointer, sint64, double
    if (not Assigned(fp_ffi_prep_cif)) or
       (not Assigned(fp_ffi_call)) or
       (not Assigned(fp_ffi_prep_closure_loc)) or
       (not Assigned(fp_ffi_closure_alloc)) or
       (not Assigned(fp_ffi_closure_free)) or
       (GFFITypeVoid = nil) or
       (GFFITypeSint8 = nil) or
       (GFFITypeSint16 = nil) or
       (GFFITypeSint32 = nil) or
       (GFFITypeSint64 = nil) or
       (GFFITypeUint8 = nil) or
       (GFFITypeUint16 = nil) or
       (GFFITypeUint32 = nil) or
       (GFFITypeUint64 = nil) or
       (GFFITypeFloat = nil) or
       (GFFITypeDouble = nil) or
       (GFFITypePointer = nil) then    
    begin
      UnloadLibrary(H);
      GLibFFI := NilHandle;
      GFFIAvailable := False;
      Exit(False);
    end;
    
    GFFIDetectedABI := DetectFFIABI;
    GLibFFI := H;
    GFFIAvailable := True;
    Result := True;
  finally
    GFFILock.Release;
  end;
end;

function PAnsiCharToVMStr(P: PAnsiChar): string; inline;
var
  Len: Integer;
  RBS: RawByteString;
begin
  if P = nil then Exit('');
  Len := StrLen(P);
  if Len = 0 then Exit('');
  SetLength(RBS, Len);
  Move(P^, RBS[1], Len);
  Result := string(RBS);
end;

function DetectFFIABI: Integer;
var
  TestCif: array[0..255] of Byte;
  Abi, Res, Best: Integer;
begin
  Best := 0;
  for Abi := 1 to 10 do
  begin
    FillChar(TestCif, SizeOf(TestCif), 0);
    Res := fp_ffi_prep_cif(@TestCif[0], Abi, 0, GFFITypeVoid, nil);
    if Res = 0 then
      Best := Abi
    else
      Break;   // lebih tinggi pasti juga gagal (abi > default)
  end;
  if Best = 0 then
    Best := 1;   // ultimate fallback (FFI_SYSV)
  Result := Best;
end;

function FFIArgTypeToPffiType(AT: TFFIArgType): Pffi_type;
begin
  case AT of
    fatInt:     Result := GFFITypeSint64;
    fatFloat:   Result := GFFITypeDouble;
    fatString:  Result := GFFITypePointer;
    fatPointer: Result := GFFITypePointer;
  else
    Result := GFFITypeSint64;
  end;
end;

function FFIRetTypeToPffiType(RT: TFFIRetType): Pffi_type;
begin
  case RT of
    frtInt:     Result := GFFITypeSint64;
    frtFloat:   Result := GFFITypeDouble;
    frtString:  Result := GFFITypePointer;
    frtPointer: Result := GFFITypePointer;
    frtVoid:    Result := GFFITypeVoid;
  else
    Result := GFFITypeVoid;
  end;
end;

procedure CallbackDispatcher(cif: Pffi_cif; ret: Pointer;
  args: Pointer; user_data: Pointer); cdecl;
var
  Ctx: TCallbackContext;
  ArgPtrs: PPointer;
  ArgValues: array of TValue;
  i, N: Integer;
  RawArgSlot: Pointer;
  RawPtr: Pointer;
  MiniVM: TVM;
  TempChunk: TChunk;
  ResultVal: TValue;
  SavedContext: TEngineContext;
  CallEnv: TSymbolTable;
  IntResult: Int64;
  DblResult: Double;
  PtrResult: Pointer;
begin
  // ═══════════════════════════════════════════════════════════════
  // F-3a-3: Full dispatcher. All exceptions MUST be caught —
  // any exception escaping cdecl boundary = UB (crash C caller).
  // ═══════════════════════════════════════════════════════════════
  ResultVal := nil;
  MiniVM := nil;
  TempChunk := nil;
  Ctx := nil;
  SavedContext := nil;
  SetLength(ArgValues, 0);

  try
    Ctx := TCallbackContext(user_data);
    if not Assigned(Ctx) then
    begin
      if Assigned(ret) then PInt64(ret)^ := 0;
      Exit;
    end;
    
    InterlockedIncrement64(Ctx.InvokeCount);
    
    // ─── Context affinity ───
    SavedContext := GCurrentContext;
    if Assigned(Ctx.OwnerContext) then
      GCurrentContext := Ctx.OwnerContext;
    
    // ─── Marshal args ───
    N := Ctx.ArgCount;
    SetLength(ArgValues, N);
    ArgPtrs := PPointer(args);
    
    for i := 0 to N - 1 do
    begin
      RawArgSlot := ArgPtrs[i];   // void* ke slot arg
      
      // ArgKinds[i] sesuai parser: 'i'→fatInt, 'f'→fatFloat,
      // 's'→fatString, 'p'→fatPointer
      // 'p' diterima dari TValue.CreatePtr → PtrVal bukan alamat slot,
      // tapi nilai pointer yang di-pass. Jadi kita dereference.

      case Ctx.ArgKinds[i] of
        fatInt:
          ArgValues[i] := TValue.CreateNum(PInt64(RawArgSlot)^);
        fatFloat:
          ArgValues[i] := TValue.CreateNum(PDouble(RawArgSlot)^);
        fatPointer:
          begin
            RawPtr := PPointer(RawArgSlot)^;
            ArgValues[i] := TValue.CreatePtr(RawPtr);
          end;
        fatString:
          begin
            RawPtr := PPointer(RawArgSlot)^;
            ArgValues[i] := TValue.CreateStr(
              PAnsiCharToVMStr(PAnsiChar(RawPtr)));
          end;
      else
        ArgValues[i] := TValue.CreateNull;
      end;
      
    end;
    
    // ─── Prepare call env ───
    if Assigned(Ctx.VMFunc.ClosureEnv) then
      CallEnv := Ctx.VMFunc.ClosureEnv
    else if Assigned(Ctx.OwnerContext) then
      CallEnv := Ctx.OwnerContext.GlobalEnv
    else
      CallEnv := nil;
    
    // ─── Execute VM function ───
    MiniVM := TVM.Create(CallEnv);
    TempChunk := TChunk.Create;
    
    // fn + args, lalu call, lalu return
    TempChunk.AddInstruction(opcConstant,
      TempChunk.AddConstant(Ctx.VMFunc.Clone));
    
    for i := 0 to N - 1 do
      TempChunk.AddInstruction(opcConstant,
        TempChunk.AddConstant(ArgValues[i].Clone));
    
    TempChunk.AddInstruction(opcCall, N);
    TempChunk.AddInstruction(opcReturn);
    
    ResultVal := MiniVM.Run(TempChunk);
    
    // ─── Marshal return value ───
    if Assigned(ret) then
    begin
      case Ctx.RetKind of
        frtInt:
          begin
            if Assigned(ResultVal) and (ResultVal.DataType = dtNumeric) then
              IntResult := Trunc(ResultVal.NumVal)
            else
              IntResult := 0;
            PInt64(ret)^ := IntResult;
          end;
        frtFloat:
          begin
            if Assigned(ResultVal) and (ResultVal.DataType = dtNumeric) then
              DblResult := ResultVal.NumVal
            else
              DblResult := 0.0;
            PDouble(ret)^ := DblResult;
          end;
        frtPointer:
          begin
            if Assigned(ResultVal) and (ResultVal.DataType = dtPointer) then
              PtrResult := ResultVal.PtrVal
            else
              PtrResult := nil;
            PPointer(ret)^ := PtrResult;
          end;
        // ✅ F-3a-4: string return — alokasi reusable buffer
        frtString:
          begin
            if Assigned(ResultVal) and (ResultVal.DataType = dtString) then
              PtrResult := CtxEnsureStringBuf(Ctx, ResultVal.StrVal)
            else
              PtrResult := CtxEnsureStringBuf(Ctx, '');
            PPointer(ret)^ := PtrResult;
          end;
        frtVoid: ;
      else
        PInt64(ret)^ := 0;
      end;
    end;
    
  except
    on E: Exception do
    begin
      // ⚠️ Exception di dalam cdecl boundary = UB. Catat & return zero.
      try
        WriteLn(ErrOutput, '[callback] dispatcher exception: ',
                E.ClassName, ': ', E.Message);
        Flush(ErrOutput);
      except
        // fail-silent — kalau stderr sendiri bermasalah
      end;
      
      if Assigned(ret) then
        PInt64(ret)^ := 0;
    end;
  end;
  
  // ─── Cleanup ───
  try
    if Assigned(ResultVal) then ResultVal.Free;
    if Assigned(TempChunk) then TempChunk.Free;
    if Assigned(MiniVM) then MiniVM.Free;
    for i := 0 to High(ArgValues) do
      if Assigned(ArgValues[i]) then ArgValues[i].Free;
    SetLength(ArgValues, 0);
    
    // Restore context
    if Assigned(SavedContext) or (SavedContext = nil) then
      GCurrentContext := SavedContext;
  except
    // fail-silent — pastikan tidak bubble ke C
  end;
end;

function ParseFFISignature(const Sig: string; 
                            out ArgTypes: TFFIArgTypeArray;
                            out RetType: TFFIRetType; 
                            out ArgCount: Integer): Boolean;
var
  i, ArrowPos: Integer;
  Left, Right: string;
  C: Char;
begin
  Result := False;
  ArgCount := 0;
  SetLength(ArgTypes, 0);   // ✨ Pastikan clean state
  
  ArrowPos := Pos('->', Sig);
  if ArrowPos = 0 then Exit;
  
  Left := Trim(Copy(Sig, 1, ArrowPos - 1));
  Right := Trim(Copy(Sig, ArrowPos + 2, Length(Sig)));
  
  // Parse arg types (left side)
  SetLength(ArgTypes, Length(Left));
  for i := 1 to Length(Left) do
  begin
    C := Left[i];
    case C of
      'i': ArgTypes[ArgCount] := fatInt;
      'f': ArgTypes[ArgCount] := fatFloat;
      's': ArgTypes[ArgCount] := fatString;
      'S': ArgTypes[ArgCount] := fatStruct;
      'p': ArgTypes[ArgCount] := fatPointer;
      'I': ArgTypes[ArgCount] := fatInt;
      'C': ArgTypes[ArgCount] := fatPointer;   // ✅ F-3a-4: callback alias
    else   
      SetLength(ArgTypes, 0);
      Exit;
    end;
    Inc(ArgCount);
  end;
  SetLength(ArgTypes, ArgCount);
  
  // Parse return type (right side)
  if Length(Right) <> 1 then 
  begin
    SetLength(ArgTypes, 0);
    Exit;
  end;
  
  case Right[1] of
    'i': RetType := frtInt;
    'f': RetType := frtFloat;
    's': RetType := frtString;
    'S': RetType := frtStruct;
    'p': RetType := frtPointer;
    'v': RetType := frtVoid;
    'I': RetType := frtInt;   // ✅ F-2b-fix: size_t return → Int64
  else
    SetLength(ArgTypes, 0);
    Exit;
  end;
  
  Result := True;
end;

function Native_Lib_CallbackCount(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Count: Integer;
begin
  Count := 0;
  if Assigned(GCallbackRegistry) and Assigned(GCallbackLock) then
  begin
    GCallbackLock.Acquire;
    try
      Count := GCallbackRegistry.Count;
    finally
      GCallbackLock.Release;
    end;
  end;
  Result := TValue.CreateNum(Count);
end;

function Native_Lib_Callback(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Sig: string;
  FnVal: TValue;
  ArgTypes: TFFIArgTypeArray;
  RetType: TFFIRetType;
  ArgCount: Integer;
  Ctx: TCallbackContext;
  i: Integer;
  ClosureCode: Pointer;
  Res: Integer;
  CifSize: NativeUInt;

  procedure DBG(const Msg: string);
  begin
    {$IFDEF CALLBACK_DEBUG}
    WriteLn(ErrOutput, '[lib.callback] ', Msg);
    Flush(ErrOutput);
    {$ENDIF}
  end;

begin
  Result := nil;
  DBG('enter');
  
  if Args.Count <> 2 then
  begin
    errMSG.callerror(140, 'lib.callback(sig, fn) butuh 2 argumen (string, function)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  DBG('args count ok');
  
  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtFunction) then
  begin
    errMSG.callerror(140, 'lib.callback(sig, fn): sig string, fn function',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  DBG('arg types ok');
  
  if not InitLibFFI or not GFFIAvailable then
  begin
    errMSG.callerror(153, 'lib.callback: libffi tidak tersedia di sistem ini',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  DBG('libffi available');
  
  Sig := TValue(Args[0]).StrVal;
  FnVal := TValue(Args[1]);
  DBG('sig = ' + Sig);
  
  SetLength(ArgTypes, 0);
  RetType := frtVoid;
  ArgCount := 0;
  
  if not ParseFFISignature(Sig, ArgTypes, RetType, ArgCount) then
  begin
    errMSG.callerror(152, 'lib.callback: signature tidak valid — "' + Sig + '"',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  DBG('sig parsed, ArgCount=' + IntToStr(ArgCount));
  
  // ─── Alokasi context ───
  Ctx := TCallbackContext.Create;
  try
    Ctx.Sig := Sig;
    Ctx.VMFunc := FnVal.Clone;
    Ctx.ArgCount := ArgCount;
    Ctx.RetType := FFIRetTypeToPffiType(RetType);
    DBG('ctx created, RetType ptr = ' + IntToHex(PtrUInt(Ctx.RetType), 16));
    
    Ctx.RetKind := RetType;    // enum untuk dispatcher
    
    SetLength(Ctx.ArgKinds, ArgCount);
    for i := 0 to ArgCount - 1 do
      Ctx.ArgKinds[i] := ArgTypes[i];
    
    // Snapshot context dari CallEnv
    Ctx.OwnerContext := GetContextFromEnv(CallEnv);
    if Assigned(Ctx.OwnerContext) then
      Ctx.OwnerContext.Retain;    
    
    SetLength(Ctx.ArgTypes, ArgCount);
    for i := 0 to ArgCount - 1 do
      Ctx.ArgTypes[i] := FFIArgTypeToPffiType(ArgTypes[i]);
    DBG('arg types set, len=' + IntToStr(Length(Ctx.ArgTypes)));
    
    // ─── ffi_cif ───
    if GFFIDetectedABI < 0 then
    begin
      errMSG.callerror(159, 'lib.callback: ABI libffi belum terdeteksi',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;

    CifSize := 256;
    GetMem(Ctx.CifPtr, CifSize);
    FillChar(Ctx.CifPtr^, CifSize, 0);
    DBG('cif buffer allocated at ' + IntToHex(PtrUInt(Ctx.CifPtr), 16));
    
    if ArgCount > 0 then
    begin
      DBG('calling ffi_prep_cif (ArgCount>0) — ABI=' + IntToStr(GFFIDetectedABI));
      Res := fp_ffi_prep_cif(Ctx.CifPtr, GFFIDetectedABI, ArgCount,
                Ctx.RetType, @Ctx.ArgTypes[0]);
    end
    else
    begin
      DBG('calling ffi_prep_cif (ArgCount=0) — ABI=' + IntToStr(GFFIDetectedABI));
      Res := fp_ffi_prep_cif(Ctx.CifPtr, GFFIDetectedABI, 0,
                Ctx.RetType, nil);
    end;
    DBG('ffi_prep_cif returned ' + IntToStr(Res));
    
    if Res <> 0 then
    begin
      SetLength(ArgTypes, 0);
      Ctx.Free;
      errMSG.callerror(159, 'lib.callback: ffi_prep_cif gagal (ret=' +
                IntToStr(Res) + ')',
                errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    
    // ─── ffi_closure ───
    ClosureCode := nil;
    DBG('calling ffi_closure_alloc(256)');
    Ctx.ClosurePtr := fp_ffi_closure_alloc(256, @ClosureCode);
    DBG('ffi_closure_alloc returned, closure=' + IntToHex(PtrUInt(Ctx.ClosurePtr), 16) +
        ' code=' + IntToHex(PtrUInt(ClosureCode), 16));
    
    if (Ctx.ClosurePtr = nil) or (ClosureCode = nil) then
    begin
      SetLength(ArgTypes, 0);
      Ctx.Free;
      errMSG.callerror(159, 'lib.callback: ffi_closure_alloc gagal',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    Ctx.CodePtr := ClosureCode;
    
    // ─── Attach dispatcher ───
    DBG('calling ffi_prep_closure_loc, dispatcher=' +
        IntToHex(PtrUInt(@CallbackDispatcher), 16));
    Res := fp_ffi_prep_closure_loc(Ctx.ClosurePtr, Ctx.CifPtr,
                                   @CallbackDispatcher, Pointer(Ctx),
                                   ClosureCode);
    DBG('ffi_prep_closure_loc returned ' + IntToStr(Res));
    
    if Res <> 0 then
    begin
      SetLength(ArgTypes, 0);
      Ctx.Free;
      errMSG.callerror(159, 'lib.callback: ffi_prep_closure_loc gagal (ret=' +
                            IntToStr(Res) + ')',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    
    // ─── Register ───
    if not Assigned(GCallbackRegistry) or not Assigned(GCallbackLock) then
    begin
      SetLength(ArgTypes, 0);
      Ctx.Free;
      errMSG.callerror(144, 'lib.callback: registry belum diinisialisasi',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    DBG('registering to map');
    
    GCallbackLock.Acquire;
    try
      GCallbackRegistry.Add(PtrUInt(Ctx.CodePtr), Ctx);
    finally
      GCallbackLock.Release;
    end;
    DBG('registered, done');
    
    Result := TValue.CreatePtr(Ctx.CodePtr);
    Ctx := nil;
  finally
    if Assigned(Ctx) then Ctx.Free;
    SetLength(ArgTypes, 0);
  end;
end;

function Native_Lib_FreeCallback(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  PtrVal: Pointer;
  Ctx: TCallbackContext;
  Idx: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtPointer) then
  begin
    errMSG.callerror(139, 'lib.freeCallback(ptr) butuh 1 argumen pointer',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  PtrVal := TValue(Args[0]).PtrVal;
  if PtrVal = nil then Exit(TValue.CreateBool(False));
  
  if not Assigned(GCallbackRegistry) or not Assigned(GCallbackLock) then
    Exit(TValue.CreateBool(False));
  
  Ctx := nil;
  GCallbackLock.Acquire;
  try
    Idx := GCallbackRegistry.IndexOf(PtrUInt(PtrVal));
    if Idx >= 0 then
    begin
      Ctx := GCallbackRegistry.Data[Idx];
      GCallbackRegistry.Delete(Idx);
    end;
  finally
    GCallbackLock.Release;
  end;
  
  if Assigned(Ctx) then
  begin
    Ctx.Free;
    Result := TValue.CreateBool(True);
  end
  else
    Result := TValue.CreateBool(False);
end;

function Native_Lib_ClosureAvailable(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateBool(InitLibFFI and GFFIAvailable);
end;

function Native_Lib_ClosureInfo(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  D: TDictValue;
  Info: string;
begin
  D := TDictValue.Create;
  try
    if InitLibFFI and GFFIAvailable then
      Info := 'libffi loaded'
    else if GLibFFI = NilHandle then
      Info := 'libffi not found'
    else
      Info := 'libffi incomplete';
    
    D.SetValue('available', TValue.CreateBool(GFFIAvailable));
    D.SetValue('status', TValue.CreateStr(Info));
    D.SetValue('libHandle', TValue.CreateNum(PtrUInt(GLibFFI)));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

procedure InitFFICallbackNatives(DLLInst: TInstanceValue);
begin
  if not Assigned(DLLInst) then Exit;

  // Lazy init callback registry
  if not Assigned(GCallbackLock) then
  begin
    GCallbackLock := TCriticalSection.Create;
    GCallbackRegistry := TCallbackMap.Create;
    GCallbackRegistry.Sorted := True;
  end;

  DLLInst.Members.DefineVar('closureAvailable', TValue.CreateNative(@Native_Lib_ClosureAvailable));
  DLLInst.Members.DefineVar('closureInfo',      TValue.CreateNative(@Native_Lib_ClosureInfo));
  DLLInst.Members.DefineVar('callback',         TValue.CreateNative(@Native_Lib_Callback));
  DLLInst.Members.DefineVar('freeCallback',     TValue.CreateNative(@Native_Lib_FreeCallback));
  DLLInst.Members.DefineVar('callbackCount',    TValue.CreateNative(@Native_Lib_CallbackCount));
end;

procedure ShutdownFFICallback;
var
  i: Integer;
begin
  if Assigned(GCallbackLock) then
  begin
    GCallbackLock.Acquire;
    try
      if Assigned(GCallbackRegistry) then
      begin
        for i := 0 to GCallbackRegistry.Count - 1 do
          if Assigned(GCallbackRegistry.Data[i]) then
            GCallbackRegistry.Data[i].Free;
        GCallbackRegistry.Clear;
      end;
    finally
      GCallbackLock.Release;
    end;
    GCallbackRegistry.Free;
    GCallbackRegistry := nil;
    GCallbackLock.Free;
    GCallbackLock := nil;
  end;

  if Assigned(GFFILock) then
  begin
    GFFILock.Acquire;
    try
      if GLibFFI <> NilHandle then
        GLibFFI := NilHandle;   // Do NOT UnloadLibrary — see engine comment
      GFFIAvailable := False;
    finally
      GFFILock.Release;
    end;
    GFFILock.Free;
    GFFILock := nil;
  end;
end;

initialization
  pascak_engine.RegisterFFICallbackNatives := @InitFFICallbackNatives;

finalization
  ShutdownFFICallback;
end.