unit pascak_ffi_dll;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, 
  dynlibs, fgl, md5, contnrs,
  
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_runtime_globals,
  pascak_vm_instruction_types,
  pascak_ffi_types,
  pascak_ffi_callback,
  pascak_ffi_stubs,
  pascak_ffi_struct,
  pascak_native_struct_types,
  pascak_struct_call_context,
  pascak_sandbox,
  pascak_fs,
  pascak_dll_context,
  pascak_engine_constants;

//type
{
  TDLLRegistryEntry = class
  public
    Handle: TLibHandle;
    Path: string;
    TempPath: string;
    RefCount: Integer;
    constructor Create(AHandle: TLibHandle; const APath, ATempPath: string);
    destructor Destroy; override;
  end;
}
var
  GDLLRegistry: TStringList = nil;
  GDLLRegistryLock: TCriticalSection = nil;
  FFIModuleWhitelist: TStringList = nil;
  GlobalFFIQuotaLimit: LongInt = 10;
  GlobalFFIActiveCount: LongInt = 0;

  GStructCallRegistry: TStructCallMap = nil;
  GStructCallLock: TCriticalSection = nil;
  GlobalLoadedDLLs: TList;
  
{ Main dispatch — exported for TVM.Run }
function CallFFIWrapped(WrapperDict: TDictValue;
    RawArgs: array of TValue): TValue;
function CallFFIStruct(Ctx: TStructCallContext;
    RawArgs: array of TValue): TValue;

{ Hooks }
procedure InitFFIDLLNatives(DLLInst: TInstanceValue; Env: TSymbolTable);
procedure ShutdownFFIDLL;
function Native_DLL_Func(Args: TObjectList; CallEnv: TSymbolTable): TValue;
function Native_DLL_Symbol(Args: TObjectList; CallEnv: TSymbolTable): TValue;
function Native_DLL_Close(Args: TObjectList; CallEnv: TSymbolTable): TValue;

implementation

function ResolveFFILibraryPath(const RawPath: string): string;
const
  SYSTEM_LIB_DIRS: array[0..12] of string = (
    // Android
    '/system/lib64/',
    '/system/lib/',
    '/vendor/lib64/',
    '/vendor/lib/',
    '/apex/com.android.runtime/lib64/',
    '/apex/com.android.runtime/lib/',
    // Termux
    '/data/data/com.termux/files/usr/lib/',
    // Linux distro umum
    '/usr/lib/',
    '/usr/local/lib/',
    '/lib/',
    '/lib64/',
    '/usr/lib/x86_64-linux-gnu/',
    '/usr/lib/aarch64-linux-gnu/'
  );
var
  Expanded, Dir, SandboxPath: string;
  i: Integer;
  HasSep: Boolean;
begin
  HasSep := (Pos('/', RawPath) > 0) or (Pos('\', RawPath) > 0);

  // ────────────────────────────────────────────────────────────
  // Case 1: Absolute path
  // ────────────────────────────────────────────────────────────
  if (Length(RawPath) > 0) and (RawPath[1] = '/') then
  begin
    Expanded := ExpandFileName(RawPath);
    for i := Low(SYSTEM_LIB_DIRS) to High(SYSTEM_LIB_DIRS) do
    begin
      Dir := SYSTEM_LIB_DIRS[i];
      if (Length(Expanded) >= Length(Dir)) and
         (Copy(Expanded, 1, Length(Dir)) = Dir) then
      begin
        // Double-check: ExpandFileName sudah normalisasi '..',
        // jadi cek kedua kali memastikan tidak ada symlink escape
        if Copy(ExpandFileName(Expanded), 1, Length(Dir)) = Dir then
          Exit(Expanded);
      end;
    end;
    // Bukan whitelist — lempar ke sandbox (akan tolak dengan pesan jelas)
    Exit(GetSafeSandboxedPath(RawPath));
  end;

  // ────────────────────────────────────────────────────────────
  // Case 2: Relative path dengan separator (mis. "libs/foo.so")
  //         Selalu lewat sandbox, tidak boleh keluar dari script dir
  // ────────────────────────────────────────────────────────────
  if HasSep then
    Exit(GetSafeSandboxedPath(RawPath));

  // ────────────────────────────────────────────────────────────
  // Case 3: Bare name (mis. "libpascak_test.so", "libc.so.6")
  //         Prioritas 1: sandbox-relative (script bawa .so sendiri)
  //         Prioritas 2: linker passthrough (system library)
  // ────────────────────────────────────────────────────────────
  try
    SandboxPath := GetSafeSandboxedPath(RawPath);
    if (SandboxPath <> '') and FileExists(SandboxPath) then
      Exit(SandboxPath);
  except
    // Sandbox menolak (mis. FileName kosong) — fall through ke linker
  end;

  // System library — biarkan linker yang resolve
  Result := RawPath;
end;

// 1. Sentralisasi Resolusi Ekstensi OS
function ResolveLibraryPath(const RawPath: string): string;
begin
  Result := RawPath;
  {$IFDEF WINDOWS}
  if ExtractFileExt(Result) = '' then Result := Result + '.dll';
  {$ENDIF}
  {$IFDEF UNIX}
  if ExtractFileExt(Result) = '' then
  begin
    {$IFDEF DARWIN}
    Result := Result + '.dylib';
    {$ELSE}
    Result := Result + '.so';
    {$ENDIF}
  end;
  {$ENDIF}
end;

// 2. Layer 1: Modul Whitelist Verifier (MD5 Signature)
function ValidateFFIWhitelist(const AbsolutePath: string): Boolean;
var
  FileSignature: string;
begin
  // Jika whitelist kosong/belum di-setup oleh Host App, demi keamanan tolak semua FFI
  if (FFIModuleWhitelist = nil) or (FFIModuleWhitelist.Count = 0) then Exit(False);
  
  try
    // Kalkulasi hash MD5 dari file fisik
    FileSignature := LowerCase(MD5Print(MD5File(AbsolutePath)));
    Result := FFIModuleWhitelist.IndexOf(FileSignature) <> -1;
  except
    Result := False; // Tolak jika file gagal dibaca/di-hash
  end;
end;

function Helper_LoadFFILibrary(const ArgPath: string; out LibHandle: TLibHandle): Boolean;
var
  RawPath, SafePath: string;
  IsNewLoad: Boolean;
begin
  Result := False;
  RawPath := ResolveLibraryPath(ArgPath);
  SafePath := GetSafeSandboxedPath(RawPath);

  if not SysUtils.FileExists(SafePath) then
    raise EScriptRuntimeError.Create('FFI Error: File tidak ditemukan di jalur -> ' + SafePath);

  if not ValidateFFIWhitelist(SafePath) then
    raise EScriptRuntimeError.Create('FFI Security Halt: Modul "' + ExtractFileName(SafePath) + '" ditolak (MD5 Signature Mismatch).');

  if InterlockedIncrement(GlobalFFIActiveCount) > GlobalFFIQuotaLimit then
  begin
    InterlockedDecrement(GlobalFFIActiveCount); // Rollback seketika
    raise EScriptRuntimeError.Create('FFI Security Halt: Batas maksimal load library (' + IntToStr(GlobalFFIQuotaLimit) + ') tercapai!');
  end;

  try
    LibHandle := LoadLibrary(SafePath);
    if LibHandle = NilHandle then
      raise EScriptRuntimeError.Create('FFI Error: Gagal memuat library. Pastikan arsitektur OS (32/64-bit) kompatibel.');

    // coba pakai context dulu
    if Assigned(GCurrentContext) and Assigned(GCurrentContext.LoadedDLLs) then
    begin
      IsNewLoad := GCurrentContext.LoadedDLLs.IndexOf(Pointer(LibHandle)) = -1;
      if IsNewLoad then
        GCurrentContext.LoadedDLLs.Add(Pointer(LibHandle));
    end
    else
    begin
      // Fallback ke global
      MemLock.Acquire;
      try
        if GlobalLoadedDLLs = nil then GlobalLoadedDLLs := TList.Create;
        IsNewLoad := GlobalLoadedDLLs.IndexOf(Pointer(LibHandle)) = -1;
        if IsNewLoad then
          GlobalLoadedDLLs.Add(Pointer(LibHandle));
      finally
        MemLock.Release;
      end;
    end;

    // Jika DLL sudah pernah di-load sebelumnya (OS melakukan re-use handle),
    // kembalikan kuota agar tidak bocor!
    if not IsNewLoad then
      InterlockedDecrement(GlobalFFIActiveCount);

    Result := True;
  except
    // PROTEKSI MUTLAK: Jika terjadi kegagalan apapun setelah kuota dipotong, kembalikan!
    InterlockedDecrement(GlobalFFIActiveCount);
    raise;
  end;
end;

// dll.load(path) → dllHandle atau null
function Native_DLL_Load(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  RawPath, SafePath, CanonicalPath, LoadPath, TempCopyPath: string;
  LibHandle: TLibHandle;
  Ctx: TDLLContext;
  Idx: Integer;
  Entry: TDLLRegistryEntry;
  IsNewLoad: Boolean;
  TempDir: string;
  SrcF, DstF: TFileStream;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'dll.load(path) butuh 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  RawPath := ResolveLibraryPath(TValue(Args[0]).StrVal);
  SafePath := ResolveFFILibraryPath(RawPath);
  
  // Bare name — linker yang resolve, tidak ada file untuk dicek.
  if (Pos('/', SafePath) = 0) and (Pos('\', SafePath) = 0) then
  begin
    CanonicalPath := SafePath;   // pakai apa adanya sebagai registry key
  end
  else
  begin
    if not FileExists(SafePath) then
    begin
      errMSG.callerror(149,
        'dll.load: file library tidak ditemukan — ' + SafePath,
        errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    CanonicalPath := ExpandFileName(SafePath);
  end;

  CanonicalPath := ExpandFileName(SafePath);

  // ─── Dedup: cek registry ─── (lazy init — safety net)
  if not Assigned(GDLLRegistryLock) then
  begin
    GDLLRegistryLock := TCriticalSection.Create;
    if not Assigned(GDLLRegistry) then
    begin
      GDLLRegistry := TStringList.Create;
      GDLLRegistry.Sorted := True;
      GDLLRegistry.Duplicates := dupIgnore;
    end;
  end;

  GDLLRegistryLock.Acquire;
  try
    Idx := GDLLRegistry.IndexOf(CanonicalPath);
    if Idx >= 0 then
    begin
      Entry := TDLLRegistryEntry(GDLLRegistry.Objects[Idx]);
      Inc(Entry.RefCount);
      
      // Buat context baru yang menunjuk ke handle yang sudah ada
      Ctx := TDLLContext.Create(Entry.Handle, CanonicalPath);
      Ctx.TempPath := '';   // registry yang punya temp copy
      Result := TValue.CreateDLL(Ctx);
      Ctx.Release;
      Exit;
    end;
  finally
    GDLLRegistryLock.Release;
  end;

  // ─── Load baru ───

  // FFI quota (sekarang benar-benar merepresentasikan handle aktif)
  if InterlockedIncrement(GlobalFFIActiveCount) > GlobalFFIQuotaLimit then
  begin
    InterlockedDecrement(GlobalFFIActiveCount);
    errMSG.callerror(156,
      'dll.load: quota FFI tercapai (' + IntToStr(GlobalFFIQuotaLimit) + ' handle max)',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  LoadPath := CanonicalPath;
  TempCopyPath := '';

  // ─── Android private dir workaround ───
  {$IFDEF ANDROID}
  if (Pos('/storage/', CanonicalPath) > 0) or
     (Pos('/mnt/', CanonicalPath) > 0) or
     (Pos('/sdcard/', CanonicalPath) > 0) then
  begin
    TempDir := GetTempDir;
    if (TempDir = '') or (not DirectoryExists(TempDir)) then
      TempDir := '/data/data/com.termux/files/usr/tmp';
    if (TempDir = '') or (not DirectoryExists(TempDir)) then
      TempDir := '/tmp';
    if (TempDir = '') or (not DirectoryExists(TempDir)) then
      TempDir := GetCurrentDir;

    TempCopyPath := IncludeTrailingPathDelimiter(TempDir) +
                    'pascak_dll_' + IntToHex(GetTickCount64, 12) + '_' +
                    ExtractFileName(CanonicalPath);

    try
      SrcF := TFileStream.Create(CanonicalPath, fmOpenRead or fmShareDenyNone);
      try
        DstF := TFileStream.Create(TempCopyPath, fmCreate);
        try
          DstF.CopyFrom(SrcF, 0);
        finally DstF.Free; end;
      finally SrcF.Free; end;

      LoadPath := TempCopyPath;
      // Set 0755 — beberapa Android linker refuse non-exec file
      {$IFDEF UNIX}
      try FSChmod(TempCopyPath, $1ED); except end;
      {$ENDIF}
    except
      on E: Exception do
      begin
        InterlockedDecrement(GlobalFFIActiveCount);
        if FileExists(TempCopyPath) then
          try DeleteFile(TempCopyPath); except end;
        errMSG.callerror(150, 'dll.load: gagal copy ke private dir — ' +
                              E.Message, errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
    end;
  end;
  {$ENDIF}

  LibHandle := LoadLibrary(LoadPath);
  if LibHandle = NilHandle then
  begin
    InterlockedDecrement(GlobalFFIActiveCount);
    if (TempCopyPath <> '') and FileExists(TempCopyPath) then
      try DeleteFile(TempCopyPath); except end;
    errMSG.callerror(150,
      'dll.load: gagal memuat — ' + GetLoadErrorStr + ' — [' + LoadPath + ']',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  // Daftarkan ke context untuk diagnostics
  if Assigned(GCurrentContext) and Assigned(GCurrentContext.LoadedDLLs) then
  begin
    IsNewLoad := GCurrentContext.LoadedDLLs.IndexOf(Pointer(LibHandle)) = -1;
    if IsNewLoad then
      GCurrentContext.LoadedDLLs.Add(Pointer(LibHandle));
  end;

  // Daftarkan ke GDLLRegistry
  GDLLRegistryLock.Acquire;
  try
    Entry := TDLLRegistryEntry.Create(LibHandle, CanonicalPath, TempCopyPath);
    GDLLRegistry.AddObject(CanonicalPath, Entry);
  finally
    GDLLRegistryLock.Release;
  end;

  Ctx := TDLLContext.Create(LibHandle, CanonicalPath);
  Ctx.TempPath := '';   // registry yang punya
  Result := TValue.CreateDLL(Ctx);
  Ctx.Release;
end;

// lib.close(lib) → bool
function Native_DLL_Close(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibVal: TValue;
  Ctx: TDLLContext;
  CanonicalPath: string;
  Idx: Integer;
  Entry: TDLLRegistryEntry;
  ShouldRelease: Boolean;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtDLLHandle) then
  begin
    errMSG.callerror(139, 'lib.close() butuh 1 argumen dllHandle',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  LibVal := TValue(Args[0]);
  Ctx := LibVal.DLLVal;
  if not Assigned(Ctx) then
    Exit(TValue.CreateBool(False));

  if Ctx.Handle = NilHandle then
    Exit(TValue.CreateBool(True));   // sudah closed — idempotent

  CanonicalPath := Ctx.Path;
  Entry := nil;
  ShouldRelease := False;

  if Assigned(GDLLRegistryLock) then
  begin
    GDLLRegistryLock.Acquire;
    try
      Idx := GDLLRegistry.IndexOf(CanonicalPath);
      if Idx >= 0 then
      begin
        Entry := TDLLRegistryEntry(GDLLRegistry.Objects[Idx]);
        Dec(Entry.RefCount);

        if Entry.RefCount <= 0 then
        begin
          // Refcount habis — kita own entry
          GDLLRegistry.Delete(Idx);
          ShouldRelease := True;
        end
        else
          Entry := nil;   // masih dipakai instance lain, jangan free
      end
      else
        ShouldRelease := True;   // tidak di registry (edge case)
    finally
      GDLLRegistryLock.Release;
    end;
  end;

  // ─── Platform-specific release ───
  {$IFDEF WINDOWS}
  if ShouldRelease then
  begin
    try UnloadLibrary(Ctx.Handle); except end;
    InterlockedDecrement(GlobalFFIActiveCount);
  end;
  {$ENDIF}
  {$IFDEF UNIX}
  // ⚠️ Termux/Linux/macOS: JANGAN dlclose.
  // Lihat komentar di TDLLRegistryEntry.Destroy.
  if ShouldRelease then
  begin
    // Hapus dari context registry supaya tidak double-free saat teardown
    if Assigned(GCurrentContext) and Assigned(GCurrentContext.LoadedDLLs) then
      GCurrentContext.LoadedDLLs.Remove(Pointer(Ctx.Handle));
    InterlockedDecrement(GlobalFFIActiveCount);
  end;
  {$ENDIF}

  Ctx.Handle := NilHandle;

  // Free entry (yang akan hapus temp copy)
  if Assigned(Entry) then
    Entry.Free;

  Result := TValue.CreateBool(True);
end;

// lib.isValid(lib) → bool
function Native_DLL_IsValid(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibVal: TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtDLLHandle) then
  begin
    errMSG.callerror(139, 'lib.isValid() butuh 1 argumen dllHandle',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  LibVal := TValue(Args[0]);
  Result := TValue.CreateBool(Assigned(LibVal.DLLVal) and 
                              (LibVal.DLLVal.Handle <> NilHandle));
end;

// lib.path(lib) → string path
function Native_DLL_Path(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var LibVal: TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtDLLHandle) then
  begin
    errMSG.callerror(139, 'lib.path() butuh 1 argumen dllHandle',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  LibVal := TValue(Args[0]);
  if Assigned(LibVal.DLLVal) then
    Result := TValue.CreateStr(LibVal.DLLVal.Path)
  else
    Result := TValue.CreateStr('');
end;

function Native_DLL_FuncStruct(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibVal: TValue;
  RawPtr: Pointer;
  FuncName, Sig: string;
  ArgTypes: TFFIArgTypeArray;
  RetType: TFFIRetType;
  ArgCount: Integer;
  StructTypesArg: TValue;
  StructTypesArr: array of PNativeStructType;
  ReturnStructType: PNativeStructType;
  i, StructIdx: Integer;
  Ctx: TStructCallContext;
  WrapperDict: TDictValue;
  STypeVal: TValue;
begin
  LibVal := TValue(Args[0]);
  FuncName := TValue(Args[1]).StrVal;
  Sig := TValue(Args[2]).StrVal;
  
  SetLength(ArgTypes, 0);
  RetType := frtVoid;
  ArgCount := 0;
  if not ParseFFISignature(Sig, ArgTypes, RetType, ArgCount) then
  begin
    errMSG.callerror(152, 'lib.func: signature tidak valid — "' + Sig + '"',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  if not InitLibFFI or not Assigned(fp_ffi_call) then
  begin
    errMSG.callerror(153, 'lib.func: libffi tidak tersedia untuk struct call',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  StructTypesArg := nil;
  if Args.Count >= 4 then StructTypesArg := TValue(Args[3]);
  if (not Assigned(StructTypesArg)) or (StructTypesArg.DataType <> dtArray) then
  begin
    errMSG.callerror(144, 'lib.func: signature berisi S — perlu array structType sebagai arg ke-4',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  // Extract struct types: satu per S di signature
  SetLength(StructTypesArr, ArgCount);
  ReturnStructType := nil;
  StructIdx := 0;
  
  StructTypesArg.ArrayVal.FLock.Acquire;
  try
    for i := 0 to ArgCount - 1 do
    begin
      if ArgTypes[i] = fatStruct then
      begin
        if StructIdx >= StructTypesArg.ArrayVal.Count then
        begin
          errMSG.callerror(144, 'lib.func: structTypes kurang untuk argumen ke-' + IntToStr(i),
                           errMSG.xrow, errMSG.xcol);
        end;
        STypeVal := StructTypesArg.ArrayVal[StructIdx];
        StructTypesArr[i] := GetStructTypeFromTValue(STypeVal);
        if StructTypesArr[i] = nil then
          errMSG.callerror(155, 'lib.func: structTypes[' + IntToStr(StructIdx) + '] tidak valid',
                           errMSG.xrow, errMSG.xcol);
        Inc(StructIdx);
      end
      else
        StructTypesArr[i] := nil;
    end;
    
    if RetType = frtStruct then
    begin
      if StructIdx >= StructTypesArg.ArrayVal.Count then
        errMSG.callerror(144, 'lib.func: structTypes kurang untuk return struct',
                         errMSG.xrow, errMSG.xcol);
      STypeVal := StructTypesArg.ArrayVal[StructIdx];
      ReturnStructType := GetStructTypeFromTValue(STypeVal);
      if ReturnStructType = nil then
        errMSG.callerror(155, 'lib.func: return structType tidak valid',
                         errMSG.xrow, errMSG.xcol);
    end;
  finally
    StructTypesArg.ArrayVal.FLock.Release;
  end;
  
  RawPtr := GetProcAddress(LibVal.DLLVal.Handle, PChar(FuncName));
  if RawPtr = nil then
  begin
    errMSG.callerror(151, 'lib.func: fungsi tidak ditemukan — "' + FuncName + '"',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  Ctx := TStructCallContext.Create;
  try
    Ctx.RawFunc := RawPtr;
    Ctx.ArgKinds := ArgTypes;
    Ctx.RetKind := RetType;
    Ctx.StructTypes := StructTypesArr;
    Ctx.ReturnStructType := ReturnStructType;
    
    GetMem(Ctx.CifPtr, 128);
    FillChar(Ctx.CifPtr^, 128, 0);
    
    SetLength(Ctx.ArgTypesFFI, ArgCount);
    for i := 0 to ArgCount - 1 do
    begin
      case ArgTypes[i] of
        fatInt, fatFloat: 
          if ArgTypes[i] = fatInt then Ctx.ArgTypesFFI[i] := GFFITypeSint64
                                  else Ctx.ArgTypesFFI[i] := GFFITypeDouble;
        fatString, fatPointer: Ctx.ArgTypesFFI[i] := GFFITypePointer;
        fatStruct:
          begin
            if StructTypesArr[i] = nil then
              errMSG.callerror(155, 'lib.func: struct type null', errMSG.xrow, errMSG.xcol);
            Ctx.ArgTypesFFI[i] := StructTypesArr[i]^.FFIType;
          end;
      end;
    end;
    
    case RetType of
      frtInt: Ctx.RetTypeFFI := GFFITypeSint64;
      frtFloat: Ctx.RetTypeFFI := GFFITypeDouble;
      frtString, frtPointer: Ctx.RetTypeFFI := GFFITypePointer;
      frtVoid: Ctx.RetTypeFFI := GFFITypeVoid;
      frtStruct:
        begin
          if ReturnStructType = nil then
            errMSG.callerror(155, 'lib.func: return struct null', errMSG.xrow, errMSG.xcol);
          Ctx.RetTypeFFI := ReturnStructType^.FFIType;
        end;
    end;
    
    if ArgCount > 0 then
    begin
      if fp_ffi_prep_cif(Ctx.CifPtr, GFFIDetectedABI, ArgCount,
                         Ctx.RetTypeFFI, @Ctx.ArgTypesFFI[0]) <> 0 then
        errMSG.callerror(159, 'lib.func: ffi_prep_cif gagal', errMSG.xrow, errMSG.xcol);
    end
    else
    begin
      if fp_ffi_prep_cif(Ctx.CifPtr, GFFIDetectedABI, 0, 
                         Ctx.RetTypeFFI, nil) <> 0 then
        errMSG.callerror(159, 'lib.func: ffi_prep_cif gagal', errMSG.xrow, errMSG.xcol);
    end;
    
    GStructCallLock.Acquire;
    try
      GStructCallRegistry.Add(PtrUInt(Ctx), Ctx);
    finally
      GStructCallLock.Release;
    end;
    
    WrapperDict := TDictValue.Create;
    WrapperDict.SetValue('__ffi_raw', TValue.CreatePtr(RawPtr));
    WrapperDict.SetValue('__ffi_name', TValue.CreateStr(FuncName));
    WrapperDict.SetValue('__ffi_argc', TValue.CreateNum(ArgCount));
    WrapperDict.SetValue('__ffi_sig', TValue.CreateStr(Sig));
    WrapperDict.SetValue('__ffi_struct_ctx', TValue.CreatePtr(Ctx));
    
    Result := TValue.CreateDict(WrapperDict);
  except
    Ctx.Free;
    raise;
  end;
end;

// dll.func(lib, name, sig) → callable atau null
function Native_DLL_Func(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibVal: TValue;
  RawPtr: Pointer;
  FuncName, Sig: string;
  ArgTypes: TFFIArgTypeArray;
  RetType: TFFIRetType;
  ArgCount: Integer;
  WrapperDict: TDictValue;
  i: Integer;
  ArgTypesArr: TValueList;
begin
  if (Args.Count < 3) or (Args.Count > 4) or
     (TValue(Args[0]).DataType <> dtDLLHandle) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 
      'lib.func(name, sig [, structTypes]) butuh (dllHandle, string, string [, array])',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  LibVal := TValue(Args[0]);
  FuncName := TValue(Args[1]).StrVal;
  Sig := TValue(Args[2]).StrVal;

  if not Assigned(LibVal.DLLVal) then
  begin
    errMSG.callerror(155, 'lib.func: DLL handle tidak valid atau sudah ditutup',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  // F-3a-5c: kalau signature berisi 'S', delegate ke struct path
  if Pos('S', Sig) > 0 then
  begin
    Result := Native_DLL_FuncStruct(Args, CallEnv);
    Exit;
  end;

  RawPtr := GetProcAddress(LibVal.DLLVal.Handle, PChar(FuncName));
  if RawPtr = nil then
  begin
    errMSG.callerror(151,
      'lib.func: fungsi tidak ditemukan — "' + FuncName + '" di ' +
      ExtractFileName(LibVal.DLLVal.Path),
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  // Parse signature (reuse existing)
  SetLength(ArgTypes, 0);
  RetType := frtVoid;
  ArgCount := 0;
  if not ParseFFISignature(Sig, ArgTypes, RetType, ArgCount) then
  begin
    errMSG.callerror(152, 'lib.func: signature tidak valid — "' + Sig + '"',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  // Build wrapper dict (reuse existing pattern)
  WrapperDict := TDictValue.Create;
  try
    WrapperDict.SetValue('__ffi_raw', TValue.CreatePtr(RawPtr));
    WrapperDict.SetValue('__ffi_name', TValue.CreateStr(FuncName));
    WrapperDict.SetValue('__ffi_argc', TValue.CreateNum(ArgCount));
    WrapperDict.SetValue('__ffi_sig', TValue.CreateStr(Sig));

    ArgTypesArr := TValueList.Create(True);
    try
      for i := 0 to ArgCount - 1 do
      begin
        case ArgTypes[i] of
          fatInt: ArgTypesArr.Add(TValue.CreateStr('i'));
          fatFloat: ArgTypesArr.Add(TValue.CreateStr('f'));
          fatString: ArgTypesArr.Add(TValue.CreateStr('s'));
          fatPointer: ArgTypesArr.Add(TValue.CreateStr('p'));
        end;
      end;
      WrapperDict.SetValue('__ffi_args', TValue.CreateArray(ArgTypesArr));
    except
      ArgTypesArr.Free;
      raise;
    end;

    case RetType of
      frtInt: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('i'));
      frtFloat: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('f'));
      frtString: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('s'));
      frtPointer: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('p'));
      frtVoid: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('v'));
    end;

    Result := TValue.CreateDict(WrapperDict);
  except
    WrapperDict.Free;
    SetLength(ArgTypes, 0);
    raise;
  end;
  SetLength(ArgTypes, 0);
end;

// lib.symbol(lib, name) → pointer atau null
function Native_DLL_Symbol(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibVal: TValue;
  SymName: string;
  RawPtr: Pointer;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtDLLHandle) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'lib.symbol(name) butuh (dllHandle, string)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  LibVal := TValue(Args[0]);
  SymName := TValue(Args[1]).StrVal;

  if not Assigned(LibVal.DLLVal) then
  begin
    errMSG.callerror(155, 'lib.func: DLL handle tidak valid atau sudah ditutup',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  RawPtr := GetProcAddress(LibVal.DLLVal.Handle, PChar(SymName));
  if RawPtr = nil then
    Exit(TValue.CreateNull);

  Result := TValue.CreatePtr(RawPtr);
end;

function Native_LoadPlugin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibHandle: TLibHandle;
  RegFunc: TPluginRegisterFunc;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('loadPlugin(library_path) membutuhkan tepat 1 argumen string.');

  // Panggil Helper Sentral: Menangani Quota, Sandbox, Lock, dan Whitelist secara atomik
  Helper_LoadFFILibrary(TValue(Args[0]).StrVal, LibHandle);

  Pointer(RegFunc) := GetProcAddress(LibHandle, 'PascakPluginInit');
  if not Assigned(RegFunc) then
    raise EScriptRuntimeError.Create('Plugin Error: Entry point "PascakPluginInit" tidak ditemukan. Ini bukan plugin Pascak yang valid.');

  try
    if not RegFunc(Pointer(CallEnv)) then
      raise EScriptRuntimeError.Create('Plugin Error: Plugin menolak inisialisasi (PascakPluginInit mengembalikan false).');
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('Plugin Memory Boundary Exception: Terjadi Crash parah di dalam Native Module -> ' + E.Message);
  end;

  Result := TValue.CreateBool(True);
end;

function Native_LoadFileDLL(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  FuncName: string;
  LibHandle: TLibHandle;
  FuncPtr: Pointer;
begin 
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('loadFileDLL(dllPath, funcName) membutuhkan tepat 2 argumen string.');

  FuncName := TValue(Args[1]).StrVal;

  // Panggil Helper Sentral!
  Helper_LoadFFILibrary(TValue(Args[0]).StrVal, LibHandle);

  FuncPtr := GetProcAddress(LibHandle, PChar(FuncName));
  if FuncPtr = nil then
    raise EScriptRuntimeError.Create('DLL Error: Fungsi "' + FuncName + '" tidak ditemukan di dalam struktur export table library.');

  Result := TValue.CreateNative(TNativeRoutine(FuncPtr));
end;

function Native_LoadFFITyped(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  LibPath, FuncName, Sig: string;
  LibHandle: TLibHandle;
  RawFunc: Pointer;
  WrapperDict: TDictValue;
  ArgTypes: TFFIArgTypeArray;
  RetType: TFFIRetType;
  ArgCount: Integer;
  i: Integer;
  ArgTypesArr: TValueList;
begin
  if (Args.Count <> 3) or (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) or (TValue(Args[2]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('loadFFITyped(libPath, funcName, signature) butuh 3 argumen string');
  
  LibPath := TValue(Args[0]).StrVal;
  FuncName := TValue(Args[1]).StrVal;
  Sig := TValue(Args[2]).StrVal;
  
  // ✨ FIX: Inisialisasi eksplisit (hilangkan warning managed type)
  SetLength(ArgTypes, 0);
  RetType := frtVoid;
  ArgCount := 0;
  
  if not ParseFFISignature(Sig, ArgTypes, RetType, ArgCount) then
    raise EScriptRuntimeError.Create('Signature tidak valid: ' + Sig);
  
  // Load library
  Helper_LoadFFILibrary(LibPath, LibHandle);
  RawFunc := GetProcAddress(LibHandle, PChar(FuncName));
  if RawFunc = nil then
  begin
    SetLength(ArgTypes, 0);
    raise EScriptRuntimeError.Create('Fungsi tidak ditemukan: ' + FuncName);
  end;
  
  // Build wrapper dictionary
  WrapperDict := TDictValue.Create;
  try
    WrapperDict.SetValue('__ffi_raw', TValue.CreatePtr(RawFunc));
    WrapperDict.SetValue('__ffi_name', TValue.CreateStr(FuncName));
    WrapperDict.SetValue('__ffi_argc', TValue.CreateNum(ArgCount));
    WrapperDict.SetValue('__ffi_sig', TValue.CreateStr(Sig));   // ✨ PHASE 5
    
    // Store arg types as string array
    ArgTypesArr := TValueList.Create(True);
    try
      for i := 0 to ArgCount - 1 do
      begin
        case ArgTypes[i] of
          fatInt: ArgTypesArr.Add(TValue.CreateStr('i'));
          fatFloat: ArgTypesArr.Add(TValue.CreateStr('f'));
          fatString: ArgTypesArr.Add(TValue.CreateStr('s'));
          fatPointer: ArgTypesArr.Add(TValue.CreateStr('p'));
        end;
      end;
      WrapperDict.SetValue('__ffi_args', TValue.CreateArray(ArgTypesArr));
    except
      ArgTypesArr.Free;
      raise;
    end;
    
    // Store return type
    case RetType of
      frtInt: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('i'));
      frtFloat: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('f'));
      frtString: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('s'));
      frtPointer: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('p'));
      frtVoid: WrapperDict.SetValue('__ffi_ret', TValue.CreateStr('v'));
    end;
    
    Result := TValue.CreateDict(WrapperDict);
  except
    WrapperDict.Free;
    SetLength(ArgTypes, 0);
    raise;
  end;
  
  // Cleanup
  SetLength(ArgTypes, 0);
end;

function CallFFIWrapped(WrapperDict: TDictValue; 
    RawArgs: array of TValue): TValue;
var
  RawPtrVal, FuncNameVal, SigVal, StructCtxVal: TValue;
  RawPtr: Pointer;
  FuncName, Sig: string;
  Stub: TFFIStub;
  ArgArray: TValueArray;
  ArgCountVal: TValue;
  ArgCount, i: Integer;
begin
  // F-3a-5c: cek apakah ini struct call
  StructCtxVal := WrapperDict.GetValueClone('__ffi_struct_ctx');
  if Assigned(StructCtxVal) and (StructCtxVal.DataType = dtPointer)
     and (StructCtxVal.PtrVal <> nil) then
  begin
    try
      Result := CallFFIStruct(TStructCallContext(StructCtxVal.PtrVal), RawArgs);
    finally
      StructCtxVal.Free;
    end;
    Exit;
  end;
  if Assigned(StructCtxVal) then StructCtxVal.Free;
  
  Result := nil;
  
  // ✅ F-1d FIX: Semua GetValue → GetValueClone.
  // GetValue returns BORROWED reference ke TValue internal dict.
  // Free pada borrowed ref → dangling di dict → double-free saat dict destructor.
  RawPtrVal := WrapperDict.GetValueClone('__ffi_raw');
  if not Assigned(RawPtrVal) or (RawPtrVal.DataType <> dtPointer) then
  begin
    if Assigned(RawPtrVal) then RawPtrVal.Free;
    errMSG.callerror(155, 'FFI: handle wrapper tidak valid', errMSG.xrow, errMSG.xcol);
  end;
  
  try
    RawPtr := RawPtrVal.PtrVal;
    
    FuncNameVal := WrapperDict.GetValueClone('__ffi_name');
    if Assigned(FuncNameVal) then
      FuncName := FuncNameVal.StrVal
    else
      FuncName := '<unknown>';
    
    SigVal := WrapperDict.GetValueClone('__ffi_sig');
    if not Assigned(SigVal) then
    begin
      errMSG.callerror(152, 'FFI: signature tidak tersimpan di wrapper',
                       errMSG.xrow, errMSG.xcol);
    end;
    Sig := SigVal.StrVal;
    
    ArgCountVal := WrapperDict.GetValueClone('__ffi_argc');
    if Assigned(ArgCountVal) then
      ArgCount := Trunc(ArgCountVal.NumVal)
    else
      ArgCount := Length(RawArgs);
    
    // Validate arg count
    if Length(RawArgs) <> ArgCount then
    begin
      errMSG.callerror(154, Format('FFI: "%s" butuh %d argumen, diberikan %d',
                       [FuncName, ArgCount, Length(RawArgs)]),
                       errMSG.xrow, errMSG.xcol);
    end;    
    
    // Lookup stub
    Stub := LookupFFIStub(Sig);
    if Stub = nil then
    begin
      errMSG.callerror(153,
        'FFI: signature "' + Sig + '" belum di-implementasikan. ' +
        'Huruf: i=Int64 f=Double s=PAnsiChar p=Pointer I=size_t v=void',
        errMSG.xrow, errMSG.xcol);
    end;
    
    // Build arg array
    SetLength(ArgArray, Length(RawArgs));
    for i := 0 to High(RawArgs) do
      ArgArray[i] := RawArgs[i];
    
    // Call stub
    Result := Stub(RawPtr, ArgArray);
  finally
    if Assigned(RawPtrVal) then RawPtrVal.Free;
    if Assigned(FuncNameVal) then FuncNameVal.Free;
    if Assigned(SigVal) then SigVal.Free;
    if Assigned(ArgCountVal) then ArgCountVal.Free;
  end;
end;

function CallFFIStruct(Ctx: TStructCallContext; 
            RawArgs: array of TValue): TValue;
var
  ArgBuffers: array of Pointer;
  ArgPtrs: array of Pointer;
  i, N: Integer;
  RetBuffer: Pointer;
  RetSize: NativeUInt;
  SVal: PNativeStructValue;
begin
  N := Length(Ctx.ArgKinds);
  SetLength(ArgBuffers, N);
  SetLength(ArgPtrs, N);
  RetBuffer := nil;
  RetSize := 0;
  
  try
    for i := 0 to N - 1 do
    begin
      case Ctx.ArgKinds[i] of
        fatInt:
          begin
            GetMem(ArgBuffers[i], 8);
            PInt64(ArgBuffers[i])^ := Trunc(RawArgs[i].NumVal);
            ArgPtrs[i] := ArgBuffers[i];
          end;
        fatFloat:
          begin
            GetMem(ArgBuffers[i], 8);
            PDouble(ArgBuffers[i])^ := RawArgs[i].NumVal;
            ArgPtrs[i] := ArgBuffers[i];
          end;
        fatPointer:
          begin
            ArgBuffers[i] := nil;
            ArgPtrs[i] := RawArgs[i].PtrVal;
          end;
        fatStruct:
          begin
            SVal := GetStructValueFromTValue(RawArgs[i]);
            if SVal = nil then
              raise EScriptRuntimeError.Create(
                'FFI struct call: argumen ke-' + IntToStr(i) + ' bukan struct value valid');
            if SVal^.StructType <> Ctx.StructTypes[i] then
              raise EScriptRuntimeError.Create(
                'FFI struct call: argumen ke-' + IntToStr(i) + 
                ' tipe struct tidak cocok');
            GetMem(ArgBuffers[i], SVal^.StructType^.TotalSize);
            Move(SVal^.Data^, ArgBuffers[i]^, SVal^.StructType^.TotalSize);
            ArgPtrs[i] := ArgBuffers[i];
          end;
      end;
    end;
    
    case Ctx.RetKind of
      frtInt, frtFloat, frtString, frtPointer: RetSize := 8;
      frtVoid: RetSize := 0;
      frtStruct: RetSize := Ctx.ReturnStructType^.TotalSize;
    end;
    
    if RetSize > 0 then
    begin
      GetMem(RetBuffer, RetSize);
      FillChar(RetBuffer^, RetSize, 0);
    end;
    
    if N > 0 then
      fp_ffi_call(Ctx.CifPtr, Ctx.RawFunc, RetBuffer, @ArgPtrs[0])
    else
      fp_ffi_call(Ctx.CifPtr, Ctx.RawFunc, RetBuffer, nil);
    
    case Ctx.RetKind of
      frtInt:     Result := TValue.CreateNum(PInt64(RetBuffer)^);
      frtFloat:   Result := TValue.CreateNum(PDouble(RetBuffer)^);
      frtPointer: Result := TValue.CreatePtr(PPointer(RetBuffer)^);
      frtString:  Result := TValue.CreateStr(
                    PAnsiCharToVMStr(PAnsiChar(PPointer(RetBuffer)^)));
      frtVoid:    Result := TValue.CreateNull;
      frtStruct:
        begin
          New(SVal);
          SVal^.Magic := STRUCT_VALUE_MAGIC;
          SVal^.StructType := Ctx.ReturnStructType;
          GetMem(SVal^.Data, Ctx.ReturnStructType^.TotalSize);
          Move(RetBuffer^, SVal^.Data^, Ctx.ReturnStructType^.TotalSize);
          
          if Assigned(GStructLock) and Assigned(GStructValueRegistry) then
          begin
            GStructLock.Acquire;
            try
              GStructValueRegistry.Add(SVal);
            finally
              GStructLock.Release;
            end;
          end;
          
          Result := TValue.CreatePtr(SVal);
        end;
    else
      Result := TValue.CreateNull;
    end;
  finally
    for i := 0 to N - 1 do
      if ArgBuffers[i] <> nil then FreeMem(ArgBuffers[i]);
    if RetBuffer <> nil then FreeMem(RetBuffer);
  end;
end;

procedure InitFFIDLLNatives(DLLInst: TInstanceValue; Env: TSymbolTable);
begin
  // Lazy init globals
  if not Assigned(GDLLRegistryLock) then
  begin
    GDLLRegistry := TStringList.Create;
    GDLLRegistry.Sorted := True;
    GDLLRegistry.Duplicates := dupIgnore;
    GDLLRegistryLock := TCriticalSection.Create;
  end;
  if not Assigned(FFIModuleWhitelist) then
    FFIModuleWhitelist := TStringList.Create;
  if not Assigned(GStructCallLock) then
  begin
    GStructCallRegistry := TStructCallMap.Create;
    GStructCallRegistry.Sorted := True;
    GStructCallLock := TCriticalSection.Create;
  end;

  // ─── dll.* methods ───
  if Assigned(DLLInst) then
  begin
    DLLInst.Members.DefineVar('load',    TValue.CreateNative(@Native_DLL_Load));
    DLLInst.Members.DefineVar('func',    TValue.CreateNative(@Native_DLL_Func));
    DLLInst.Members.DefineVar('symbol',  TValue.CreateNative(@Native_DLL_Symbol));
    DLLInst.Members.DefineVar('close',   TValue.CreateNative(@Native_DLL_Close));
    DLLInst.Members.DefineVar('isValid', TValue.CreateNative(@Native_DLL_IsValid));
    DLLInst.Members.DefineVar('path',    TValue.CreateNative(@Native_DLL_Path));
  end;

  // ─── Top-level natives ───
  if Assigned(Env) then
  begin
    Env.DefineVar('loadPlugin',  TValue.CreateNative(@Native_LoadPlugin), true);
    Env.DefineVar('loadFileDLL', TValue.CreateNative(@Native_LoadFileDLL), true);
    Env.DefineVar('loadFFITyped', TValue.CreateNative(@Native_LoadFFITyped), true);
  end;
end;

procedure ShutdownFFIDLL;
var
  i: Integer;
begin
  if Assigned(GDLLRegistryLock) then
  begin
    GDLLRegistryLock.Acquire;
    try
      if Assigned(GDLLRegistry) then
      begin
        for i := 0 to GDLLRegistry.Count - 1 do
          if Assigned(GDLLRegistry.Objects[i]) then
            TDLLRegistryEntry(GDLLRegistry.Objects[i]).Free;
        GDLLRegistry.Clear;
      end;
    finally
      GDLLRegistryLock.Release;
    end;
    if Assigned(GDLLRegistry) then
    begin
      try GDLLRegistry.Free; except end;
      GDLLRegistry := nil;
    end;
    try GDLLRegistryLock.Free; except end;
    GDLLRegistryLock := nil;
  end;

  if Assigned(GStructCallLock) then
  begin
    GStructCallLock.Acquire;
    try
      if Assigned(GStructCallRegistry) then
      begin
        for i := 0 to GStructCallRegistry.Count - 1 do
          if Assigned(GStructCallRegistry.Data[i]) then
            GStructCallRegistry.Data[i].Free;
        GStructCallRegistry.Clear;
      end;
    finally
      GStructCallLock.Release;
    end;
    if Assigned(GStructCallRegistry) then
    begin
      try GStructCallRegistry.Free; except end;
      GStructCallRegistry := nil;
    end;
    try GStructCallLock.Free; except end;
    GStructCallLock := nil;
  end;

  if Assigned(FFIModuleWhitelist) then
  begin
    try FFIModuleWhitelist.Free; except end;
    FFIModuleWhitelist := nil;
  end;
end;

initialization
  pascak_engine.RegisterFFIDLLNatives := @InitFFIDLLNatives;
  pascak_engine.ShutdownFFIDLLHook := @ShutdownFFIDLL;

finalization
  ShutdownFFIDLL;
end.