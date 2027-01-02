unit pascak_engine;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  {$IFDEF UNIX}
    cthreads, BaseUnix,
  {$ENDIF}
  {$IFDEF WINDOWS}
    Windows,
  {$ENDIF}
  Classes, SysUtils, fgl, contnrs, StrUtils,
  math, syncobjs, dateutils,dynlibs, TypInfo,
  fpjson, jsonparser,
  sha1, regexpr,base64,md5,
  sqldb, sqlite3conn, sqlite3dyn, db,
  
  pascak_net,
  pascak_proc,
  pascak_http,
  pascak_fs,
  pascak_tls,
  pascak_h2,
  pascak_h2_hpack,
  pascak_h2_conn,
  pascak_websocket,
  paszlib,
  pascak_wsevloop,
  pascak_pkg,
  pascak_pkg_registry,
  
  pascak_allocation_types,
  pascak_ast_base,
  pascak_ast_function,
  //pascak_ast_function_types,
  pascak_ast_nodes,
  pascak_constset,
  pascak_crypto_types,
  pascak_debug_types,
  pascak_engine_constants,
  pascak_error_messages,
  pascak_exception_types,
  pascak_ffi_types,
  pascak_lexer,
  pascak_lint_types,
  pascak_local_var_types,
  pascak_memory_types,
  pascak_native_struct_types,
  pascak_obfuscation,
  pascak_profiler_types,
  pascak_string_utils,
  pascak_test_context,
  pascak_test_types,
  pascak_token,
  pascak_vm_instruction_types,
  pascak_opcode_names,
  pascak_profiling,
  pascak_runtime_types,
  pascak_runtime_globals,
  pascak_gc_base,
  pascak_struct_call_context,
  pascak_profiler,
  pascak_dll_context,
  pascak_error_handler,
  pascak_alloc_tracker,
  pascak_worker_queue,
  pascak_sqlite_setup,
  pascak_file_io_helpers,
  pascak_timing,
  pascak_formatter,
  pascak_package_resolver,
  pascak_sandbox,
  
  pascak_native_types,
  pascak_result_types;

type
  
  { Compatibility alias: result definition now lives in pascak_result_types. }
  TPascakResult = pascak_result_types.TPascakResult;

  { Compatibility aliases: native value definitions now live in pascak_native_types. }
  TNativeValueKind = pascak_native_types.TNativeValueKind;
  TNativeValue = pascak_native_types.TNativeValue;
  TNativeValueArray = pascak_native_types.TNativeValueArray;
  TPascakNativeFunc = pascak_native_types.TPascakNativeFunc;

  TVMFunction         = class;
  TValue              = class;
  TSymbolTable        = class;
  TChunk              = class;
  TValueList          = class;
  TWorkerThread       = class;
  TEventLoop          = class;
  TNativeEventEmitter = class;
  TWorkerPool         = class;
  TVM                 = class;
  TDebugServer        = class;
  TEngineContext      = class;
  TDictValue          = class;

  { Compatibility aliases: bytecode definitions live in pascak_vm_instruction_types. }
  TVMOpCode           = pascak_vm_instruction_types.TVMOpCode;
  TInstruction        = pascak_vm_instruction_types.TInstruction;
  PInstruction        = pascak_vm_instruction_types.PInstruction;

  TValueArray         = array of TValue;
  { Compatibility aliases: AES data structures live in pascak_crypto_types. }
  TAESBlock           = pascak_crypto_types.TAESBlock;
  TAESKey             = pascak_crypto_types.TAESKey;

  TNativeRoutine      = function(Args: TObjectList; CallEnv: TSymbolTable): TValue; 
  TVMExecutionHook    = function(SenderVM: TObject; InstructionCount: Int64; ExecTimeMs: QWord): Boolean of object;
  TDictMap            = specialize TFPGMap<string, TValue>;
  TValueMap           = TDictMap;
  TMethodMap          = specialize TFPGMap<string, TVMFunction>; // UBAH INI
  TIntList            = specialize TFPGList<Integer>;
  TCloneMap           = specialize TFPGMap<Pointer, TValue>;
  TEventBusMap        = specialize TFPGMap<string, TValueList>;
  TWorkerMap          = specialize TFPGMap<string, TWorkerThread>; 
  TValueListBase      = specialize TFPGObjectList<TValue>;
  TStringNodeMap      = specialize TFPGMap<string, TNode>;
  TScopeList          = specialize TFPGObjectList<TStringNodeMap>;
  TCSECacheMap        = specialize TFPGMap<string, string>;
  TVarDependencyMap   = specialize TFPGMap<string, TStringList>; // Peta Reverse Lookup
  TNativeBuiltInProc  = function(TargetObj: TValue; const Args: array of TValue): TValue;
  TBuiltInMethodMap   = specialize TFPGMap<string, TNativeBuiltInProc>;
  TPluginRegisterFunc = function(Env: Pointer): Boolean; cdecl;
  TConstLookupMap     = specialize TFPGMap<string, Integer>;
  TStructCallMap      = specialize TFPGMap<PtrUInt, TStructCallContext>;

  { Compatibility aliases: native buffer and struct layouts live in pascak_native_struct_types. }
  PNativeBuffer       = pascak_native_struct_types.PNativeBuffer;
  TNativeBuffer       = pascak_native_struct_types.TNativeBuffer;
  TStructField        = pascak_native_struct_types.TStructField;
  PNativeStructType   = pascak_native_struct_types.PNativeStructType;
  TNativeStructType   = pascak_native_struct_types.TNativeStructType;
  PNativeStructValue  = pascak_native_struct_types.PNativeStructValue;
  TNativeStructValue  = pascak_native_struct_types.TNativeStructValue;
  TAESContext         = pascak_crypto_types.TAESContext;

  { --- 1. ENUMERASI & TIPE DATA --- }
  { Compatibility aliases: shared runtime classifications live in pascak_runtime_types. }
  TTypeKind           = pascak_runtime_types.TTypeKind;
  TGCState            = pascak_runtime_types.TGCState;
  TVMState            = pascak_runtime_types.TVMState;
  TDebugStepMode      = pascak_runtime_types.TDebugStepMode;
  TFFIArgType         = pascak_runtime_types.TFFIArgType;
  TFFIRetType         = pascak_runtime_types.TFFIRetType;
  TFFIArgTypeArray    = pascak_runtime_types.TFFIArgTypeArray;
  TEventTaskType      = pascak_runtime_types.TEventTaskType;
  TStructFieldKind    = pascak_runtime_types.TStructFieldKind;
  TWSClientState      = pascak_runtime_types.TWSClientState;
  TFormatBlockKind    = pascak_runtime_types.TFormatBlockKind;

  { FFI declarations now provided by pascak_ffi_types. }
  
  { Compatibility aliases: low-level memory types live in pascak_memory_types. }
  PInlineCache        = pascak_memory_types.PInlineCache;
  TInlineCache        = pascak_memory_types.TInlineCache;
  PArenaBlock         = pascak_memory_types.PArenaBlock;
  TArenaBlock         = pascak_memory_types.TArenaBlock;

  PDictItem = ^TDictItem;
  TDictItem = record
    Key: string;
    Hash: Cardinal;
    Value: TValue;
    Next: PDictItem;
  end;  
  PEventTask = ^TEventTask;
  TEventTask = record
    TaskType: TEventTaskType;
    CallbackFunc: TValue;  // Objek fungsi yang akan dieksekusi
    Payloads: TValueList;  // Data argumen atau payload dari jaringan (Non-GC)
    TriggerTime: QWord;    // Waktu target eksekusi (Timestamp OS)
    IntervalMs: QWord;     // Jeda waktu untuk Interval
    IsActive: Boolean;
    TimerID: Int64;
  end;
  PHashItem = ^THashItem;
  THashItem = record
    Key: string;
    Hash: Cardinal;
    Value: TValue;
    Next: PHashItem;
  end;
  PPerThreadCacheSlot = ^TPerThreadCacheSlot;
  TPerThreadCacheSlot = record
    VarName: string;          // Validasi cache
    CachedItem: PHashItem;    // Pointer ke hash entry
    TypeDef: Pointer;         // Untuk method cache (CacheTypeDef)
    PropIndex: Integer;       // Untuk method cache (CacheIdx)
    Valid: Boolean;           // Flag validitas
    GVarName: string;         // Nama variabel yang di-cache
    GItem: PHashItem;         // Pointer ke entry di root env
    GRoot: Pointer;           // Pointer ke root env (TSymbolTable*)
    GGen: LongWord;           // Snapshot generation saat cache diisi
    GValid: Boolean;          // Flag validitas
  end;  
  TVMParamDef = record
    Name: string;
    DefaultChunk: TChunk; // Chunk mandiri untuk evaluasi nilai default parameter
  end;  
  PCallFrame = ^TCallFrame;
  TCallFrame = record
    FuncValue: TValue;
    
    Chunk: TChunk;      // Shortcut ke Bytecode fungsi ini
    IP: Integer;        // Instruction Pointer
    BaseSlot: Integer;  // Titik dasar variabel lokal di Stack VM
    Env: TSymbolTable;  // Closure/Lexical Environment — DI-RELEASE oleh frame
    BaseLockDepth: Integer;
  end;
  { TExceptionHandler is defined in pascak_exception_types. }
  PWorkerTask = ^TWorkerTask;
  TWorkerTask = record
    FuncVal: TValue;
    ArgsVal: TValue;
    Callback: TValue; // Dipanggil ketika task selesai
  end;
{ v1.4.1: hot-reload watcher — multi-file + directory support }
type
  THotWatchFile = record
    Path: string;
    InitialAge: LongInt;
    InitialSize: Int64;
    IsSource: Boolean;
  end;
  
  EScriptUserThrow    = class(Exception)
  public
    ThrownValue: TValue;
    constructor Create(AValue: TValue);
    destructor Destroy; override;
  end;
  
  TDeadCodeAnalyzer = class
  private
    FScopes: TScopeList;
    FGlobalEnv: TSymbolTable;
    FFuncScopeStack: TIntList;
    procedure PushScope;
    procedure PopScope;
    procedure PushFuncScope;
    procedure PopFuncScope;
    procedure DeclareSymbol(const Name: string; Node: TNode);
    procedure MarkUsed(const Name: string; ErrNode: TNode);
    procedure MarkUsedIfExists(const Name: string);
  public
    constructor Create(AGlobalEnv: TSymbolTable);
    destructor Destroy; override;
    procedure Analyze(Node: TNode);
  end;
  
  TDictValue = class (TGCManagedObject)
  private
    FBuckets: array of PDictItem;
    FCount: Integer;
    FCapacity: Integer;
    
    procedure Resize;
  public
    FLock: TCriticalSection;
    
    constructor Create;
    destructor Destroy; override;
    
    procedure Retain; override;
    procedure Release; override;
    procedure Mark; override;
    procedure ClearReferences; override; 
    
    procedure SetValue(const AKey: string; AVal: TValue);
    function GetValue(const AKey: string): TValue;
    function GetValueClone(const AKey: string): TValue;
    function HasKey(const AKey: string): Boolean;
    procedure Remove(const AKey: string);
    procedure Clear;
    
    // ✅ FIX P1.2: Atomic compound assignment
    //    Mengembalikan nilai baru (hasil compound), dan meng-update dict
    function CompoundAssign(const AKey: string; const Op: string; 
                            NewVal: TValue; out OldVal: TValue): TValue;
    
    function GetKeys: TStringArray;
    function GetValues: TValueList;
    
    property Count: Integer read FCount;
  end;

  TCachedModule = class
  public
    FilePath: string;
    ExportedData: TDictValue;
    constructor Create(const APath: string; ADict: TDictValue);
    destructor Destroy; override;
  end;

  TModuleMap = specialize TFPGMap<string, TCachedModule>;
  TModuleManager = class
  private
    FCache: TModuleMap;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    function TryGetModule(const APath: string; out OutDict: TDictValue): Boolean;
    procedure AddModule(const APath: string; ADict: TDictValue);
    procedure MarkCacheRoots; // Wajib dipanggil oleh GC Phase 2
  end;
  
  TPascakEngine = class
  private
    FGlobalEnv: TSymbolTable;
    FEventLoop: TEventLoop;
    FWorkerPool: TWorkerPool;
    FEventEmitter: TNativeEventEmitter;
    FModuleManager: TModuleManager;
    FDebugServer: TDebugServer; 
    FProfiler: TProfiler;               // ✨ PHASE 6
    FAllocTracker: TAllocationTracker;   // ✨ PHASE 6
    FContext: TEngineContext;            // ✨ PHASE 6
    FMemQuota: Int64;
    FMaxExecTimeMs: QWord;
    FMaxInstructions: Int64;
    FObfuscateCache: Boolean;
    FIsRunning: Boolean;
    FIsShuttingDown: Boolean;
    
    procedure InitializeRuntime;
    procedure TeardownRuntime;
    function CompileSource(const Source, SourceName: string): TChunk;
    function ExecuteChunk(Chunk: TChunk; OutVM: TVM): TValue;
    procedure SetDebugEnabled(Enabled: Boolean);   // ✅ D-1
  public
    constructor Create;
    destructor Destroy; override;
    
    // Configuration
    procedure SetMemoryQuota(Bytes: Int64);
    procedure SetMaxExecutionTime(Ms: QWord);
    procedure SetMaxInstructions(Count: Int64);
    procedure SetObfuscateCache(Enabled: Boolean);   // ✨ PHASE 6
    
    // host-level exec policy
    procedure SetExecPolicy(const Config: TValue);
    procedure SetExecPolicyFromJson(const JsonStr: string);
    procedure LockExecPolicy;   // script tidak bisa override lagi

    // Extension
    procedure RegisterNative(const Name: string; Func: TNativeRoutine);
    procedure RegisterValue(const Name: string; Val: TValue);
    procedure RegisterModule(const Path, Source: string);
    
    // Execution
    function ExecuteString(const Source: string; 
                           const SourceName: string = '<eval>'): TValue;
    function ExecuteFile(const Path: string): TValue;
    function CallFunction(const Name: string; 
              const Args: array of TValue): TValue;
    
    // Cache
    function LoadOrCompile(const SourcePath: string; 
              out CacheHit: Boolean): TChunk;
    
    // Event loop
    procedure RunEventLoop;
    procedure Shutdown;
    
    // Diagnostics
    function GetMemoryUsage: Int64;
    function GetActiveVMs: Integer;
    function GetGCStats: string;
    
    // Access
    property GlobalEnv: TSymbolTable read FGlobalEnv;
    property ModuleManager: TModuleManager read FModuleManager;
    property EventEmitter: TNativeEventEmitter read FEventEmitter;
    property Context: TEngineContext read FContext;   // ✨ PHASE 6
  end;
  
  TDebugServer = class
  private
    FInput: THandleStream;  
    FOutput: THandleStream; 
    FBreakpoints: array of TDebugBreakpoint;
    FBreakpointCount: Integer;
    FStepMode: TDebugStepMode;
    FStepOverFrameDepth: Integer;
    FSequence: Integer;
    FActiveVM: TVM;
    FIsStopped: Boolean;
    FIsPaused: Boolean;
    FLock: TCriticalSection;
    FEnabled: Boolean;
    FStopReason: string;
    
    // ✅ TAHAP D-1: fields untuk DAP
    FLastSeq: Integer;               // seq terakhir yang diterima
    FIsDraining: Boolean;            // true selama menunggu configurationDone
    
    // ✅ D-1: helper internal
    function ReadMessage(out Seq: Integer; out Method: string; 
                out Params: TJSONObject): Boolean;
    procedure WriteMessage(const JSONStr: string);
    procedure SendEvent(const EventName: string; Body: TJSONObject);
    procedure SendResponse(const RequestSeq: Integer; const Command: string; 
                Success: Boolean; Body: TJSONObject; const ErrMsg: string = '');
    function BreakpointAt(const FileName: string; Line: Integer): Integer;
    procedure HandleRequest(const Cmd: string; Params: TJSONObject; 
                RequestSeq: Integer);
    
    // ✅ D-1: DAP handlers
    procedure HandleStackTrace(Params: TJSONObject; RequestSeq: Integer);
    procedure HandleScopes(Params: TJSONObject; RequestSeq: Integer);
    procedure HandleVariables(Params: TJSONObject; RequestSeq: Integer);
    procedure HandleEvaluate(Params: TJSONObject; RequestSeq: Integer);
    procedure HandleThreads(Params: TJSONObject; RequestSeq: Integer);
    
    // ✅ D-1: helpers
    function GetFrameByDapId(DapFrameId: Integer): Integer;  // → internal frame idx
    function TValueToDAPVariable(const Name: string; Val: TValue): TJSONObject;
    function FormatFrameName(FrameIdx: Integer): string;
  public
    constructor Create;
    destructor Destroy; override;
    
    procedure Start;                    // handshake + siap
    procedure Stop;
    procedure PollDebugger(VM: TVM; Line: Integer);
    procedure ReportStackFrame(VM: TVM);
    
    property Enabled: Boolean read FEnabled;
    property IsStopped: Boolean read FIsStopped;
    property IsPaused: Boolean read FIsPaused;
    property StepMode: TDebugStepMode read FStepMode write FStepMode;
  end;

  TEngineContext = class
  public  
    FEngineMagic: Cardinal; 
    FRefCount: LongInt;  
    AllocationCounter: Int64;      // per-engine
    GCTickThreshold: Int64;         // adaptif
    LastGCTime: QWord;
    
    // Owner
    OwnerEngine: TObject;
    
    // Core
    GlobalEnv: TSymbolTable;
    ModuleManager: TModuleManager;
    
    // Concurrency
    EventLoop: TEventLoop;
    WorkerPool: TWorkerPool;
    EventEmitter: TNativeEventEmitter;
    Workers: TWorkerMap;
    
    // Diagnostics
    DebugServer: TDebugServer;
    Profiler: TProfiler;
    AllocTracker: TAllocationTracker;
    
    // Resources
    SQLiteConnections: TObjectList;
    LoadedDLLs: TList;
    DMAPointers: TList;
    
    // Memory budget (per-engine)
    MemQuota: Int64;
    MemUsage: Int64;
    
    // Module cache
    ModuleCache: TModuleMap;
    
    // Shutdown
    FShuttingDown: Boolean;
    FIsTearingDown: Boolean; 
    
    // Key untuk obfuscation (per-engine)
    ObfuscationKey: string;
    
    // kalau True, script tidak boleh override exec policy
    ExecScriptPolicyLocked: Boolean;
    
    // ✨ PHASE 8: Per-engine GC & Arena
    Gen0Objects: TList;             // GC Gen0 (young objects)
    Gen1Objects: TList;             // GC Gen1 (survivors)
    ZombieQueue: TList;             // Object menunggu ClearReferences
    ArenaBlocks: PArenaBlock;       // Linked list blok arena untuk TValue alloc
    GCLock: TCriticalSection;       // Per-engine GC mutex
    MemLock: TCriticalSection;      // Per-engine memory mutex
    ZombieLock: TCriticalSection;   // Per-engine zombie mutex
    ArenaLock: TCriticalSection;    // Per-engine arena mutex
    IsGCRunning: LongInt;           // Flag GC per-engine
    
    CurrentArenaBlock: PArenaBlock;
    CurrentArenaBumpPtr: PByte;
    CurrentArenaBumpEnd: PByte;
    
    constructor Create;
    destructor Destroy; override;

    procedure Retain;
    procedure Release;

    // Memory budget API
    function AllocateQuota(Size: Int64): Boolean;
    procedure FreeQuota(Size: Int64);
    
    // ✨ PHASE 8: GC API
    procedure RegisterGCObject(Obj: TObject);
    procedure UnregisterGCObject(Obj: TObject);
    function AllocateFromArena(Size: Integer): Pointer;
  end;
  
  TScriptThread = class(TThread)
  private
    FOwnerContext: TEngineContext;
    FFuncVal: TValue;
    FArgsVal: TValue;
    FThreadEnv: TSymbolTable;
    FThreadVM: TVM;
    FThreadChunk: TChunk;
    FScriptFileName: string; 
    
  protected
    procedure Execute; override;
  public
    constructor Create(AFunc: TValue; AArgs: TValue;
      ABaseEnv: TSymbolTable; AContext: TEngineContext = nil;
      const AScriptFileName: string = '');                
    destructor Destroy; override;
  end;
  
  TTypeDefinition = class
  private
    FRefCount: Integer;
  public
    Name: string;
    Kind: TTypeKind;
    Methods: TMethodMap;
    Fields: TStringList;
    constructor Create(AName: string; AKind: TTypeKind);
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;

  TInstanceValue = class(TGCManagedObject)
  public
    Definition: TTypeDefinition;
    Members: TSymbolTable;
   
    constructor Create(ADef: TTypeDefinition);
    destructor Destroy; override;
    procedure Retain; override;
    procedure Release; override;
    procedure Mark; override;
    procedure ClearReferences; override; 
  end;

  TValueList = class(TGCManagedObject)
  private
    FList: TValueListBase; // Menyimpan list di dalam kelas, bukan mewarisinya
  public
    FLock: TCriticalSection;
    
    constructor Create(zFreeObjects: Boolean = True);
    destructor Destroy; override;
    
    procedure Retain; override;
    procedure Release; override;
    procedure Mark; override;
    procedure ClearReferences; override;
    
    // Delegasi metode list yang sering dipakai VM
    procedure Add(V: TValue); inline;
    procedure Delete(Index: Integer); inline;
    procedure Clear; inline;
    procedure Exchange(Index1, Index2: Integer); inline;
    function GetItem(Index: Integer): TValue; inline;
    procedure SetItem(Index: Integer; V: TValue); inline;
    function GetCount: Integer; inline;
    procedure SetCapacity(NewCap: Integer); inline;
    function GetCapacity: Integer; inline;
    procedure AddUnlocked(V: TValue); inline;

    property Items[Index: Integer]: TValue read GetItem write SetItem; default;
    property Count: Integer read GetCount;
    property Capacity: Integer read GetCapacity write SetCapacity;
  end;
  
  TValue = class
  private
    FDataType: TDataType;
    FNumVal: Double;
    FStrVal: string;
    FBoolVal: Boolean;
    FPtrVal: Pointer;
    FObjVal: TInstanceValue; 
    FArrayVal: TValueList;   
    FFuncVal: TVMFunction;
    FClosureEnv: TSymbolTable; //Menyimpan environment saat fungsi dibuat
    FClassDefVal: TTypeDefinition;
    FNativeFunc: TNativeRoutine; 
    FDictVal: TDictValue;
    FBoundSelf: TValue;
    FDLLVal: TDLLContext;   
  public
    constructor CreateNull; 
    constructor CreateNum(N: Double);
    constructor CreateStr(const S: string);
    constructor CreateBool(B: Boolean);
    constructor CreatePtr(P: Pointer);    
    constructor CreateArray(Arr: TValueList); 
    constructor CreateObj(Obj: TInstanceValue); 
    constructor CreateFunc(AFunc: TVMFunction; AClosure: TSymbolTable = nil; ABoundSelf: TValue = nil);
    constructor CreateClassDef(ADef: TTypeDefinition);
    constructor CreateNative(AFunc: TNativeRoutine);
    constructor CreateDict(ADict: TDictValue); 
    constructor CreateDLL(ACtx: TDLLContext);   
    destructor Destroy; override;
    
    function IsTrue: Boolean;
    function Clone: TValue;
    function DeepClone(Visited: TCloneMap = nil; Depth: Integer = 0): TValue;
    procedure Mark;
    class function NewInstance: TObject; override;
    procedure FreeInstance; override;
    
    property DataType: TDataType read FDataType;
    property NumVal: Double read FNumVal;
    property StrVal: string read FStrVal;
    property BoolVal: Boolean read FBoolVal;
    property PtrVal: Pointer read FPtrVal;
    property ArrayVal: TValueList read FArrayVal;
    property FuncVal: TVMFunction read FFuncVal;
    property ObjVal: TInstanceValue read FObjVal;
    property ClassDefVal: TTypeDefinition read FClassDefVal;
    property NativeFunc: TNativeRoutine read FNativeFunc; 
    property ClosureEnv: TSymbolTable read FClosureEnv; 
    property DictVal: TDictValue read FDictVal;
    property BoundSelf: TValue read FBoundSelf; 
    property DLLVal: TDLLContext read FDLLVal;  
  end;

  TSymbolTable = class (TGCManagedObject)
  private
    FBuckets: array of PHashItem;
    FCount: Integer;
    FCapacity: Integer;
    FConsts: TConstSet;       // ✨ PHASE 2: dari TStringList → TConstSet
    FParent: TSymbolTable;
    FContext: TEngineContext;
    FGeneration: LongWord;
    
    procedure Resize; 
  public
    FLock: TCriticalSection;
  
    constructor Create(AParent: TSymbolTable = nil);
    destructor Destroy; override;
    procedure Retain; override;   
    procedure Release; override;  
    procedure Mark; override;
    procedure ClearReferences; override; 
    
    procedure DefineVar(Name: string; Val: TValue; IsConst: Boolean = False);
    procedure DefineOrReplaceVar(Name: string; Val: TValue; IsConst: Boolean = False);
    procedure AssignVar(Name: string; Val: TValue);
    function GetVar(Name: string): TValue;
    function GetGlobal: TSymbolTable;
    function HasVar(Name: string): Boolean;
    procedure ClearMap;
    function GetExportedDict: TDictValue;
    
    function FindLocalEntry(const Name: string; ForWrite: Boolean = False): PHashItem;
    function AtomicAddNumeric(const Name: string; Delta: Double): Boolean;
    function GetVariableNames(IncludeInternal: Boolean = False): TStringArray;
    
    property Generation: LongWord read FGeneration;
    property Context: TEngineContext read FContext write FContext;  
  end;

  TLiteralNode = class(TNode)
  public
    Val: TValue;
    constructor Create(AVal: TValue);
    destructor Destroy; override;
  end;

  TCSEOptimizer = class
  private
    FExprCache: TCSECacheMap;
    FVarDeps: TVarDependencyMap; 
    FTempCount: Integer;
    
    function HashPureExpression(Node: TNode; DepVars: TStringList): string;
    function IsPure(Node: TNode): Boolean;
    procedure InvalidateCache(const VarName: string);
    procedure RegisterDependencies(const HashStr: string; DepVars: TStringList);
    function HasSideEffect(Node: TNode): Boolean;
    
    // ✅ TAHAP B — B-1: Pre-count ekspresi untuk threshold CSE
    procedure CountExpressions(Block: TBlockNode; var Counts: TStringList);
  public
    constructor Create;
    destructor Destroy; override;
    procedure OptimizeBlock(Block: TBlockNode);
  end;

  TFFIWrappedFunc = class
  public
    RawFunc: Pointer;
    ArgTypes: array of TFFIArgType;
    RetType: TFFIRetType;
    FuncName: string;
    ArgCount: Integer;
  end;
  
  TParser = class
  private
    FLexer: TLexer;
    FCurrToken: TToken;
    FParseDepth: Integer; 
    
    procedure Eat(ATyp: TTokenType);
    function ParseComparison: TNode; 
    function ParseLogicalAnd: TNode; // FIX: Pemisahan level prioritas
    function ParseNullCoalesce: TNode; // ?? null-coalescing
    function ParseLogicalOr: TNode;  // FIX: Pemisahan level prioritas
    function ParseExpression: TNode;
    function ParseMathExpr: TNode;
    function ParseTerm: TNode;
    function ParseFactor: TNode;
    function ParseIf: TNode;
    function ParseWhile: TNode; 
    function ParseFunctionDecl(IsStructMethod: Boolean = False): TFunctionNode; 
    function ParseStatement: TNode;
    function ParseStructDecl(IsRecord: Boolean): TClassDeclNode;
    function ParseFStringContent(const AStr: string): TNode; // <-- TAMBAHAN BARU
    function ParseCase: TNode;
    procedure ParsePattern(const Prefix: string; IsObj: Boolean;
      Names, LeafNames, RestFlags: TStringList; Defaults: TList);
    function OptimizeBinaryOp(L: TNode; Op: TOpKind; R: TNode): TNode;
    function OptimizeUnaryOp(AOp: string; AExpr: TNode): TNode;

  public
    constructor Create(ALexer: TLexer);
    function ParseBlock(EndToken: TTokenType = ttEOF): TBlockNode;
    function ParseMainProgram: TBlockNode;
    function ParseTernary: TNode; 
  end;

  TChunk = class
  public
    Code: array of TInstruction;
    Lines: array of Integer; 
    Cols: array of Integer;
    CodeCount: Integer;
    CurrentLine: Integer;  
    CurrentCol: Integer;
    Constants: TValueListBase; 
    FConstLookup: TConstLookupMap; 
    VarNames: TStringList; 
    LocalNames: TStringList;
    SourceFile: string;
    // ✅ FIX P1.8: RefCount untuk tracking active users
    FActiveUses: LongInt;

    FCode: array of Byte;
    FInlineCaches: array of TInlineCache; // Menyimpan Cache paralel dengan Instruction Pointer (IP)
    
    constructor Create;
    destructor Destroy; override;
    
    function AddInstruction(Op: TVMOpCode; Operand: Integer = 0; Operand2: Integer = 0): Integer;
    function GetIC(IP: Integer): PInlineCache; inline;
    function AddConstant(Val: TValue): Integer;
    function AddVarName(const Name: string): Integer;
    
    procedure SaveToStream(S: TStream; Obfuscate: Boolean = False);   // ✨ PHASE 5
    procedure LoadFromStream(S: TStream; IsObfuscated: Boolean = False);  // ✨ PHASE 5
    procedure SaveToFile(const FileName: string; Obfuscate: Boolean = False);   // ✨ PHASE 5
    procedure LoadFromFile(const FileName: string);
    procedure OptimizeBytecode;
    // ✨ BARU: Increment/decrement saat chunk dieksekusi
    procedure AcquireUse;
    procedure ReleaseUse;
    function IsInUse: Boolean;    
    procedure MarkConstants;
  end;

  TCompiler = class
  private
    FChunk: TChunk;
    FBreakJumps, FContinueJumps: TObjectList; 
    FLoopLocalCounts: TIntList;               
    FCompileDepth: Integer;
    FNodeStack: array[0..MAX_CALL_STACK - 1] of TNode; 
    
    // Pelacakan Kedalaman Try-Catch untuk Loop
    FLoopTryDepths: TIntList; 
    FTryDepth: Integer;       
    
    FLoopLockDepths: TIntList;
    FCompLockDepth: Integer;
    
    // Static Array pre-allocated di dalam instance class
    FLocals: array[0..STACK_MAX - 1] of TLocalVar;
    FLocalCount: Integer;
    FScopeDepth: Integer;

    FDeferredNodes: TObjectList; // List dari TObjectList untuk menampung node per scope
    FLoopScopeDepths: TIntList;  // Mengetahui batas kedalaman loop untuk Break/Continue
    FPrevCompiler: TCompiler;
    FPrevCompileTraceCallback: TCompileTraceGetter;   

    procedure CompileError(Code: Integer; const Msg: string; Node: TNode; IsStatement: Boolean);
    procedure BeginScope;
    procedure EndScope(KeepResult: Boolean = False);
    procedure AddLocal(const Name: string; AIsConst: Boolean = False);
    function ResolveLocal(const Name: string): Integer;
    procedure PatchLoopJumps(ContinueTarget: Integer);
    function HasActiveDefers: Boolean;
    function TryEmitSumArrayIndex(AssignNode: TAssignmentNode; 
        SumLocalIdx: Integer;out Emitted: Boolean): Boolean;
    function TryEmitAddLocalLocal(AssignNode: TAssignmentNode;
        TargetLocalIdx: Integer; out Emitted: Boolean): Boolean;
    function TryEmitIncrGlobal(AssignNode: TAssignmentNode;
        TargetLocalIdx: Integer; out Emitted: Boolean): Boolean;
    function TryEmitAddLocalConst(AssignNode: TAssignmentNode;
        TargetLocalIdx: Integer; out Emitted: Boolean): Boolean;
          
  public
    constructor Create;
    destructor Destroy; override;
    
    procedure BeginLoopTracking;
    procedure EndLoopTracking;
    procedure Compile(Node: TNode; IsStatement: Boolean = False); 
    function GenerateCompileTrace: string; 
    property Chunk: TChunk read FChunk;
  end;
  
  TVM = class
  private
    FStack: array[0..STACK_MAX - 1] of TValue;
    FEnv: TSymbolTable; 
    FExceptions: array[0..31] of TExceptionHandler; 
    FExceptionCount: Integer;
    FLockDepth: Integer;
    FStackLock: TCriticalSection;
    FStackLockEnabled: Boolean;  { v1.10.4: skip lock when env opt-in }
    FContext: TEngineContext; 
    
    FMaxExecTimeMs: QWord;
    FMaxInstructions: Int64;
    FOnExecutionHook: TVMExecutionHook;
  
    FState: TVMState;
    FTop: Integer;
    FFrameCount: Integer;
    FFrames: array[0..MAX_CALL_STACK - 1] of TCallFrame;
    FStartTime: QWord;
    FInstructionCount: Int64;
    
    // ✨ FIX P1.8: Per-thread inline cache — TIDAK di-share antar VM instance
    FGlobalCache: array of TPerThreadCacheSlot;
    
    // ✅ TAHAP A — BUG-1: Track semua chunk yang sudah AcquireUse
    //    agar bisa di-ReleaseUse dengan benar di Destroy.
    FActiveChunks: TList;
    
    // ✅ TAHAP A — BUG-5: Flag untuk mencegah overwrite Result
    //    yang sudah di-set oleh opcHalt.
    FHasResult: Boolean;
    
    procedure Push(Val: TValue); inline;
    function Pop: TValue; inline;
    function GenerateStackTrace: string; 
    function CallMagicMethod(TargetObj: TValue; const zMethodName: string; Args: array of TValue): TValue;
    
    // ✨ FIX P1.8: Cache management
    procedure InitInlineCache(CodeCount: Integer);
    procedure ClearInlineCache;
    
    // ✅ TAHAP A — BUG-2: Grow-on-demand, aman untuk nested function
    procedure EnsureInlineCache(MinSize: Integer);
    
  public
    constructor Create(Env: TSymbolTable);
    destructor Destroy; override;
    procedure MarkStack; 
    function Run(Chunk: TChunk; IsResume: Boolean = False): TValue;
    function Resume(Arg: TValue): TValue;
    procedure InitAsCoroutine(FuncValue: TValue; BaseEnv: TSymbolTable);   // ← NEW

    property MaxExecutionTimeMs: QWord read FMaxExecTimeMs write FMaxExecTimeMs;
    property MaxInstructions: Int64 read FMaxInstructions write FMaxInstructions;
    property OnExecutionHook: TVMExecutionHook read FOnExecutionHook write FOnExecutionHook;
    property State: TVMState read FState;
    property Context: TEngineContext read FContext write FContext;
  end;
  
  TVMFunction = class
  private
    FRefCount: Integer;
  public
    Name: string;
    Params: array of TVMParamDef;
    Chunk: TChunk; // Bytecode utama fungsi
    
    constructor Create;
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;  
  
  TEventLoop = class
  private
    FTasks: TList;
    FLock: TCriticalSection;
    FWakeEvent: PRTLEvent; 
  public
    constructor Create;
    destructor Destroy; override;
    
    // Mendaftarkan Timer Asinkron
    function SetTimer(Callback: TValue; DelayMs: QWord; IsInterval: Boolean): Integer;
    function ClearTimer(TimerID: Int64): Boolean;

    // Menerima data dari Background Thread TCP
    procedure PushIOPayload(Callback: TValue; Payload: TValue); 
    
    // Mesin utama penahan Thread (Siklus Event Loop)
    procedure RunLoop(CallEnv: TSymbolTable); 
    function TickOnce(CallEnv: TSymbolTable): Integer;   // ✅ tambah
    function HasPendingTasks: Boolean;   // v1.9.4: true if timers/IO tasks pending

  end;
  
  TNativeEventEmitter = class
  private
    FListeners: TEventBusMap;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Mark;
    procedure Subscribe(const EventName: string; Callback: TValue);
    procedure EmitEvent(const EventName: string; Args: TObjectList; CallEnv: TSymbolTable);
  end;
  
  // ISOLATED WORKER THREAD ---
  TWorkerThread = class(TThread)
  private
    FScriptSource: string;
    FWorkerID: string;
    FInbox: TWorkerMessageQueue;
    FOutbox: TWorkerMessageQueue;
    FOwnerContext: TEngineContext;   // ✨ PHASE 7
  protected
    procedure Execute; override;
  public
    constructor Create(const AScriptSource: string; AContext: TEngineContext);   // ✨ PHASE 7
    destructor Destroy; override;
    property WorkerID: string read FWorkerID;
    property OwnerContext: TEngineContext read FOwnerContext;
    procedure PostToWorker(const JSONPayload: string);
    function ReceiveFromWorker(out JSONPayload: string): Boolean;
  end;

  TWorkerPoolThread = class(TThread)
  private
    FPool: TWorkerPool;
  protected
    procedure Execute; override;
  public
    constructor Create(APool: TWorkerPool);
  end;

  TWorkerPool = class
  private
    FTasks: TList;
    FLock: TCriticalSection;
    FQueueEvent: PRTLEvent;
    FWorkers: array of TWorkerPoolThread;
    FIsStopping: Boolean;
    FOwnerContext: TEngineContext;
    FInFlight: LongInt;   // ✅ T-2b: task yang sedang dieksekusi worker
  public
    constructor Create(PoolSize: Integer; AContext: TEngineContext = nil);
    destructor Destroy; override;
    procedure EnqueueTask(AFunc, AArgs, ACallback: TValue);
    procedure ExecuteWorkerCycle;
    function HasActiveTasks: Boolean;   // ✅ T-2b
    property OwnerContext: TEngineContext read FOwnerContext;
  end;

  function ExecuteEngine(const Source: string): TPascakResult;
  procedure ShutdownEngine;
  
  function NVNull: TNativeValue;
  function NVNum(V: Double): TNativeValue;
  function NVStr(const S: string): TNativeValue;
  function NVBool(B: Boolean): TNativeValue;
  
  procedure RegisterNative(const Name: string; Func: TPascakNativeFunc);
  procedure RunCLI;
  function TValueToString(V: TValue; IsInsideCollection: Boolean = False; Visited: TList = nil): string;
  
  function GetContextFromEnv(Env: TSymbolTable): TEngineContext;
  function ExtractStringArgs(Arr: TValue): TStringArray;
  procedure InitThreadErrors;
  procedure ApplyExecPolicyDict(Policy: TExecPolicy; Config: TValue); 
  procedure LogWriteInternal(ALevel: Integer; const AMsg: string); 
  function ValuesAreEqual(a, b: TValue): Boolean;               // ← NEW (export)
  function GetSharedTLSContext(VerifyPeer: Boolean): TTLSContext;            // ← NEW
  function EnsureWorkerPoolForCtx(Ctx: TEngineContext): TWorkerPool;         // ← NEW
  function StrToRaw(const S: string): RawByteString;                         // ← NEW
  function LocalFindCRLFCRLF(const S: RawByteString): Integer;               // ← NEW
  function DecodeChunkedBody(const Data: RawByteString; Offset: Integer; out Decoded: RawByteString): Boolean;                                    // ← NEW
  function GenerateRequestID: string; 
  function RawToStr(const B: RawByteString): string; inline;

  procedure PushThreadError(const Msg: string);
  procedure FlushThreadTLAB;
  function ExecuteNativeTypeMethod(TargetObj: TValue; const MethodName: string; const Args: array of TValue): TValue;                            
  procedure EnsureGlobalsInit;

  {$IFDEF UNIX}
  // B.2.5 FIX: panggil libc _exit — bypass FPC finalization + atexit.
  // Alasan: finalization chain di Termux/Android corrupt System.ExitCode.
  // Semua cleanup sudah dilakukan manual di runScript finally.
  procedure libc__exit(status: LongInt); cdecl; external 'c' name '_exit';
  {$ENDIF}
  
var
  { Hook untuk registrasi GUI SDL natives.
    Di-wire oleh pascak_gui.pas via initialization-nya. }
  RegisterGui2Natives: procedure(Env: TSymbolTable) = nil;
  RegisterTrading2Natives: procedure(Env: TSymbolTable) = nil;
  RegisterTime2Natives: procedure(Env: TSymbolTable) = nil;
  RegisterMath2Natives: procedure(Env: TSymbolTable) = nil;
  RegisterCrypto2Natives: procedure(Env: TSymbolTable) = nil;
  RegisterStringNatives: procedure(Env: TSymbolTable) = nil;
  RegisterBitOpsNatives: procedure(Env: TSymbolTable) = nil;
  RegisterFSNatives: procedure(Env: TSymbolTable) = nil;
  RegisterNetNatives: procedure(Env: TSymbolTable) = nil;
  RegisterSqliteNatives: procedure(Env: TSymbolTable) = nil;
  RegisterJsonNatives: procedure(Env: TSymbolTable) = nil;
  RegisterSysLibNatives: procedure(Env: TSymbolTable) = nil;
  RegisterLoggingNatives: procedure(Env: TSymbolTable) = nil;
  RegisterConfigNatives: procedure(Env: TSymbolTable) = nil;
  RegisterMetricsNatives: procedure(Env: TSymbolTable) = nil;
  RegisterHealthNatives: procedure(Env: TSymbolTable) = nil;   
  RegisterTestFrameworkNatives: procedure(Env: TSymbolTable) = nil;   
  RegisterSignalNatives: procedure(Env: TSymbolTable) = nil;             
  CheckPendingSignalsHook: procedure(CallEnv: TSymbolTable) = nil;
  RunShutdownHooksHook: procedure(CallEnv: TSymbolTable) = nil;
  RegisterHttpClientNatives: procedure(HttpInst: TInstanceValue) = nil;   
  RegisterHttpServerNatives: procedure(HttpInst: TInstanceValue) = nil;   
  RegisterHttpH2Natives: procedure(HttpInst: TInstanceValue) = nil;    
  ShutdownHttpH2Subsystem: procedure = nil;                            
  RegisterWSNatives: procedure(WSInst: TInstanceValue) = nil;
  RegisterWSClientNatives: procedure(WSInst: TInstanceValue) = nil;    
  ShutdownWSClientSubsystem: procedure = nil;                          
  RegisterCoTaskNatives: procedure(Env: TSymbolTable) = nil;    
  TickCoTasksHook: procedure = nil;                             
  
  RegisterFSAsyncNatives: procedure(FSInst: TInstanceValue) = nil;    
  ProcessAsyncCallbacksHook: procedure = nil;                          
  ShutdownAsyncSubsystem: procedure = nil;                             
  
  RegisterGuiPathCNatives: procedure(Env: TSymbolTable) = nil;      
  ShutdownGuiPathC: procedure = nil;                                
  EnableHotWatchHook: procedure(const Spec: string) = nil;          
  GHotMode: Boolean = False;                                        
  
  RunLintHook: procedure(const Target: string; Strict: Boolean) = nil;  
  RunLspHook: procedure = nil;    
  RunReplHook: procedure = nil;
  
  RunTestHook: procedure(ScriptArg: string) = nil;                     
  RunFormatHook: procedure(Target: string; CheckOnly: Boolean) = nil;  

  RegisterFFICallbackNatives: procedure(DLLInst: TInstanceValue) = nil;   
  RegisterFFIStructNatives: procedure(NativeInst: TInstanceValue) = nil;    
  ShutdownFFIStructHook: procedure = nil;                                   

  RegisterFFIDLLNatives: procedure(DLLInst: TInstanceValue; Env: TSymbolTable) = nil;  
  ShutdownFFIDLLHook: procedure = nil;                                                 

  GWSEventLoop_Export: procedure = nil;   
  
  
  Gen0Objects: TList;
  Gen1Objects: TList;
  GThreadErrors: TStringList;
  GThreadErrorsLock: TCriticalSection;  
  GVerboseThreadErrors: Boolean = False;   // ✅ default silent
  
  GLogLevel: Integer = 1;    // 0=DEBUG, 1=INFO, 2=WARN, 3=ERROR
  GLogFormat: Integer = 0;   // 0=plain, 1=json
  GLogFilePath: string = '';
  GLogLock: TCriticalSection = nil;
  GLogOutput: Integer = 0;   // 0=stdout, 1=stderr, 2=file
  FS: TFormatSettings;
  
  { Exported for pascak_http_client }
  GDangerousEnvAllowed: Boolean = False;
  GHTTPTraceEnabled: Boolean = False;
  GHTTPTraceHeader: string = 'X-Request-ID';                        
  GHTTPTraceResponseHeader: Boolean = True;                         
  GHTTPTracePrefix: string = 'req-';                                
  GHTTPLogEnabled: Boolean = False;                                 
  GHTTPLogExclude: TStringList = nil;                               
  GHTTPLogSlowMs: Integer = 1000;                                   
  
threadvar
  GCurrentContext:    TEngineContext;     // cast ke TEngineContextBase di Unit 2)

implementation
uses
  pascak_json,
  pascak_http_pool,
  pascak_http_server,
  pascak_ws_server,
  pascak_ws_client,
  pascak_ws_dispatch,
  pascak_cotask,
  pascak_async_tasks,
  pascak_gui_pathc,
  pascak_dev_tools,
  pascak_ffi_callback,
  pascak_ffi_stubs,
  pascak_ffi_struct,
  pascak_ffi_dll;

  function CallNativeSimplified(D: TDictValue; const RawArgs: array of TValue): TValue; forward;

  function AtomicExchangePointer(var Target: Pointer; Value: Pointer): Pointer; inline;
  {$IFDEF WINDOWS}
  var
    OldValue: Pointer;
  begin
    {$IFDEF WIN64}
    // Gunakan InterlockedExchangePointer — API native Windows 64-bit
    OldValue := InterlockedExchangePointer(@Target, Value);
    {$ELSE}
    OldValue := Pointer(InterlockedExchange(PLongInt(@Target), LongInt(Value)));
    {$ENDIF}
    Result := OldValue;
  end;
  {$ELSE}
  begin
    // Linux/macOS: FPC menyediakan overload Pointer native
    Result := InterlockedExchange(Target, Value);
  end;
  {$ENDIF}
  
  procedure InitBuiltInRegistries; forward;
  procedure initNativeCode(GEnvv: TSymbolTable); forward;
  function Native_TypeOf(Args: TObjectList; CallEnv: TSymbolTable): TValue; forward;

var 
  GTimerCounter: Int64 = 0;
  GAllowHardware: Boolean = False;

  // A.6 — Request logging
  SR_GLOBAL: TSearchRec;
  
  // A.7 — Health checks
  GHealthChecks: TDictValue = nil;
  GHealthLock: TCriticalSection = nil;

  // A.8 — Request ID tracking
  GHTTPTraceCounter: LongInt = 0;

  ActiveThreads: LongInt = 0;// Menyimpan status jumlah thread aktif
  ThreadEvent: PRTLEvent;

  SQLiteConnections: TObjectList;

  ActiveVMs: TList;

  ZombieQueue: TList;
  GlobalDMAPointers: TList;

  GlobalEventLoop: TEventLoop;
  GlobalWorkerPool: TWorkerPool;
  GlobalEventEmitter: TNativeEventEmitter;

  GlobalModuleManager: TModuleManager;

  ArrayMethodsRegistry  : TBuiltInMethodMap;
  StringMethodsRegistry : TBuiltInMethodMap;
  DictMethodsRegistry   : TBuiltInMethodMap;

  ScriptThreadList: TList;
  ScriptThreadLock: TCriticalSection;

  // ✅ FASE 0.1: pisahkan per flag verify — cache per mode
  GSharedTLSContextVerify:   TTLSContext = nil;   // verify=True
  GSharedTLSContextNoVerify: TTLSContext = nil;   // verify=False

  GEmbedEngine: TPascakEngine = nil;
  GEmbedLock: TCriticalSection = nil;

threadvar
  GDebugEnabled: Boolean;// = False;
  GDebugOpcodeCounts: array[TVMOpCode] of Int64;

  ActiveCompiler: TCompiler;
  GTestContext: TTestContext;
  

{ v1.9.1: lazy-create worker pool for context }
function EnsureWorkerPoolForCtx(Ctx: TEngineContext): TWorkerPool;
begin
  Result := nil;
  if not Assigned(Ctx) then Exit;
  if not Assigned(Ctx.WorkerPool) then
    Ctx.WorkerPool := TWorkerPool.Create(8, Ctx);
  Result := Ctx.WorkerPool;
end;

procedure PushThreadError(const Msg: string);
begin
  if not Assigned(GThreadErrors) then Exit;
  GThreadErrorsLock.Acquire;
  try
    if GThreadErrors.Count < 10000 then
      GThreadErrors.Add(Msg);
  finally
    GThreadErrorsLock.Release;
  end;
end;

procedure InitThreadErrors;
begin
  if not Assigned(GThreadErrors) then
  begin
    GThreadErrors := TStringList.Create;
    GThreadErrorsLock := TCriticalSection.Create;
  end;
end;

procedure FreeThreadErrors;
begin
  if Assigned(GThreadErrors) then
  begin
    GThreadErrors.Free;
    GThreadErrors := nil;
  end;
  if Assigned(GThreadErrorsLock) then
  begin
    GThreadErrorsLock.Free;
    GThreadErrorsLock := nil;
  end;
end;

procedure RaiseIfNilErrMsg(const Msg: string); inline;
begin
  if not Assigned(errMSG) then
    raise EScriptFatalError.Create(Msg);
end;

function GetContextFromEnv(Env: TSymbolTable): TEngineContext;
var
  Root: TSymbolTable;
begin
  Result := nil;
  if not Assigned(Env) then Exit;
  
  Root := Env.GetGlobal;
  if Assigned(Root) then
    Result := Root.Context;
  
  // Fallback ke threadvar jika root tidak punya context
  if Result = nil then
    Result := GCurrentContext;
end;

procedure SetBytecodeObfuscationKey(const NewKey: string);
begin
  BytecodeObfuscationKey := NewKey;
end;

function GetCurrentContext: TEngineContext; inline;
begin
  Result := GCurrentContext;
end;

//optimasi while, for, repeat
procedure OptimizeLoopBytecode(Chunk: TChunk);
const
  MAX_JUMP_THREAD_ITER = 1024;   // Batas absolut iterasi
var
  i, Idx, IterCount: Integer;
  AbsJump, TargetAbsJump: Integer;
  OpCode: TVMOpCode;
  VisitedJumps: array of Integer;
begin
  if (Chunk = nil) or (Chunk.CodeCount = 0) then Exit;

  i := 0;
  while i < Chunk.CodeCount do
  begin
    OpCode := Chunk.Code[i].OpCode;
    
    if OpCode in [opcJump, opcJumpIfFalse] then
    begin
      AbsJump := i + 1 + Chunk.Code[i].Operand;
      
      if (AbsJump >= 0) and (AbsJump < Chunk.CodeCount) then
      begin
        // ✅ Reset visited set setiap instruksi jump
        SetLength(VisitedJumps, 0);
        IterCount := 0;
        
        while (AbsJump < Chunk.CodeCount) and 
              (Chunk.Code[AbsJump].OpCode = opcJump) and 
              (IterCount < MAX_JUMP_THREAD_ITER) do
        begin
          // Cek apakah AbsJump sudah dikunjungi (cycle)
          Idx := 0;
          while (Idx < Length(VisitedJumps)) and (VisitedJumps[Idx] <> AbsJump) do
            Inc(Idx);
            
          if Idx < Length(VisitedJumps) then
            Break;   // Cycle terdeteksi
          
          // Tandai sudah dikunjungi
          SetLength(VisitedJumps, Length(VisitedJumps) + 1);
          VisitedJumps[High(VisitedJumps)] := AbsJump;
          
          TargetAbsJump := AbsJump + 1 + Chunk.Code[AbsJump].Operand;
          
          // Self-jump
          if TargetAbsJump = AbsJump then Break;
          
          AbsJump := TargetAbsJump;
          Inc(IterCount);
        end;
        
        Chunk.Code[i].Operand := AbsJump - (i + 1);
      end;
    end;
    Inc(i);
  end;
end;

//============================
function SysErrorMsgs(ndxErr:integer):string;
begin
  Result := PascakErrorMessage(ndxErr);
end;

//pembantu=================
//=========================
//called runScript
procedure FreeBuiltInRegistries;
begin
  ArrayMethodsRegistry.Free;
  StringMethodsRegistry.Free;
  DictMethodsRegistry.Free;
end;

procedure Helper_FreeArraySnapshot(var Snap: TValueArray);
var
  i: Integer;
begin
  for i := 0 to High(Snap) do 
  begin
    if Assigned(Snap[i]) then
    begin
      // PERBAIKAN: Hapus .Free! Jangan potong kompas sistem RefCount VM.
      // Cukup lepaskan ikatan dari snapshot.
      Snap[i] := nil;
    end;
  end;
  SetLength(Snap, 0);
end;

procedure FlushThreadTLAB;
var 
  TailPtr: Pointer; // PERBAIKAN: Variabel CurrPtr dihapus karena tidak berguna (dead code)
begin
  if ThreadFreeValueList = nil then Exit;

  TailPtr := ThreadFreeValueList; // PERBAIKAN: Langsung oper dari asal memori lokal
  
  // Cari Tail secara aman di memori LOKAL sebelum menyentuh Global Lock
  while PPointer(TailPtr)^ <> nil do
  begin
    TailPtr := PPointer(TailPtr)^;
  end;

  if (InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0) and Assigned(GlobalFreeValueLock) then
  begin
    GlobalFreeValueLock.Acquire;
    try
      // Sambungkan Tail lokal ke Head Global saat ini
      PPointer(TailPtr)^ := GlobalFreeValueList;
      // Jadikan Head lokal sebagai Head Global baru
      GlobalFreeValueList := ThreadFreeValueList;
    finally
      GlobalFreeValueLock.Release;
    end;
  end;

  ThreadFreeValueList := nil;
end;

procedure AllocateNewArena;
var
  NewBlock: PArenaBlock;
  LocalAlign: Integer;
begin
  New(NewBlock);
  
  LocalAlign := (TValue.InstanceSize + 15) and not 15;
  if AlignedValueSize = 0 then
    InterlockedCompareExchange(AlignedValueSize, LocalAlign, 0);

  GetMem(NewBlock^.Data, ARENA_BLOCK_CAPACITY * AlignedValueSize);
  
  GlobalArenaLock.Acquire;
  try
    NewBlock^.Next := GlobalArenaBlocks;
    GlobalArenaBlocks := NewBlock;
  finally
    GlobalArenaLock.Release;
  end;
  
  ThreadBumpPtr := NewBlock^.Data;
  ThreadBumpEnd := ThreadBumpPtr + (ARENA_BLOCK_CAPACITY * AlignedValueSize);
end;

procedure CleanupArena;
var
  CurrBlock, NextBlock: PArenaBlock;
begin
  GlobalArenaLock.Acquire;
  try
    CurrBlock := GlobalArenaBlocks;
    while CurrBlock <> nil do
    begin
      NextBlock := CurrBlock^.Next;
      FreeMem(CurrBlock^.Data);
      Dispose(CurrBlock);
      CurrBlock := NextBlock;
    end;
    GlobalArenaBlocks := nil;
  finally
    GlobalArenaLock.Release;
  end;
end;

procedure AllocateQuota(Size: Int64);
var
  CurrentMem: Int64;
begin
  if GlobalMemQuota <= 0 then Exit; 
  
  CurrentMem := InterlockedExchangeAdd64(GlobalMemUsage, Size) + Size;
  
  if CurrentMem > GlobalMemQuota then
  begin
    InterlockedExchangeAdd64(GlobalMemUsage, -Size); 
    //Proteksi jika errMSG belum dibuat di thread saat ini
    if Assigned(errMSG) then
      errMSG.callerror(114, 'AllocateQuota', errMSG.xrow, errMSG.xcol)
    else
      raise EScriptRuntimeError.Create('Interpreter Halted: kehabisan memori (OOM)!'); 
  end;
end;

procedure FreeQuota(Size: Int64);
begin
  if GlobalMemQuota <= 0 then Exit;
  InterlockedExchangeAdd64(GlobalMemUsage, -Size);
end;

{ ✅ FASE 1.1: Context-aware quota wrapper.
  Fungsi ini menggantikan AllocateQuota untuk TValue string di engine
  yang punya TEngineContext aktif. Fallback ke global saat tidak ada
  context (mode single-instance). }
procedure AllocateQuotaCtx(Size: Int64);
var
  Ctx: TEngineContext;
  NewUsage: Int64;
begin
  if Size <= 0 then Exit;

  Ctx := GCurrentContext;
  if Assigned(Ctx) and (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) then
  begin
    // Per-engine path
    if Ctx.MemQuota > 0 then
    begin
      NewUsage := InterlockedExchangeAdd64(Ctx.MemUsage, Size) + Size;
      if NewUsage > Ctx.MemQuota then
      begin
        InterlockedExchangeAdd64(Ctx.MemUsage, -Size);
        if Assigned(errMSG) then
          errMSG.callerror(114, 'AllocateQuotaCtx (engine OOM)',
                           errMSG.xrow, errMSG.xcol)
        else
          raise EScriptRuntimeError.Create(
            'Interpreter Halted: engine kehabisan memori (OOM)!');
      end;
    end
    else
      // Quota = 0 → unlimited, tetap track untuk stats
      InterlockedExchangeAdd64(Ctx.MemUsage, Size);
  end
  else
  begin
    // Fallback: global (single-instance / CLI mode)
    if GlobalMemQuota <= 0 then Exit;
    NewUsage := InterlockedExchangeAdd64(GlobalMemUsage, Size) + Size;
    if NewUsage > GlobalMemQuota then
    begin
      InterlockedExchangeAdd64(GlobalMemUsage, -Size);
      if Assigned(errMSG) then
        errMSG.callerror(114, 'AllocateQuota (global OOM)',
                         errMSG.xrow, errMSG.xcol)
      else
        raise EScriptRuntimeError.Create(
          'Interpreter Halted: kehabisan memori (OOM)!');
    end;
  end;
end;

procedure FreeQuotaCtx(Size: Int64);
var
  Ctx: TEngineContext;
begin
  if Size <= 0 then Exit;

  Ctx := GCurrentContext;
  if Assigned(Ctx) and (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) then
    InterlockedExchangeAdd64(Ctx.MemUsage, -Size)
  else if GlobalMemQuota > 0 then
    InterlockedExchangeAdd64(GlobalMemUsage, -Size);
end;

function SafeNumericMath(const OpStr: string; const A, B: Double): Double;
var
  IsBZero: Boolean;
  SafeOp: string;
begin
  IsBZero := SameValue(B, 0.0, 1E-15);
  SafeOp := LowerCase(OpStr); 

  case SafeOp of
    '+': Exit(A + B);
    '-': Exit(A - B);
    '*': Exit(A * B);
    '/', '%', 'mod':
      begin
        if IsBZero then 
        begin
          if Assigned(errMSG) then // <-- PERBAIKAN: Penahan Access Violation object threadvar
            errMSG.callerror(12, 'SafeNumericMath: Division by zero', errMSG.xrow, errMSG.xcol); 
          Exit(0.0);
        end;
        
        if SafeOp = '/' then 
          Exit(A / B)
        else 
          Exit(A - (B * math.Floor((A / B) + 1E-14))); 
      end;
  else
    begin
      if Assigned(errMSG) then
        errMSG.callerror(45, 'SafeNumericMath: Unknown operator "' + OpStr + '"', errMSG.xrow, errMSG.xcol); 
      Exit(0.0);
    end;
  end;
end;

procedure SafeClearFuncValue(var FV: TValue); inline;
begin
  FV := nil;   // HANYA nil-kan. JANGAN Free!
end;
  
function ValuesAreEqual(a, b: TValue): Boolean;
begin
  Result := False;
  if (not Assigned(a)) or (not Assigned(b)) then Exit;
  
  if a.DataType = b.DataType then 
  begin
    case a.DataType of 
      dtNumeric: Result := SameValue(a.NumVal, b.NumVal, 1E-12); 
      dtString:  Result := (a.StrVal = b.StrVal); 
      dtBoolean: Result := (a.BoolVal = b.BoolVal); 
      dtObject:  Result := (a.ObjVal = b.ObjVal);   
      dtArray:   Result := (a.ArrayVal = b.ArrayVal);
      // PERBAIKAN: Menggunakan BoundSelf, bukan ObjVal untuk identitas Bound Method
      dtFunction:Result := (a.FuncVal = b.FuncVal) and (a.ClosureEnv = b.ClosureEnv) and (a.BoundSelf = b.BoundSelf); 
      dtNative:  Result := (Pointer(a.NativeFunc) = Pointer(b.NativeFunc)); 
      dtClassDef:Result := (a.ClassDefVal = b.ClassDefVal); 
      dtDict:    Result := (a.DictVal = b.DictVal); 
      dtPointer: Result := (a.PtrVal = b.PtrVal); 
      dtNull:    Result := True; 
    else
      Result := False;
    end;
  end;
end;

function Helper_GetNativeProperty(ObjValV: TValue; const MemberName: string): TValue;
var
  IdxMethod: Integer;
begin
  if ObjValV.DataType = dtString then 
  begin
    if MemberName = 'length' then 
      Exit(TValue.CreateNum(Helper_GetUTF8Length(ObjValV.StrVal))) 
    else begin
      // [PERBAIKAN]: Verifikasi Assigned untuk errMSG (Mencegah Crash pada Thread Idle/Worker)
      if Assigned(errMSG) then
        errMSG.callerror(63, 'Helper_GetNativeProperty;'+MemberName, errMSG.xrow, errMSG.xcol);
      Exit(nil);
    end;
  end else
  if ObjValV.DataType = dtArray then 
  begin
    if MemberName = 'length' then 
    begin
      ObjValV.ArrayVal.FLock.Acquire;
      try
        Exit(TValue.CreateNum(ObjValV.ArrayVal.Count));
      finally
        ObjValV.ArrayVal.FLock.Release;
      end;
    end else 
    begin
      // [PERBAIKAN]: Proteksi eksekusi callerror
      if Assigned(errMSG) then
        errMSG.callerror(62, 'Helper_GetNativeProperty;'+MemberName, errMSG.xrow, errMSG.xcol);
      Exit(nil);
    end;
  end else 
  if ObjValV.DataType = dtDict then
  begin
    // ✅ FIX P1.5: GetValueClone — sudah aman untuk caller
    Result := ObjValV.DictVal.GetValueClone(MemberName);
    // 🔧 v1.1.0: wrap nil (missing key) — chain ?. must not AV
    if not Assigned(Result) then
      Result := TValue.CreateNull;
    Exit;
  end else
  if (ObjValV.DataType = dtObject) and Assigned(ObjValV.ObjVal) then 
  begin
    if ObjValV.ObjVal.Members.HasVar(MemberName) then
      Exit(ObjValV.ObjVal.Members.GetVar(MemberName))
    else begin
      IdxMethod := ObjValV.ObjVal.Definition.Methods.IndexOf(MemberName);
      if IdxMethod <> -1 then
        Exit(TValue.CreateFunc(ObjValV.ObjVal.Definition.Methods.Data[IdxMethod], nil, ObjValV))
      else if Assigned(errMSG) then
        errMSG.callerror(8, 'Helper_GetNativeProperty;' + MemberName, errMSG.xrow, errMSG.xcol);
    end;
  end;
  
  if Assigned(errMSG) then
    errMSG.callerror(8, 'Helper_GetNativeProperty;' + MemberName, errMSG.xrow, errMSG.xcol);
  Result := nil;
end;

function LoadScriptFromFile(const FileName: string): string;
var
  FStream: TFileStream;
begin
  Result := '';
  
  // <-- PERBAIKAN LOGIKA: Hapus FileExists (TOCTOU) dan gunakan try..except 
  // untuk menahan Fatal OS Exception saat file dikunci (sharing violation) atau hilang
  try
    FStream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  except
    if Assigned(errMSG) then 
      errMSG.callerror(36, 'LoadScriptFromFile: Gagal membuka (akses ditolak/hilang) ' + FileName, errMSG.xrow, errMSG.xcol); 
    Exit; 
  end;

  try
    if FStream.Size > strMax then
      raise EScriptFatalError.Create('Security Halt: Ukuran file skrip (' + IntToStr(FStream.Size) + ' bytes) melampaui kapasitas maksimum memori (' + IntToStr(strMax) + ' bytes).');

    SetLength(Result, FStream.Size);
    if FStream.Size > 0 then
      FStream.ReadBuffer(Result[1], FStream.Size);
  finally
    FStream.Free; 
  end;
end;

function TValueToString(V: TValue; IsInsideCollection: Boolean = False; Visited: TList = nil): string;
var
  i: Integer;
  OwnsList, AddedToVisited: Boolean;
  TempKeys: TStringArray; 
  TempVal: TValue;
  TrackPtr: Pointer;
begin
  if not Assigned(V) then Exit('null');

  OwnsList := False;
  AddedToVisited := False;
  
  if Visited = nil then
  begin
    Visited := TList.Create;
    OwnsList := True;
  end;

  TrackPtr := nil; 

  try
    case V.DataType of
      dtArray:  TrackPtr := Pointer(V.ArrayVal);
      dtDict:   TrackPtr := Pointer(V.DictVal);
      dtObject: TrackPtr := Pointer(V.ObjVal);
    end;

    if Assigned(TrackPtr) then
    begin
      if Visited.IndexOf(TrackPtr) <> -1 then Exit('[Circular Reference]');
      
      Visited.Add(TrackPtr);
      AddedToVisited := True;
    end;

    case V.DataType of
      dtNumeric:
        begin
          if (Frac(V.NumVal) = 0) and 
             (V.NumVal >= -9007199254740991.0) and 
             (V.NumVal <= 9007199254740991.0) then 
            Result := IntToStr(Trunc(V.NumVal))
          else 
            Result := FloatToStr(V.NumVal, FS);
        end;
      dtString:
        if IsInsideCollection then Result := '"' + V.StrVal + '"'
        else Result := V.StrVal;
      dtBoolean:
        if V.BoolVal then Result := 'true' else Result := 'false';
      dtNull:
        Result := 'null';
      dtArray:
        begin
          if not Assigned(V.ArrayVal) then Exit('[]'); 
          
          V.ArrayVal.FLock.Acquire;
          try
            Result := '[';
            for i := 0 to V.ArrayVal.Count - 1 do
            begin
              Result := Result + TValueToString(V.ArrayVal[i], True, Visited);
              if i < V.ArrayVal.Count - 1 then Result := Result + ', ';
            end;
            Result := Result + ']';
          finally
            V.ArrayVal.FLock.Release;
          end;
        end;
      dtDict:
        begin
          if not Assigned(V.DictVal) then Exit('{}');
          
          V.DictVal.FLock.Acquire; 
          try
            Result := '{';
            TempKeys := V.DictVal.GetKeys;
            for i := 0 to High(TempKeys) do
            begin
              // ✅ FIX P1.5: GetValueClone — aman
              TempVal := V.DictVal.GetValueClone(TempKeys[i]);
              try
                Result := Result + '"' + TempKeys[i] + '": ' + TValueToString(TempVal, True, Visited);
              finally
                TempVal.Free;   // ✅ Bebaskan clone
              end;
              if i < High(TempKeys) then Result := Result + ', ';
            end;
            Result := Result + '}';
          finally
            V.DictVal.FLock.Release; 
          end;
        end;
      dtObject:    Result := '[Object Instance]';
      dtFunction:  Result := '[Function]';
      dtNative:    Result := '[Native Function]';
      dtClassDef:  Result := '[Class Definition]';
      else         Result := '[Unknown]';
    end;
  finally
    if AddedToVisited and (not OwnsList) and Assigned(TrackPtr) then 
    begin
      Visited.Remove(TrackPtr); 
    end;
      
    if OwnsList then Visited.Free;
  end;
end;

function Helper_StringMultiply(const BaseStr: string; RepeatCount: Integer): TValue;
var
  i, BaseLen: Integer;
  TotalLen: Int64; 
  FinalStr: string;
begin
  if RepeatCount <= 0 then Exit(TValue.CreateStr(''));
  
  BaseLen := Length(BaseStr);
  if BaseLen = 0 then Exit(TValue.CreateStr(''));

  TotalLen := Int64(BaseLen) * Int64(RepeatCount);

  if TotalLen > strMax then
  begin
    if Assigned(errMSG) then
      errMSG.callerror(40,'Helper_StringMultiply', errMSG.xrow, errMSG.xcol); 
    Exit(TValue.CreateStr('')); 
  end;

  SetLength(FinalStr, SizeInt(TotalLen));

  for i := 0 to RepeatCount - 1 do
  begin
    Move(BaseStr[1], FinalStr[(i * BaseLen) + 1], BaseLen);
  end;
  
  Result := TValue.CreateStr(FinalStr);
end;

// HELPER OPTIMASI: Konsolidasi Penggabungan String
function Helper_MergeStrings(a, b: TValue): TValue;
var
  StrA, StrB, FinalStr: string;
  LenA, LenB: Integer;
  TotalLen: Int64; 
begin
  if a.DataType = dtString then StrA := a.StrVal else StrA := TValueToString(a, False);
  if b.DataType = dtString then StrB := b.StrVal else StrB := TValueToString(b, False);

  LenA := Length(StrA);
  LenB := Length(StrB);
  
  TotalLen := Int64(LenA) + Int64(LenB);

  if TotalLen > strMax then
  begin
    if Assigned(errMSG) then // <-- PERBAIKAN: Mencegah AV
      errMSG.callerror(40, 'Helper_MergeStrings: Memory Exceeded', errMSG.xrow, errMSG.xcol); // <-- PERBAIKAN: Konsistensi pengetikan errMSG
    Exit(TValue.CreateStr('')); 
  end;

  if TotalLen = 0 then Exit(TValue.CreateStr(''));
  SetLength(FinalStr, SizeInt(TotalLen));

  if LenA > 0 then Move(StrA[1], FinalStr[1], LenA);
  if LenB > 0 then Move(StrB[1], FinalStr[LenA + 1], LenB);
  
  Result := TValue.CreateStr(FinalStr);
end;

// HELPER OPTIMASI: Konsolidasi Penggabungan Array
function Helper_MergeArrays(a, b: TValue): TValue;
var
  i, TotalCount: Integer;
  NewArr: TValueList;
  Lock1, Lock2: TCriticalSection;
begin
  TotalCount := a.ArrayVal.Count + b.ArrayVal.Count;
  if TotalCount > arrMax then
  begin
    if Assigned(errMSG) then
      errMSG.callerror(56, 'Helper_MergeArrays', errMSG.xrow, errMSG.xcol); 
    Exit(TValue.CreateArray(TValueList.Create(True))); 
  end;
  
  if PtrUInt(a.ArrayVal) < PtrUInt(b.ArrayVal) then
  begin
    Lock1 := a.ArrayVal.FLock;
    Lock2 := b.ArrayVal.FLock;
  end else 
  if PtrUInt(a.ArrayVal) > PtrUInt(b.ArrayVal) then
  begin
    Lock1 := b.ArrayVal.FLock;
    Lock2 := a.ArrayVal.FLock;
  end else
  begin
    Lock1 := a.ArrayVal.FLock;
    Lock2 := nil; 
  end;

  Lock1.Acquire;
  try
    if Assigned(Lock2) then Lock2.Acquire;
    try
      NewArr := TValueList.Create(True);
      try
        NewArr.Capacity := TotalCount;
        
        // Loop untuk Array A
        for i := 0 to a.ArrayVal.Count - 1 do 
          if Assigned(a.ArrayVal[i]) then NewArr.Add(a.ArrayVal[i].Clone)
          else NewArr.Add(TValue.CreateNull);
          
        // Loop untuk Array B (Akan memproses array A lagi secara otomatis jika IsSelfMerge)
        for i := 0 to b.ArrayVal.Count - 1 do 
          if Assigned(b.ArrayVal[i]) then NewArr.Add(b.ArrayVal[i].Clone)
          else NewArr.Add(TValue.CreateNull);
        
        Result := TValue.CreateArray(NewArr);
      except
        NewArr.Free;
        raise;
      end;
    finally
      if Assigned(Lock2) then Lock2.Release; 
    end;
  finally
    Lock1.Release;
  end;
end;

procedure SetGCIndex(Obj: TObject; Idx: Integer); inline;
begin
  // Hindari 'is' sebisa mungkin dengan asersi arsitektur yang sudah diatur ketat
  if Assigned(Obj) then TGCManagedObject(Obj).FGCIndex := Idx;
end;

function GetGCIndex(Obj: TObject): Integer; inline;
begin
  if Assigned(Obj) then Result := TGCManagedObject(Obj).FGCIndex
  else Result := -1;
end;

procedure RegisterGC(Obj: TObject);
var
  Ctx: TEngineContext;
  UseCtx: Boolean;
begin
  if not (Obj is TGCManagedObject) then Exit; 

  TGCManagedObject(Obj).FGCGeneration := 0;
  TGCManagedObject(Obj).FAge := 0;
  
  // ✨ FIX: Probe context dengan try..except
  Ctx := GCurrentContext;
  UseCtx := False;
  
  if Assigned(Ctx) then
  begin
    UseCtx := Assigned(Ctx) and 
             (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) and 
             Assigned(Ctx.MemLock);

  end;
  
  if UseCtx then
  begin
    if InterlockedCompareExchange(Ctx.IsGCRunning, 0, 0) = 1 then
      TGCManagedObject(Obj).FGCState := gcBlack
    else
      TGCManagedObject(Obj).FGCState := gcWhite;
    
    Ctx.MemLock.Acquire;
    try
      SetGCIndex(Obj, Ctx.Gen0Objects.Count);
      Ctx.Gen0Objects.Add(Obj);
    finally
      Ctx.MemLock.Release;
    end;
  end
  else
  begin
    // Fallback: global (single-instance mode)
    if InterlockedCompareExchange(IsGCRunning, 0, 0) = 1 then
      TGCManagedObject(Obj).FGCState := gcBlack
    else
      TGCManagedObject(Obj).FGCState := gcWhite;

    if not Assigned(MemLock) then Exit;
    
    MemLock.Acquire;
    try
      if Gen0Objects = nil then Gen0Objects := TList.Create;
      SetGCIndex(Obj, Gen0Objects.Count);
      Gen0Objects.Add(Obj);
    finally
      MemLock.Release;
    end;
  end;
end;

procedure UnregisterGC(Obj: TObject);
var 
  idx: Integer;
  IsZombieObj: Boolean;
  Gen: Byte;
  Ctx: TEngineContext;
  UseCtx: Boolean;

  procedure FastSwapAndPop(List: TList; TargetIndex: Integer);
  var LastObj: TObject;
  begin
    if Assigned(List) and (TargetIndex < List.Count) and (TObject(List[TargetIndex]) = Obj) then 
    begin
      LastObj := TObject(List[List.Count - 1]);
      List[TargetIndex] := Pointer(LastObj); 
      SetGCIndex(LastObj, TargetIndex); 
      List.Delete(List.Count - 1);
      SetGCIndex(Obj, -1);
    end;
  end;
  
begin
  // ✅ S-1: gunakan context-local teardown flag, bukan global IsShuttingDown.
  // Global flag di-set sebelum teardown selesai → list kotor → AV.
  // Context flag di-set HANYA di TEngineContext.Destroy (setelah semua
  // UnregisterGC dari Free() selesai).
  if not (Obj is TGCManagedObject) then Exit; 
  
  // Cek flag teardown via context (bila context valid)
  Ctx := GCurrentContext;
  if Assigned(Ctx) and (Ctx.FEngineMagic = ENGINE_MAGIC_CONST)
     and Ctx.FIsTearingDown then
    Exit;  
  
  IsZombieObj := (TGCManagedObject(Obj).FGCState = gcZombie); 
  Gen := TGCManagedObject(Obj).FGCGeneration;

  idx := GetGCIndex(Obj);
  if idx < 0 then Exit;
  
  // ✨ FIX: Probe context
  Ctx := GCurrentContext;
  UseCtx := False;
  
  if Assigned(Ctx) then
  begin
    UseCtx := Assigned(Ctx) and 
             (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) and 
             Assigned(Ctx.MemLock);
  end;

  if not IsZombieObj then
  begin
    if UseCtx then
    begin
      Ctx.MemLock.Acquire;
      try
        if Gen = 0 then FastSwapAndPop(Ctx.Gen0Objects, idx)
        else FastSwapAndPop(Ctx.Gen1Objects, idx);
      finally
        Ctx.MemLock.Release;
      end;
    end else if Assigned(MemLock) then
    begin
      MemLock.Acquire;
      try
        if Gen = 0 then FastSwapAndPop(Gen0Objects, idx)
        else FastSwapAndPop(Gen1Objects, idx);
      finally
        MemLock.Release;
      end;
    end;
  end else
  begin
    if UseCtx and Assigned(Ctx.ZombieLock) then
    begin
      Ctx.ZombieLock.Acquire;
      try
        FastSwapAndPop(Ctx.ZombieQueue, idx);
      finally
        Ctx.ZombieLock.Release;
      end;
    end else if Assigned(ZombieLock) then
    begin
      ZombieLock.Acquire;
      try
        FastSwapAndPop(ZombieQueue, idx);
      finally
        ZombieLock.Release;
      end;
    end;
  end;
end;

procedure RunGarbageCollection(CurrentScope: TSymbolTable; IsMajorCollection: Boolean = False);
var
  i, WriteIdx: Integer;
  Obj: TObject;
  TempZombies, SafeEventTasks: TList;
  Task: PEventTask;
  Ctx: TEngineContext;

  procedure SweepList(List: TList; var WriteIdx: Integer; Gen: Byte);
  var k: Integer;
      O: TObject;
  begin
    WriteIdx := 0;
    for k := 0 to List.Count - 1 do
    begin
      O := TObject(List[k]);
      if TGCManagedObject(O).FGCState = gcWhite then
      begin
        TGCManagedObject(O).FGCState := gcZombie;
        TempZombies.Add(O);
      end else
      begin
        if (Gen = 0) and (TGCManagedObject(O).FAge >= 3) then
        begin
          TGCManagedObject(O).FGCGeneration := 1;
          SetGCIndex(O, Ctx.Gen1Objects.Count);
          Ctx.Gen1Objects.Add(O);
        end else
        begin
          if Gen = 0 then Inc(TGCManagedObject(O).FAge);
          List[WriteIdx] := O;
          SetGCIndex(O, WriteIdx);
          Inc(WriteIdx);
        end;
      end;
    end;
    List.Count := WriteIdx;
  end;

  procedure MarkList(List: TList);
  var k: Integer;
  begin
    for k := 0 to List.Count - 1 do
      if Assigned(List[k]) then
        TGCManagedObject(List[k]).FGCState := gcWhite;
  end;

begin
  if (InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1) and (not Assigned(CurrentScope)) then Exit;
  if InterlockedExchange(IsGCRunning, 1) = 1 then Exit;

  GCLock.Acquire;
  try
    TempZombies := TList.Create;
    SafeEventTasks := TList.Create;

    // Snapshot event-loop roots
    if Assigned(GlobalEventLoop) then
    begin
      GlobalEventLoop.FLock.Acquire;
      try
        for i := 0 to GlobalEventLoop.FTasks.Count - 1 do
        begin
          Task := PEventTask(GlobalEventLoop.FTasks[i]);
          if Assigned(Task) and Task^.IsActive then
          begin
            if Assigned(Task^.CallbackFunc) then SafeEventTasks.Add(Pointer(Task^.CallbackFunc));
            if Assigned(Task^.Payloads) then
              for WriteIdx := 0 to Task^.Payloads.Count - 1 do
                if Assigned(Task^.Payloads[WriteIdx]) then
                  SafeEventTasks.Add(Pointer(Task^.Payloads[WriteIdx]));
          end;
        end;
      finally
        GlobalEventLoop.FLock.Release;
      end;
    end;

    // Pilih context: pakai GCurrentContext bila valid, fallback ke global list
    Ctx := GCurrentContext;
    if not Assigned(Ctx) or (Ctx.FEngineMagic <> ENGINE_MAGIC_CONST) then
      Ctx := nil;

    if Assigned(Ctx) and Assigned(Ctx.Gen0Objects) then
    begin
      // ============ Per-engine GC ============
      Ctx.MemLock.Acquire;
      try
        // 1. Reset state semua objek
        for i := 0 to Ctx.Gen0Objects.Count - 1 do
          if Assigned(Ctx.Gen0Objects[i]) then
            TGCManagedObject(Ctx.Gen0Objects[i]).FGCState := gcWhite;
        for i := 0 to Ctx.Gen1Objects.Count - 1 do
          if Assigned(Ctx.Gen1Objects[i]) then
            TGCManagedObject(Ctx.Gen1Objects[i]).FGCState := gcWhite;
      
        // 2. Mark Gen1 sebagai root (minor) atau skip (major)
        if not IsMajorCollection then
          for i := 0 to Ctx.Gen1Objects.Count - 1 do
            if Assigned(Ctx.Gen1Objects[i]) then
              TGCManagedObject(Ctx.Gen1Objects[i]).Mark;
      
        // 3. Mark external roots
        GCRootLock.Acquire;
        try
          if Assigned(ActiveVMs) then
            for i := 0 to ActiveVMs.Count - 1 do
              if Assigned(ActiveVMs[i]) then TVM(ActiveVMs[i]).MarkStack;
        finally
          GCRootLock.Release;
        end;
      
        if Assigned(CurrentScope) then CurrentScope.Mark;
        if Assigned(GlobalEventEmitter) then GlobalEventEmitter.Mark;
        if Assigned(GlobalModuleManager) then GlobalModuleManager.MarkCacheRoots;
        
        MarkWSServers;
        
        // ⚠️ Snapshot event tasks SEBELUM memegang lock yang panjang
        for i := 0 to SafeEventTasks.Count - 1 do
          if SafeEventTasks[i] <> nil then TValue(SafeEventTasks[i]).Mark;
      
        // 4. Sweep — masih dalam MemLock
        if IsMajorCollection then
        begin
          WriteIdx := 0;
          for i := 0 to Ctx.Gen1Objects.Count - 1 do
          begin
            Obj := TObject(Ctx.Gen1Objects[i]);
            if TGCManagedObject(Obj).FGCState = gcWhite then
            begin
              TGCManagedObject(Obj).FGCState := gcZombie;
              TempZombies.Add(Obj);
            end else begin
              Ctx.Gen1Objects[WriteIdx] := Obj;
              SetGCIndex(Obj, WriteIdx);
              Inc(WriteIdx);
            end;
          end;
          Ctx.Gen1Objects.Count := WriteIdx;
        end;
      
        WriteIdx := 0;
        for i := 0 to Ctx.Gen0Objects.Count - 1 do
        begin
          Obj := TObject(Ctx.Gen0Objects[i]);
          if TGCManagedObject(Obj).FGCState = gcWhite then
          begin
            TGCManagedObject(Obj).FGCState := gcZombie;
            TempZombies.Add(Obj);
          end else begin
            if TGCManagedObject(Obj).FAge >= 3 then
            begin
              TGCManagedObject(Obj).FGCGeneration := 1;
              SetGCIndex(Obj, Ctx.Gen1Objects.Count);
              Ctx.Gen1Objects.Add(Obj);
            end else begin
              Inc(TGCManagedObject(Obj).FAge);
              Ctx.Gen0Objects[WriteIdx] := Obj;
              SetGCIndex(Obj, WriteIdx);
              Inc(WriteIdx);
            end;
          end;
        end;
        Ctx.Gen0Objects.Count := WriteIdx;
      finally
        Ctx.MemLock.Release;
      end;
    end
    else
    begin
      // ============ Global GC (fallback single-instance) ============
      if Assigned(MemLock) then
        MemLock.Acquire;
      try
        if Assigned(Gen0Objects) then
        begin
          MarkList(Gen0Objects);
          if Assigned(Gen1Objects) then MarkList(Gen1Objects);

          if not IsMajorCollection and Assigned(Gen1Objects) then
            for i := 0 to Gen1Objects.Count - 1 do
              if Assigned(Gen1Objects[i]) then
                TGCManagedObject(Gen1Objects[i]).Mark;

          GCRootLock.Acquire;
          try
            if Assigned(ActiveVMs) then
              for i := 0 to ActiveVMs.Count - 1 do
                if Assigned(ActiveVMs[i]) then TVM(ActiveVMs[i]).MarkStack;
          finally
            GCRootLock.Release;
          end;

          if Assigned(CurrentScope) then CurrentScope.Mark;
          if Assigned(GlobalEventEmitter) then GlobalEventEmitter.Mark;
          if Assigned(GlobalModuleManager) then GlobalModuleManager.MarkCacheRoots;
          
          MarkWSServers;
          
          for i := 0 to SafeEventTasks.Count - 1 do
            if SafeEventTasks[i] <> nil then TValue(SafeEventTasks[i]).Mark;

          if IsMajorCollection and Assigned(Gen1Objects) then
            SweepList(Gen1Objects, WriteIdx, 1);
          SweepList(Gen0Objects, WriteIdx, 0);
        end;
      finally
        if Assigned(MemLock) then MemLock.Release;
      end;
    end;

    // Pindahkan zombie
    if TempZombies.Count > 0 then
    begin
      ZombieLock.Acquire;
      try
        if Assigned(ZombieQueue) then
          for i := 0 to TempZombies.Count - 1 do
          begin
            Obj := TObject(TempZombies[i]);
            SetGCIndex(Obj, ZombieQueue.Count);
            ZombieQueue.Add(Obj);
          end;
      finally
        ZombieLock.Release;
      end;
    end;

  finally
    TempZombies.Free;
    SafeEventTasks.Free;
    InterlockedExchange(IsGCRunning, 0);
    GCLock.Release;
  end;
end;

// --- HELPER NATIVE VM MURNI UNTUK COMPOUND ASSIGNMENT ---
function VM_CompoundOp(const OpAssign: string; CurrVal, NewVal: TValue): TValue;
begin
  // 1. Logika String
  if (OpAssign = '+') and ((CurrVal.DataType = dtString) or (NewVal.DataType = dtString)) then
    Exit(Helper_MergeStrings(CurrVal, NewVal));

  // 2. Logika Pengulangan String
  if (OpAssign = '*') and (CurrVal.DataType = dtString) and (NewVal.DataType = dtNumeric) then
    Exit(Helper_StringMultiply(CurrVal.StrVal, Trunc(NewVal.NumVal)));

  // 3. Logika Array [: Gunakan helper yang sudah Anda buat!]
  if (OpAssign = '+') and (CurrVal.DataType = dtArray) and (NewVal.DataType = dtArray) then
    Exit(Helper_MergeArrays(CurrVal, NewVal));

  // 4. Logika Numerik Murni
  if (CurrVal.DataType = dtNumeric) and (NewVal.DataType = dtNumeric) then
    Exit(TValue.CreateNum(SafeNumericMath(OpAssign, CurrVal.NumVal, NewVal.NumVal)));
  
  if Assigned(errMSG) then
    errMSG.callerror(87,'VM_CompoundOp', errMSG.xrow, errMSG.xcol); 
  Result := nil;
end;

constructor TValueList.Create(zFreeObjects: Boolean);
begin
  FList := TValueListBase.Create(zFreeObjects);
  FGCState := gcBlack;
  RegisterGC(Self);
  FLock := TCriticalSection.Create; 
end;

destructor TValueList.Destroy;
begin
  UnregisterGC(Self);
  FLock.Free;
  FList.Free; // Bersihkan list internal
  inherited;
end;

procedure TValueList.Mark;
var 
  i, SnapCount: Integer;
  Snapshot: array of TValue;
begin
  Snapshot := nil;
  SnapCount := 0;
  
  FLock.Acquire; 
  try
    if FGCState = gcBlack then Exit; 
    FGCState := gcBlack;
  
    // ✅ FIX P1.3: Snapshot ATOMIC di dalam lock
    SnapCount := FList.Count; 
    if SnapCount > 0 then
    begin
      SetLength(Snapshot, SnapCount);
      for i := 0 to SnapCount - 1 do
        Snapshot[i] := FList[i];   // Direct assign — count sudah di-lock
    end;
  finally
    FLock.Release;
  end;
  
  // Traverse di luar lock
  for i := 0 to SnapCount - 1 do
    if Assigned(Snapshot[i]) then Snapshot[i].Mark;
    
  SetLength(Snapshot, 0);
end;

procedure TValueList.Retain; 
begin 
  InterlockedIncrement(FRefCount); // BENAR: Atomik dan Thread-Safe
end;

procedure TValueList.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then 
    Self.Free;
end;

procedure TValueList.ClearReferences;
begin
  FLock.Acquire;
  try FList.Clear; finally FLock.Release; end;
end;

procedure TValueList.Add(V: TValue); 
begin 
  FLock.Acquire; 
  try 
    FList.Add(V);
  finally 
    FLock.Release; 
  end; 
end;

procedure TValueList.AddUnlocked(V: TValue); inline;
begin
  FList.Add(V);
end;

procedure TValueList.Delete(Index: Integer); 
begin 
  FLock.Acquire; 
  try 
    FList.Delete(Index); 
  finally 
    FLock.Release;
  end; 
end;

procedure TValueList.Clear; 
begin
  FLock.Acquire; 
  try 
    FList.Clear; 
  finally 
    FLock.Release; 
  end; 
end;

procedure TValueList.Exchange(Index1, Index2: Integer); 
begin 
  FLock.Acquire; 
  try 
    FList.Exchange(Index1, Index2); 
  finally 
    FLock.Release; 
  end; 
end;

function TValueList.GetItem(Index: Integer): TValue; 
begin 
  FLock.Acquire; 
  try 
    Result := FList[Index]; 
  finally 
    FLock.Release; 
  end; 
end;

procedure TValueList.SetItem(Index: Integer; V: TValue); 
begin 
  FLock.Acquire; 
  try 
    FList[Index] := V; 
  finally 
    FLock.Release; 
  end; 
end;

function TValueList.GetCount: Integer; 
begin 
  FLock.Acquire; 
  try 
    Result := FList.Count; 
  finally 
    FLock.Release; 
  end; 
end;

procedure TValueList.SetCapacity(NewCap: Integer); 
begin 
  FLock.Acquire; 
  try 
    FList.Capacity := NewCap; 
  finally 
    FLock.Release; 
  end; 
end;

function TValueList.GetCapacity: Integer; 
begin 
  FLock.Acquire; 
  try 
    Result := FList.Capacity; 
  finally
    FLock.Release; 
  end; 
end;

constructor TInstanceValue.Create(ADef: TTypeDefinition); 
begin 
    Definition := ADef; 
    if Assigned(Definition) then Definition.Retain; // Instance mengunci class-nya
    Members := TSymbolTable.Create(nil); 
    FGCState := gcBlack;
    RegisterGC(Self);
end;

destructor TInstanceValue.Destroy; 
begin 
  UnregisterGC(Self); 
  
  // Mencegah akses ke memory member/definition yang sudah hangus duluan
  if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0 then
  begin
    if Assigned(Members) then Members.Release; 
    if Assigned(Definition) then Definition.Release; 
  end;
  
  inherited; 
end;

procedure TInstanceValue.Mark;
begin
  if FGCState = gcBlack then Exit;
  FGCState := gcBlack;
  if Assigned(Members) then Members.Mark;
end;

procedure TInstanceValue.Retain; 
begin 
  InterlockedIncrement(FRefCount); // BENAR: Atomik dan Thread-Safe
end;

procedure TInstanceValue.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then 
    Self.Free;
end;

procedure TInstanceValue.ClearReferences;
begin
  if Assigned(Members) then
  begin
    Members.FLock.Acquire;
    try Members.ClearMap; finally Members.FLock.Release; end;
  end;
end;

constructor TDeadCodeAnalyzer.Create(AGlobalEnv: TSymbolTable);
begin
  FScopes := TScopeList.Create(True);
  FGlobalEnv := AGlobalEnv;
  FFuncScopeStack := TIntList.Create;   // ✅ FIX
  PushScope;
end;

destructor TDeadCodeAnalyzer.Destroy;
begin
  FScopes.Free;
  FFuncScopeStack.Free;                  // ✅ FIX
  inherited;
end;

procedure TDeadCodeAnalyzer.PushScope;
begin
  FScopes.Add(TStringNodeMap.Create);
end;

procedure TDeadCodeAnalyzer.PopScope;
begin
  if FScopes.Count > 1 then
  begin
    // --- Peringatan di terminal merusak output stdout jika skrip dipanggil via eval().
    // Proses marking sudah ditangani saat kompilasi di DeclareSymbol. 
    // Kita cukup melepas tumpukan scope dari array map dengan bersih. ---
    FScopes.Delete(FScopes.Count - 1);
  end;
end;

procedure TDeadCodeAnalyzer.PushFuncScope;
begin
  // Catat FScopes.Count SEBELUM push, agar MarkUsed bisa bandingkan:
  //   variable_found_at_scope_index < FFuncScopeStack.Last
  // berarti variable berada di LUAR function boundary saat ini = captured.
  FFuncScopeStack.Add(FScopes.Count);
  PushScope;
end;

procedure TDeadCodeAnalyzer.PopFuncScope;
begin
  PopScope;
  if FFuncScopeStack.Count > 0 then
    FFuncScopeStack.Delete(FFuncScopeStack.Count - 1);
end;

procedure TDeadCodeAnalyzer.DeclareSymbol(const Name: string; Node: TNode);
var
  idx: Integer;
  ExistingNode: TNode;
  Line, Col: Integer;
begin
  if (Name <> '') and (FScopes.Count > 0) then
  begin
    idx := FScopes.Last.IndexOf(Name);
    
    if idx <> -1 then
    begin
      ExistingNode := FScopes.Last.Data[idx];
      
      // PERBAIKAN KRUSIAL: Jika ini deklarasi variabel di scope yang sama
      if Assigned(Node) and (Node is TVarDeclNode) then
      begin
        if Assigned(ExistingNode) and (ExistingNode is TVarDeclNode) then
        begin
          // Gunakan posisi dari Node yang baru (variabel kedua)
          Line := Node.Line;
          Col := Node.Col;
          errMSG.callerror(9, 'Identifier "' + Name + '" sudah dideklarasikan sebelumnya', Line, Col);
        end;
      end;
      
      // Update referensi jika tidak error
      FScopes.Last.Data[idx] := Node;
    end
    else
      FScopes.Last.Add(Name, Node);

    // KUNCI AMAN: Eksekusi DCE eksklusif HANYA untuk scope lokal.
    if FScopes.Count > 1 then
    begin
      if Node is TVarDeclNode then TVarDeclNode(Node).IsReferenced := False
      else if Node is TFunctionNode then TFunctionNode(Node).IsReferenced := False
      else if Node is TClassDeclNode then TClassDeclNode(Node).IsReferenced := False;
    end;
  end;
end;

procedure TDeadCodeAnalyzer.MarkUsedIfExists(const Name: string);
var
  i, idx: Integer;
  Node: TNode;
  CapturedBoundary: Integer;
begin
  if FFuncScopeStack.Count > 0 then
    CapturedBoundary := FFuncScopeStack.Last
  else
    CapturedBoundary := 0;

  for i := FScopes.Count - 1 downto 0 do
  begin
    idx := FScopes[i].IndexOf(Name);
    if idx <> -1 then
    begin
      Node := FScopes[i].Data[idx];
      if Node <> nil then
      begin
        if Node is TVarDeclNode then
        begin
          TVarDeclNode(Node).IsReferenced := True;
          if i < CapturedBoundary then
            TVarDeclNode(Node).IsCaptured := True;
        end
        else if Node is TFunctionNode then
          TFunctionNode(Node).IsReferenced := True
        else if Node is TClassDeclNode then
          TClassDeclNode(Node).IsReferenced := True;
      end;
      Exit;
    end;
  end;
  { Not found — silently skip (var will be declared fresh in loop scope) }
end;

procedure TDeadCodeAnalyzer.MarkUsed(const Name: string; ErrNode: TNode);
var
  i, idx: Integer;
  Node: TNode;
  CapturedBoundary: Integer;   // ✅ FIX
begin
  if FFuncScopeStack.Count > 0 then
    CapturedBoundary := FFuncScopeStack.Last
  else
    CapturedBoundary := 0;

  for i := FScopes.Count - 1 downto 0 do
  begin
    idx := FScopes[i].IndexOf(Name);

    if idx <> -1 then
    begin
      Node := FScopes[i].Data[idx];

      if Node <> nil then
      begin
        if Node is TVarDeclNode then
        begin
          TVarDeclNode(Node).IsReferenced := True;

          if i < CapturedBoundary then
            TVarDeclNode(Node).IsCaptured := True;
        end
        else if Node is TFunctionNode then
          TFunctionNode(Node).IsReferenced := True
        else if Node is TClassDeclNode then
          TClassDeclNode(Node).IsReferenced := True;
      end;

      Exit;
    end;
  end;

  if Assigned(FGlobalEnv) and FGlobalEnv.HasVar(Name) then
    Exit;

  if Assigned(ErrNode) and (ErrNode.Line > 0) then
    errMSG.callerror(
      11,
      'Semantic Error: Variabel atau Fungsi "' + Name +
      '" belum dideklarasikan!',
      ErrNode.Line,
      ErrNode.Col
    )
  else
    errMSG.callerror(
      11,
      'Semantic Error: Variabel atau Fungsi "' + Name +
      '" belum dideklarasikan!',
      errMSG.xrow,
      errMSG.xcol
    );
end;

procedure TDeadCodeAnalyzer.Analyze(Node: TNode);
var i: Integer;
begin
  if Node = nil then Exit;

  // 1. PENANGANAN NODE DEKLARASI (Hanya jika belum di-hoist oleh TBlockNode)
  if Node is TVarDeclNode then
  begin
    Analyze(TVarDeclNode(Node).Expr);
  end else 
  if Node is TFunctionNode then
  begin
    PushFuncScope;   // ✅ FIX: function boundary
    try
      for i := 0 to High(TFunctionNode(Node).Params) do
      begin
        DeclareSymbol(TFunctionNode(Node).Params[i].Name, nil);
        if TFunctionNode(Node).Params[i].DefaultExpr <> nil then 
          Analyze(TFunctionNode(Node).Params[i].DefaultExpr);
      end;
      Analyze(TFunctionNode(Node).Body);
    finally
      PopFuncScope;  // ✅ FIX
    end;
  end else 
  if Node is TClassDeclNode then
  begin
    DeclareSymbol(TClassDeclNode(Node).sClassName, Node);
    for i := 0 to TClassDeclNode(Node).Parents.Count - 1 do MarkUsed(TClassDeclNode(Node).Parents[i], Node);
    
    PushScope; // Buka Scope Class
    try
      DeclareSymbol('self', nil); // Injeksi otomatis keyword 'self'
      
      for i := 0 to TClassDeclNode(Node).Methods.Count - 1 do
      begin
        TFunctionNode(TClassDeclNode(Node).Methods[i]).IsReferenced := True;
        Analyze(TNode(TClassDeclNode(Node).Methods[i]));
      end;
    finally
      PopScope;
    end;
  end

  // 2. TANDAI PENGGUNAAN DENGAN PRESISI (Validasi Scope)
  else if Node is TVariableNode then MarkUsed(TVariableNode(Node).VarName, Node)
  else if Node is TNewNode then
  begin
    MarkUsed(TNewNode(Node).sClassName, Node);
    for i := 0 to TNewNode(Node).Args.Count - 1 do Analyze(TNode(TNewNode(Node).Args[i]));
  end else 
  if Node is TAssignmentNode then
  begin
    MarkUsed(TAssignmentNode(Node).TargetName, Node); // <-- Tangkap error mm := 200 di sini!
    Analyze(TAssignmentNode(Node).Expr);
  end else 
  if Node is TMultiAssignNode then
  begin
    for i := 0 to TMultiAssignNode(Node).Targets.Count - 1 do MarkUsed(TMultiAssignNode(Node).Targets[i], Node);
    Analyze(TMultiAssignNode(Node).Expr);
  end else

  // 3. PENELUSURAN AST (Traversal Mendalam)
  if Node is TBlockNode then
  begin
    if TBlockNode(Node).IsScope then PushScope;
    
    // HOISTING: Daftarkan deklarasi di awal agar fungsi/variabel bisa saling dipanggil
    for i := 0 to TBlockNode(Node).Statements.Count - 1 do
    begin
      if TNode(TBlockNode(Node).Statements[i]) is TVarDeclNode then
        DeclareSymbol(TVarDeclNode(TBlockNode(Node).Statements[i]).VarName, TNode(TBlockNode(Node).Statements[i]))
      else if TNode(TBlockNode(Node).Statements[i]) is TFunctionNode then
      begin
        if TFunctionNode(TBlockNode(Node).Statements[i]).Name <> '' then 
          DeclareSymbol(TFunctionNode(TBlockNode(Node).Statements[i]).Name, TNode(TBlockNode(Node).Statements[i]));
      end
      else if TNode(TBlockNode(Node).Statements[i]) is TClassDeclNode then
        DeclareSymbol(TClassDeclNode(TBlockNode(Node).Statements[i]).sClassName, TNode(TBlockNode(Node).Statements[i]));
    end;
    
    // Traversal blok sesungguhnya
    for i := 0 to TBlockNode(Node).Statements.Count - 1 do Analyze(TNode(TBlockNode(Node).Statements[i]));
    if TBlockNode(Node).IsScope then PopScope;
  end else 
  if Node is TFunctionCallNode then
  begin
    Analyze(TFunctionCallNode(Node).FuncExpr);
    for i := 0 to TFunctionCallNode(Node).Args.Count - 1 do Analyze(TNode(TFunctionCallNode(Node).Args[i]));
  end else 
  if Node is TMethodCallNode then
  begin
    Analyze(TMethodCallNode(Node).Target);
    for i := 0 to TMethodCallNode(Node).Args.Count - 1 do Analyze(TNode(TMethodCallNode(Node).Args[i]));
  end
  else if Node is TArrayLiteralNode then begin for i := 0 to TArrayLiteralNode(Node).FElements.Count - 1 do Analyze(TNode(TArrayLiteralNode(Node).FElements[i])); end
  else if Node is TDictLiteralNode then begin for i := 0 to TDictLiteralNode(Node).FValues.Count - 1 do Analyze(TNode(TDictLiteralNode(Node).FValues[i])); end
  else if Node is TArrayAccessNode then begin Analyze(TArrayAccessNode(Node).FTarget); Analyze(TArrayAccessNode(Node).FIndexExpr); end
  else if Node is TArrayAssignNode then begin Analyze(TArrayAssignNode(Node).FTarget); Analyze(TArrayAssignNode(Node).FIndexExpr); Analyze(TArrayAssignNode(Node).FValueExpr); end
  else if Node is TArraySliceNode then begin Analyze(TArraySliceNode(Node).Target); Analyze(TArraySliceNode(Node).StartExpr); Analyze(TArraySliceNode(Node).EndExpr); Analyze(TArraySliceNode(Node).StepExpr); end
  else if Node is TMemberAccessNode then Analyze(TMemberAccessNode(Node).Target)
  else if Node is TMemberAssignNode then begin Analyze(TMemberAssignNode(Node).Target); Analyze(TMemberAssignNode(Node).Expr); end
  else if Node is TIfNode then 
  begin 
    Analyze(TIfNode(Node).Condition); 
    PushScope; Analyze(TIfNode(Node).ThenBranch); PopScope;
    if TIfNode(Node).ElseBranch <> nil then
    begin
      PushScope; Analyze(TIfNode(Node).ElseBranch); PopScope;
    end;
  end else 
  if Node is TWhileNode then 
  begin 
    Analyze(TWhileNode(Node).Condition); 
    PushScope; Analyze(TWhileNode(Node).Body); PopScope;
  end else 
  if Node is TRepeatNode then 
  begin 
    PushScope; 
    Analyze(TRepeatNode(Node).Body); 
    Analyze(TRepeatNode(Node).Condition); // <-- PERBAIKAN LOGIKA: Condition harus dianalisa sebelum PopScope (Karena Repeat-Until membaca variabel dari blok sebelumnya)
    PopScope;
  end else 
  if Node is TForNode then 
  begin 
    Analyze(TForNode(Node).StartExpr); 
    Analyze(TForNode(Node).EndExpr); 
  
    // ══════════════════════════════════════════════════════════════════
    // FIX KRITIS: MarkUsed WAJIB dipanggil SEBELUM PushScope.
    //
    // Alasan: MarkUsed memakai rumus `i < FScopes.Count - 1` untuk
    // memutuskan apakah suatu variabel harus ditangkap closure.
    //
    // Kalau PushScope dilakukan lebih dulu, FScopes.Count naik 1
    // sehingga variabel loop `i` (yang sebenarnya satu scope dengan
    // `var i;`) terlihat seolah-olah berasal dari scope luar.
    //
    // Akibatnya `i` keliru ditandai IsCaptured := True →
    // `var i;` dikompilasi jadi opcDefineGlobal, dan slot stack `i`
    // yang dipakai opcForLoopCond menjadi tidak sinkron (nil).
    // ══════════════════════════════════════════════════════════════════
    MarkUsedIfExists(TForNode(Node).VarName);
  
    PushScope; 
    DeclareSymbol(TForNode(Node).VarName, Node);
    Analyze(TForNode(Node).Body); 
    PopScope; 
  end else 
  if Node is TForEachNode then 
  begin 
    Analyze(TForEachNode(Node).CollectionExpr); 
  
    // FIX KRITIS: sama seperti TForNode.
    MarkUsedIfExists(TForEachNode(Node).VarName);
  
    PushScope; 
    DeclareSymbol(TForEachNode(Node).VarName, Node);
    Analyze(TForEachNode(Node).Body); 
    PopScope; 
  end else 
  if Node is TListComprehensionNode then 
  begin 
    Analyze(TListComprehensionNode(Node).CollectionExpr); 
    PushScope; 
    DeclareSymbol(TListComprehensionNode(Node).VarName, nil); 
    Analyze(TListComprehensionNode(Node).ConditionExpr); 
    Analyze(TListComprehensionNode(Node).OutputExpr); 
    PopScope; 
  end else 
  if Node is TCaseNode then 
  begin 
    Analyze(TCaseNode(Node).TargetExpr); 
    for i := 0 to High(TCaseNode(Node).Branches) do 
    begin 
      Analyze(TCaseNode(Node).Branches[i].MatchExpr); 
      PushScope; Analyze(TCaseNode(Node).Branches[i].Body); PopScope; 
    end; 
    if TCaseNode(Node).ElseBranch <> nil then 
    begin 
      PushScope; Analyze(TCaseNode(Node).ElseBranch); PopScope; 
    end; 
  end else 
  if Node is TTryCatchNode then 
  begin 
    PushScope; 
    Analyze(TTryCatchNode(Node).TryBlock); 
    PopScope; 
    
    PushScope; 
    if TTryCatchNode(Node).CatchVar <> '' then
    begin
      DeclareSymbol(TTryCatchNode(Node).CatchVar, nil); 
      MarkUsed(TTryCatchNode(Node).CatchVar, Node); 
    end;
    
    if TTryCatchNode(Node).CatchBlock <> nil then
      Analyze(TTryCatchNode(Node).CatchBlock); 
    PopScope; 
    
    if TTryCatchNode(Node).FinallyBlock <> nil then 
    begin 
      PushScope; 
      Analyze(TTryCatchNode(Node).FinallyBlock); 
      PopScope; 
    end; 
  end else 
  
  if Node is TUnaryOpNode  then Analyze(TUnaryOpNode(Node).Expr) else 
  if Node is TBinaryOpNode then 
  begin 
    Analyze(TBinaryOpNode(Node).Left); 
    Analyze(TBinaryOpNode(Node).Right); 
  end else 
  if Node is TTernaryNode then 
  begin 
    Analyze(TTernaryNode(Node).Condition); 
    Analyze(TTernaryNode(Node).TrueBranch); 
    Analyze(TTernaryNode(Node).FalseBranch); 
  end else 
  if Node is TReturnNode then Analyze(TReturnNode(Node).Expr) else 
  if Node is TYieldNode  then Analyze(TYieldNode(Node).Expr)  else 
  if Node is TLockNode   then Analyze(TLockNode(Node).Body)   else 
  if Node is TDeferNode  then Analyze(TDeferNode(Node).Body); 
end;

constructor TCachedModule.Create(const APath: string; ADict: TDictValue);
begin
  FilePath := APath;
  ExportedData := ADict;
  if Assigned(ExportedData) then ExportedData.Retain; // Amankan dari GC
end;

destructor TCachedModule.Destroy;
begin
  if Assigned(ExportedData) then ExportedData.Release;
  inherited;
end;

constructor TModuleManager.Create;
begin
  FCache := TModuleMap.Create; // HAPUS parameter True, TFPGMap tidak memiliki fitur OwnsObjects
  FCache.Sorted := True;       // Binary Search O(log N) untuk Instan Load
  FLock := TCriticalSection.Create;
end;

destructor TModuleManager.Destroy;
var
  i: Integer;
begin
  if Assigned(FLock) then
    FLock.Acquire;
  try
    if Assigned(FCache) then
    begin
      for i := 0 to FCache.Count - 1 do
        if Assigned(FCache.Data[i]) then
          FCache.Data[i].Free;
      FCache.Free;
    end;
  finally
    if Assigned(FLock) then
      FLock.Release;
  end;
  if Assigned(FLock) then FLock.Free;
  inherited;
end;

function TModuleManager.TryGetModule(const APath: string; out OutDict: TDictValue): Boolean;
var
  Idx: Integer;
begin
  Result := False;
  OutDict := nil;
  FLock.Acquire;
  try
    Idx := FCache.IndexOf(APath);
    if Idx <> -1 then
    begin
      OutDict := FCache.Data[Idx].ExportedData;
      // Amankan referensi objek sebelum Lock dilepas
      if Assigned(OutDict) then OutDict.Retain; 
      Result := True;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TModuleManager.AddModule(const APath: string; ADict: TDictValue);
begin
  FLock.Acquire;
  try
    if FCache.IndexOf(APath) = -1 then
      FCache.Add(APath, TCachedModule.Create(APath, ADict));
  finally
    FLock.Release;
  end;
end;

procedure TModuleManager.MarkCacheRoots;
var i: Integer;
begin
  FLock.Acquire;
  try
    for i := 0 to FCache.Count - 1 do
      if Assigned(FCache.Data[i].ExportedData) then 
        FCache.Data[i].ExportedData.Mark;
  finally
    FLock.Release;
  end;
end;

constructor TPascakEngine.Create;
begin
  inherited Create;
  FIsRunning := False;
  FIsShuttingDown := False;
  FMemQuota := 256 * 1024 * 1024;
  FMaxExecTimeMs := 0;
  FMaxInstructions := 0;
  FObfuscateCache := False;   // ✨ PHASE 6
  
  InitializeRuntime;
end;

destructor TPascakEngine.Destroy;
begin
  if not FIsShuttingDown then
    Shutdown;
  TeardownRuntime;
  inherited;
end;

procedure TPascakEngine.InitializeRuntime;
begin
  // ✅ Auto-configure SQLite library path
  ConfigureSQLiteLibrary;
  
  // ✨ FIX: Reset GCurrentContext ke nil dulu
  GCurrentContext := nil;
  
  // 1. Thread-local error handler
  if not Assigned(errMSG) then
    errMSG := Terror.Create;
  
  // 2. Engine context PERTAMA
  FContext := TEngineContext.Create;
  
  if not Assigned(FContext) then
    raise EScriptFatalError.Create('Gagal membuat engine context');
  
  FContext.OwnerEngine := Self;
  FContext.MemQuota := FMemQuota;
  FContext.ObfuscationKey := BytecodeObfuscationKey;
  
  // ⚠️ JANGAN SET GCurrentContext DI SINI!
  // Set setelah semua sub-object siap
  
  try
    // 3. Global native environment (fallback register ke GLOBAL karena context belum di-set)
    FGlobalEnv := TSymbolTable.Create(nil);
    FGlobalEnv.Retain;
    FGlobalEnv.Context := FContext;
    FContext.GlobalEnv := FGlobalEnv;
    
    // 4. Built-in registries
    if ArrayMethodsRegistry = nil then
      InitBuiltInRegistries;
    
    // 5. Native functions
    initNativeCode(FGlobalEnv);
    
    // 6. Module manager
    FModuleManager := TModuleManager.Create;
    FContext.ModuleManager := FModuleManager;
    
    // 7. Event emitter
    FEventEmitter := TNativeEventEmitter.Create;
    FContext.EventEmitter := FEventEmitter;
    
    // 8. Event loop
    FEventLoop := TEventLoop.Create;
    FContext.EventLoop := FEventLoop;
    
    // 9. Worker pool
    // v1.9.1: lazy worker pool (created on first use).
    // Opt-in eager via PASCAK_WORKER_POOL=eager (for production servers).
    if GetEnvironmentVariable('PASCAK_WORKER_POOL') = 'eager' then
    begin
      FWorkerPool := TWorkerPool.Create(8, FContext);
      FContext.WorkerPool := FWorkerPool;
    end
    else
      FWorkerPool := nil;
    FContext.WorkerPool := FWorkerPool;

    // 10. Profiler & AllocTracker
    FProfiler := TProfiler.Create;
    FContext.Profiler := FProfiler;
    
    FAllocTracker := TAllocationTracker.Create;
    FContext.AllocTracker := FAllocTracker;
    
    // ✅ TAHAP D-1: Debug server (stub — di-Start hanya jika enabled)
    FDebugServer := TDebugServer.Create;
    FContext.DebugServer := FDebugServer;   
    
    // 11. SQLite connections
    FContext.SQLiteConnections := TObjectList.Create(True);
    
    // 12. Loaded DLLs
    FContext.LoadedDLLs := TList.Create;
    
    // 13. DMA pointers
    FContext.DMAPointers := TList.Create;
    
    // ✨ FIX: SET CONTEXT PALING AKHIR setelah semua siap
    GCurrentContext := FContext;
    
    FIsRunning := True;
  except
    // Rollback jika ada error
    if GCurrentContext = FContext then
      GCurrentContext := nil;
    if Assigned(FContext) then
    begin
      FContext.Free;
      FContext := nil;
    end;
    raise;
  end;
end;

procedure TPascakEngine.SetObfuscateCache(Enabled: Boolean);
begin
  FObfuscateCache := Enabled;
end;

procedure TPascakEngine.SetExecPolicy(const Config: TValue);
var
  Policy: TExecPolicy;
begin
  Policy := TExecPolicy.Create;
  try
    ApplyExecPolicyDict(Policy, Config);
    // No qualification needed — ProcSetExecPolicy unik
    ProcSetExecPolicy(Policy);
  finally
    Policy.Free;
  end;

  if Assigned(FContext) then
    FContext.ExecScriptPolicyLocked := True;
end;

procedure TPascakEngine.SetExecPolicyFromJson(const JsonStr: string);
var
  Data: TJSONData;
  Val: TValue;
begin
  Data := nil;
  try
    Data := GetJSON(JsonStr);
  except
    raise EScriptRuntimeError.Create(
      'SetExecPolicyFromJson: JSON tidak valid');
  end;

  try
    Val := ConvertJSONToTValue(Data, 0);
    try
      SetExecPolicy(Val);
    finally
      Val.Free;
    end;
  finally
    Data.Free;
  end;
end;

procedure TPascakEngine.LockExecPolicy;
begin
  if Assigned(FContext) then
    FContext.ExecScriptPolicyLocked := True;
end;

procedure TPascakEngine.TeardownRuntime;
var
  i: Integer;
begin

  FIsShuttingDown := True;
  if Assigned(FContext) then
    FContext.FShuttingDown := True;

  // 1. Worker pool
  if Assigned(FWorkerPool) then 
  begin 
    FWorkerPool.Free; 
    if GlobalWorkerPool = FWorkerPool then GlobalWorkerPool := nil;
    FWorkerPool := nil;
  end
  else if Assigned(FContext) and Assigned(FContext.WorkerPool) then
  begin
    FContext.WorkerPool.Free;
    FContext.WorkerPool := nil;
  end;
  
  // 2. Event loop
  if Assigned(FEventLoop) then 
  begin 
    FEventLoop.Free; 
    if GlobalEventLoop = FEventLoop then GlobalEventLoop := nil;
    FEventLoop := nil;
  end;
  
  // 3. Event emitter
  if Assigned(FEventEmitter) then 
  begin 
    FEventEmitter.Free; 
    if GlobalEventEmitter = FEventEmitter then GlobalEventEmitter := nil;
    FEventEmitter := nil;
  end;
  
  // 4. Module manager
  if Assigned(FModuleManager) then 
  begin 
    FModuleManager.Free; 
    if GlobalModuleManager = FModuleManager then GlobalModuleManager := nil;
    FModuleManager := nil;
  end;
  
  // 5. Profiler & AllocTracker
  if Assigned(FProfiler) then begin FProfiler.Free; FProfiler := nil; end;
  if Assigned(FAllocTracker) then begin FAllocTracker.Free; FAllocTracker := nil; end;
  
  // ✅ TAHAP D-1: Debug server
  if Assigned(FDebugServer) then 
  begin 
    FDebugServer.Free; 
    if Assigned(FContext) then FContext.DebugServer := nil;
    FDebugServer := nil; 
  end;  
  
  // 6. SQLite cleanup
  if Assigned(FContext) and Assigned(FContext.SQLiteConnections) then
  begin
    for i := 0 to FContext.SQLiteConnections.Count - 1 do
    begin
      if Assigned(FContext.SQLiteConnections[i]) then
      begin
        if TSQLite3Connection(FContext.SQLiteConnections[i]).Connected then
        begin
          if Assigned(TSQLite3Connection(FContext.SQLiteConnections[i]).Transaction) and 
             TSQLite3Connection(FContext.SQLiteConnections[i]).Transaction.Active then
            TSQLite3Connection(FContext.SQLiteConnections[i]).Transaction.Rollback;
          TSQLite3Connection(FContext.SQLiteConnections[i]).Close;
        end;
      end;
    end;
    FContext.SQLiteConnections.Free;
    FContext.SQLiteConnections := nil;
  end;
  
  // 7. DLLs
  if Assigned(FContext) and Assigned(FContext.LoadedDLLs) then
  begin
    for i := 0 to FContext.LoadedDLLs.Count - 1 do
    begin
      try UnloadLibrary(TLibHandle(FContext.LoadedDLLs[i])); except end;
    end;
    FContext.LoadedDLLs.Free;
    FContext.LoadedDLLs := nil;
  end;
  
  // 8. DMA pointers
  if Assigned(FContext) and Assigned(FContext.DMAPointers) then
  begin
    for i := 0 to FContext.DMAPointers.Count - 1 do
      FreeMem(FContext.DMAPointers[i]);
    FContext.DMAPointers.Free;
    FContext.DMAPointers := nil;
  end;
  
  // 9. Global env
  if Assigned(FGlobalEnv) then 
  begin 
    FGlobalEnv.Release; 
    FGlobalEnv := nil;
  end;
  
  // 10. Context (yang akan cleanup GC lists & arena)
  if Assigned(FContext) then
  begin
    FContext.Release;  
    FContext := nil;
  end;
  
  // 10b. ✅ FASE 1.1: Sekarang aman clear GCurrentContext.
  // Semua TValue yang di-alloc pada context ini sudah di-free (atau
  // akan di-free via global fallback setelah ini, tapi counter mereka
  // sudah di-decrement dengan benar sebelum context mati).
  if GCurrentContext <> nil then
    GCurrentContext := nil;
  
  // 11. errMSG
  if Assigned(errMSG) then 
  begin 
    errMSG.Free; 
    errMSG := nil; 
  end;
end;

procedure TPascakEngine.SetMemoryQuota(Bytes: Int64);
begin
  // ✨ FIX A3 (Phase 7.5): Cek FIsShuttingDown, bukan FIsRunning
  if FIsShuttingDown then
    raise EScriptRuntimeError.Create('Engine sudah dalam proses shutdown');
  
  FMemQuota := Bytes;
  GlobalMemQuota := Bytes;
  
  if Assigned(FContext) then
    FContext.MemQuota := Bytes;
end;

procedure TPascakEngine.SetMaxExecutionTime(Ms: QWord);
begin
  FMaxExecTimeMs := Ms;
end;

procedure TPascakEngine.SetMaxInstructions(Count: Int64);
begin
  FMaxInstructions := Count;
end;

procedure TPascakEngine.RegisterNative(const Name: string; Func: TNativeRoutine);
begin
  if not Assigned(FGlobalEnv) then Exit;
  FGlobalEnv.DefineVar(Name, TValue.CreateNative(Func), False);
end;

procedure TPascakEngine.RegisterValue(const Name: string; Val: TValue);
begin
  if not Assigned(FGlobalEnv) then Exit;
  FGlobalEnv.DefineVar(Name, Val, False);
end;

procedure TPascakEngine.RegisterModule(const Path, Source: string);
var
  SubLex: TLexer;
  SubPars: TParser;
  SubRoot: TBlockNode;
  SubComp: TCompiler;
  SubVM: TVM;
  TempScope: TSymbolTable;
  ExportedDict: TDictValue;
begin
  SubLex := TLexer.Create(Source);
  SubPars := TParser.Create(SubLex);
  TempScope := TSymbolTable.Create(FGlobalEnv);
  SubVM := nil;
  SubRoot := nil;
  SubComp := nil;
  try
    SubRoot := SubPars.ParseMainProgram;
    SubComp := TCompiler.Create;
    SubVM := TVM.Create(TempScope);
    
    SubComp.Compile(SubRoot, True);
    SubComp.Chunk.OptimizeBytecode;
    
    SubVM.Run(SubComp.Chunk).Free;
    
    ExportedDict := TempScope.GetExportedDict;
    try
      FModuleManager.AddModule(Path, ExportedDict);
    finally
      // AddModule sudah Retain, kita lepas ref lokal
      ExportedDict.Release;
    end;
  finally
    if Assigned(SubVM) then SubVM.Free;
    if Assigned(SubComp) then SubComp.Free;
    if Assigned(SubRoot) then SubRoot.Free;
    TempScope.Release;
    SubPars.Free;
    SubLex.Free;
  end;
end;

function TPascakEngine.CompileSource(const Source, SourceName: string): TChunk;
var
  LocalLex: TLexer;
  LocalPars: TParser;
  LocalRoot: TBlockNode;
  LocalComp: TCompiler;
  LocalOpt: TCSEOptimizer;
  LocalDCE: TDeadCodeAnalyzer;
begin
  LocalLex := TLexer.Create(Source);
  LocalPars := TParser.Create(LocalLex);
  LocalRoot := nil;
  LocalComp := nil;
  Result := nil;
  try
    LocalRoot := LocalPars.ParseMainProgram;
    if not Assigned(LocalRoot) then
      raise EScriptFatalError.Create('Parser mengembalikan AST kosong untuk ' + SourceName);
    
    // Phase 1: Dead code analysis
    LocalDCE := TDeadCodeAnalyzer.Create(FGlobalEnv);
    try
      LocalDCE.Analyze(LocalRoot);
    finally
      LocalDCE.Free;
    end;
    
    // Phase 2: Peephole & CSE
    LocalOpt := TCSEOptimizer.Create;
    try
      LocalOpt.OptimizeBlock(LocalRoot);
    finally
      LocalOpt.Free;
    end;
    
    // Phase 3: Compile to bytecode
    LocalComp := TCompiler.Create;
    LocalComp.Compile(LocalRoot, True);
    LocalComp.Chunk.OptimizeBytecode;
    //OptimizeLoopBytecode(LocalComp.Chunk);
    LocalComp.Chunk.SourceFile := SourceName;
    
    // Transfer ownership
    Result := LocalComp.Chunk;
    LocalComp.FChunk := nil;
  finally
    if Assigned(LocalComp) then LocalComp.Free;
    if Assigned(LocalRoot) then LocalRoot.Free;
    LocalPars.Free;
    LocalLex.Free;
  end;
end;

function TPascakEngine.LoadOrCompile(const SourcePath: string; 
  out CacheHit: Boolean): TChunk;
var
  SourceCode: string;
  CachePath: string;
  CacheFile: TFileStream;
  Magic: array[0..3] of AnsiChar;
  Vers: Integer;
  Flags: Cardinal;
  Timestamp: QWord;
  StoredHash: Cardinal;
  CurrentHash: Cardinal;
  i: Integer;
begin
  CacheHit := False;
  SourceCode := LoadScriptFromFile(SourcePath);
  if SourceCode = '' then
    raise EScriptRuntimeError.Create('File kosong: ' + SourcePath);
  
  // Hitung hash source saat ini
  CurrentHash := 0;
  for i := 1 to Length(SourceCode) do
    CurrentHash := (CurrentHash xor Cardinal(Ord(SourceCode[i]))) * Cardinal(16777619);
  
  CachePath := SourcePath + '.pbc';
  
  // Coba load cache
  if SysUtils.FileExists(CachePath) then
  begin
    try
      CacheFile := TFileStream.Create(CachePath, fmOpenRead or fmShareDenyNone);
      try
        CacheFile.ReadBuffer(Magic, 4);
        if string(Magic) = 'PSCK' then
        begin
          CacheFile.ReadBuffer(Vers, SizeOf(Integer));
          CacheFile.ReadBuffer(Flags, SizeOf(Cardinal));
          CacheFile.ReadBuffer(Timestamp, SizeOf(QWord));
          CacheFile.ReadBuffer(StoredHash, SizeOf(Cardinal));
          
          if (Vers >= PSCK_VERSION_MIN_SUPPORTED) and 
             (Vers <= PSCK_VERSION_CURRENT) and
             (StoredHash = CurrentHash) then
          begin
            // Cache valid — load
            Result := TChunk.Create;
            Result.SourceFile := SourcePath;
            CacheFile.Position := 4 + SizeOf(Integer) + SizeOf(Cardinal) + 
                                   SizeOf(QWord) + SizeOf(Cardinal);
            Result.LoadFromStream(CacheFile);
            CacheHit := True;
            Exit;
          end;
        end;
      finally
        CacheFile.Free;
      end;
    except
      // Cache corrupt — abaikan, compile ulang
    end;
  end;
  
  // Cache miss — compile
  Result := CompileSource(SourceCode, SourcePath);
  
  // Save cache
  try
    Result.SaveToFile(CachePath, FObfuscateCache);  
  except
    // Gagal save cache bukan fatal
  end;
end;

procedure DumpChunk(const C: TChunk; const SrcName: string);
var I: Integer;
begin
  WriteLn('=== Bytecode dump: ', SrcName, ' (', C.CodeCount, ' instructions) ===');
  for I := 0 to C.CodeCount - 1 do
    WriteLn('[', I, '] ',
      OpcodeName(C.Code[I].OpCode), ' ',
      C.Code[I].Operand, ' ',
      C.Code[I].Operand2, ' ',
      C.Code[I].Operand3);
  WriteLn('=== End bytecode dump ===');
end;

function TPascakEngine.ExecuteChunk(Chunk: TChunk; OutVM: TVM): TValue;
var
  LocalVM: TVM;
begin
  LocalVM := TVM.Create(FGlobalEnv);
  try
    // Apply watchdog config
    LocalVM.MaxExecutionTimeMs := FMaxExecTimeMs;
    LocalVM.MaxInstructions := FMaxInstructions;
    
    Result := LocalVM.Run(Chunk);
  finally
    if Assigned(OutVM) then
      OutVM := LocalVM
    else
      LocalVM.Free;
  end;
end;

procedure TPascakEngine.SetDebugEnabled(Enabled: Boolean);
begin
  if Enabled then
  begin
    if Assigned(FDebugServer) then
      FDebugServer.Start;    // blocking handshake
  end
  else
  begin
    if Assigned(FDebugServer) then
      FDebugServer.Stop;
  end;
end;

function TPascakEngine.ExecuteString(const Source: string; 
  const SourceName: string): TValue;
var
  BytecodeChunk: TChunk;
  LocalVM: TVM;
  SavedQuota: Int64;
  SavedUsage: Int64;
begin
  if FIsShuttingDown then
    raise EScriptRuntimeError.Create('Engine sudah shutdown');

  // ✨ PHASE 7: Save/restore global quota untuk isolation
  SavedQuota := GlobalMemQuota;
  SavedUsage := GlobalMemUsage;
  GlobalMemQuota := FMemQuota;
  GlobalMemUsage := FContext.MemUsage;
  
  FIsRunning := True;
  try
    BytecodeChunk := CompileSource(Source, SourceName);
    { v1.11.46: Phase 0 bytecode dump }
    if GDumpBytecode then
      DumpChunk(BytecodeChunk, SourceName);
    try
      LocalVM := TVM.Create(FGlobalEnv);
      try
        LocalVM.MaxExecutionTimeMs := FMaxExecTimeMs;
        LocalVM.MaxInstructions := FMaxInstructions;
        Result := LocalVM.Run(BytecodeChunk);
        { v1.11.46: Phase 0 profile report }
        if GProfileEnabled then
          PrintProfileReport;
      finally
        LocalVM.Free;
      end;
    finally
      BytecodeChunk.Free;
    end;
  finally
    // Simpan usage kembali ke context
    FContext.MemUsage := GlobalMemUsage;
    GlobalMemQuota := SavedQuota;
    GlobalMemUsage := SavedUsage;
    
    FIsRunning := False;
  end;
end;

function TPascakEngine.ExecuteFile(const Path: string): TValue;
var
  SafePath: string;
  BytecodeChunk: TChunk;
  LocalVM: TVM;
  CacheHit: Boolean;
begin
  SafePath := GetSafeSandboxedPath(Path);
  
  // ✨ PHASE 4: Gunakan LoadOrCompile untuk caching
  BytecodeChunk := LoadOrCompile(SafePath, CacheHit);
  { v1.11.46: Phase 0 bytecode dump }
  if GDumpBytecode then
    DumpChunk(BytecodeChunk, SafePath);
  try
    LocalVM := TVM.Create(FGlobalEnv);
    try
      LocalVM.MaxExecutionTimeMs := FMaxExecTimeMs;
      LocalVM.MaxInstructions := FMaxInstructions;
      Result := LocalVM.Run(BytecodeChunk);
      { v1.11.46: Phase 0 profile report }
      if GProfileEnabled then
        PrintProfileReport;
    finally
      LocalVM.Free;
    end;
  finally
    BytecodeChunk.Free;
  end;
end;

function TPascakEngine.CallFunction(const Name: string; 
  const Args: array of TValue): TValue;
var
  TargetFunc: TValue;
  TempChunk: TChunk;
  LocalVM: TVM;
  i: Integer;
begin
  // Resolve function dari global env
  TargetFunc := FGlobalEnv.GetVar(Name);
  try
    if TargetFunc.DataType <> dtFunction then
      raise EScriptRuntimeError.CreateFmt(
        'CallFunction: "%s" bukan fungsi (tipe: %d)', [Name, Ord(TargetFunc.DataType)]);
    
    // Build temporary chunk yang call fungsi ini
    TempChunk := TChunk.Create;
    try
      TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(TargetFunc.Clone));
      for i := 0 to High(Args) do
        TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(Args[i].Clone));
      TempChunk.AddInstruction(opcCall, Length(Args));
      TempChunk.AddInstruction(opcHalt);
      
      LocalVM := TVM.Create(FGlobalEnv);
      try
        LocalVM.MaxExecutionTimeMs := FMaxExecTimeMs;
        LocalVM.MaxInstructions := FMaxInstructions;
        Result := LocalVM.Run(TempChunk);
      finally
        LocalVM.Free;
      end;
    finally
      TempChunk.Free;
    end;
  finally
    TargetFunc.Free;
  end;
end;

procedure TPascakEngine.RunEventLoop;
begin
  if not Assigned(FEventLoop) then Exit;

  // v1.9.4 fix: skip blocking loop when script returned naturally with
  // no pending timers/IO tasks. Previously `RunLoop` (repeat..until False)
  // hung forever because IsShuttingDown was only set AFTER this call.
  //
  // Pattern that broke: gui.start(); sleep(N); -- script returns naturally,
  // no shutdown signal, RunLoop hangs.
  //
  // gui.run() pattern still works -- it calls FEventLoop.RunLoop directly
  // (bypasses this function), so its blocking behavior is unaffected.
  if not FEventLoop.HasPendingTasks then Exit;

  FEventLoop.RunLoop(FGlobalEnv);
end;

procedure TPascakEngine.Shutdown;
begin
  if FIsShuttingDown then Exit;
  InterlockedExchange(IsShuttingDown, 1);
  FIsShuttingDown := True;
end;

function TPascakEngine.GetMemoryUsage: Int64;
begin
  Result := GlobalMemUsage;
end;

function TPascakEngine.GetActiveVMs: Integer;
begin
  Result := 0;
  if Assigned(ActiveVMs) then
  begin
    GCRootLock.Acquire;
    try
      Result := ActiveVMs.Count;
    finally
      GCRootLock.Release;
    end;
  end;
end;

function TPascakEngine.GetGCStats: string;
var
  Gen0Count, Gen1Count, ZombieCount: Integer;
begin
  MemLock.Acquire;
  try
    if Assigned(Gen0Objects) then Gen0Count := Gen0Objects.Count else Gen0Count := 0;
    if Assigned(Gen1Objects) then Gen1Count := Gen1Objects.Count else Gen1Count := 0;
  finally
    MemLock.Release;
  end;
  
  ZombieLock.Acquire;
  try
    if Assigned(ZombieQueue) then ZombieCount := ZombieQueue.Count else ZombieCount := 0;
  finally
    ZombieLock.Release;
  end;
  
  Result := Format('GC: Gen0=%d Gen1=%d Zombie=%d Mem=%d/%d bytes (%.1f%%)',
    [Gen0Count, Gen1Count, ZombieCount, GlobalMemUsage, GlobalMemQuota,
     100.0 * GlobalMemUsage / GlobalMemQuota]);
end;

constructor TEngineContext.Create;
begin
  inherited Create;
  FEngineMagic := ENGINE_MAGIC_CONST;   
  FRefCount := 1;  
  OwnerEngine := nil;
  GlobalEnv := nil;
  ModuleManager := nil;
  EventLoop := nil;
  WorkerPool := nil;
  EventEmitter := nil;
  Workers := nil;
  DebugServer := nil;
  Profiler := nil;
  AllocTracker := nil;
  SQLiteConnections := nil;
  LoadedDLLs := nil;
  DMAPointers := nil;
  ModuleCache := nil;
  MemQuota := 256 * 1024 * 1024;
  MemUsage := 0;
  FShuttingDown := False;
  ObfuscationKey := 'Pascak-Default-Key-Change-Me';
  ExecScriptPolicyLocked := False;   // default: script boleh set policy
  
  // ✨ PHASE 8: Inisialisasi per-engine GC & Arena
  Gen0Objects := TList.Create;
  Gen1Objects := TList.Create;
  ZombieQueue := TList.Create;
  ArenaBlocks := nil;
  GCLock := TCriticalSection.Create;
  MemLock := TCriticalSection.Create;
  ZombieLock := TCriticalSection.Create;
  ArenaLock := TCriticalSection.Create;
  IsGCRunning := 0;
  
  // ✨ FIX P1: Init arena bump state — WAJIB nil!
  CurrentArenaBlock := nil;
  CurrentArenaBumpPtr := nil;
  CurrentArenaBumpEnd := nil;
  
  AllocationCounter := 0;
  GCTickThreshold := 65536;   // Mulai dengan 64K alokasi
  LastGCTime := 0;  
end;

destructor TEngineContext.Destroy;
var
  i: Integer;
  Block, NextBlock: PArenaBlock;
begin
  FEngineMagic := 0;
  FIsTearingDown := True;
  
  // B.2.5 NOTE: GlobalEnv cleanup di-skip saat shutdown.
  // Leak 16 KB per exit by design — hindari cascade AV.
  // Heaptrace akan report "239 unfreed" tapi production OK.
  // Cleanup sebenarnya: OS reclaim saat process exit.
  // Kalau mau di-verify: cek `IsShuttingDown` guard di TSymbolTable.ClearMap.
  
  if Assigned(Gen0Objects) then
  begin
    // Freeze semua refcount agar tidak ada cascade saat Free di tempat lain
    for i := 0 to Gen0Objects.Count - 1 do
    begin
      if Assigned(Gen0Objects[i]) then
        TGCManagedObject(Gen0Objects[i]).FRefCount := 9999999;
    end;
    Gen0Objects.Clear;
    Gen0Objects.Free;
    Gen0Objects := nil;
  end;
  
  if Assigned(Gen1Objects) then
  begin
    for i := 0 to Gen1Objects.Count - 1 do
    begin
      if Assigned(Gen1Objects[i]) then
        TGCManagedObject(Gen1Objects[i]).FRefCount := 9999999;
    end;
    Gen1Objects.Clear;
    Gen1Objects.Free;
    Gen1Objects := nil;
  end;
  
  if Assigned(ZombieQueue) then
  begin
    for i := 0 to ZombieQueue.Count - 1 do
    begin
      if Assigned(ZombieQueue[i]) then
        TGCManagedObject(ZombieQueue[i]).FRefCount := 9999999;
    end;
    ZombieQueue.Clear;
    ZombieQueue.Free;
    ZombieQueue := nil;
  end;
  
  // Cleanup arena blocks
  if Assigned(ArenaLock) then
  begin
    ArenaLock.Acquire;
    try
      Block := ArenaBlocks;
      while Block <> nil do
      begin
        NextBlock := Block^.Next;
        if Assigned(Block^.Data) then FreeMem(Block^.Data);
        Dispose(Block);
        Block := NextBlock;
      end;
      ArenaBlocks := nil;
    finally
      ArenaLock.Release;
    end;
  end;
  
  if Assigned(Workers) then
  begin
    Workers.Free;
    Workers := nil;
  end;
  
  if Assigned(ModuleCache) then
  begin
    ModuleCache.Free;
    ModuleCache := nil;
  end;
  
  if Assigned(GCLock) then begin GCLock.Free; GCLock := nil; end;
  if Assigned(MemLock) then begin MemLock.Free; MemLock := nil; end;
  if Assigned(ZombieLock) then begin ZombieLock.Free; ZombieLock := nil; end;
  if Assigned(ArenaLock) then begin ArenaLock.Free; ArenaLock := nil; end;
  
  inherited;
end;

function TEngineContext.AllocateQuota(Size: Int64): Boolean;
var
  NewUsage: Int64;
begin
  // Thread-safe atomic add
  NewUsage := InterlockedExchangeAdd64(MemUsage, Size) + Size;
  if (MemQuota > 0) and (NewUsage > MemQuota) then
  begin
    InterlockedExchangeAdd64(MemUsage, -Size);   // rollback
    Exit(False);
  end;
  Result := True;
end;

procedure TEngineContext.FreeQuota(Size: Int64);
begin
  InterlockedExchangeAdd64(MemUsage, -Size);
end;

function TEngineContext.AllocateFromArena(Size: Integer): Pointer;
var
  NewBlock: PArenaBlock;
  LocalAlign: Integer;
  BlockSize: Integer;
begin
  Result := nil;

  // ✅ FIX: Guard terhadap Size <= 0 dari caller yang belum di-init.
  if Size <= 0 then
    Size := (TValue.InstanceSize + 15) and not 15;

  LocalAlign := (Size + 15) and not 15;
  if LocalAlign < 16 then LocalAlign := 16;   // safety net tambahan

  BlockSize := ARENA_BLOCK_CAPACITY * LocalAlign;
  
  // ✨ FIX: Guard ArenaLock sebelum Acquire
  if not Assigned(ArenaLock) then
  begin
    // Fallback: alokasi dari OS langsung
    GetMem(Result, LocalAlign);
    Exit;
  end;
  
  ArenaLock.Acquire;
  try
    // Fast path: bump pointer masih punya ruang
    if (CurrentArenaBumpPtr <> nil) and 
       (CurrentArenaBumpEnd <> nil) and
       (CurrentArenaBumpEnd > CurrentArenaBumpPtr) and
       (CurrentArenaBumpPtr + LocalAlign <= CurrentArenaBumpEnd) then
    begin
      Result := CurrentArenaBumpPtr;
      Inc(CurrentArenaBumpPtr, LocalAlign);
      Exit;
    end;
    
    // Slow path: alokasi blok baru
    New(NewBlock);
    GetMem(NewBlock^.Data, BlockSize);
    
    // Insert di head
    NewBlock^.Next := ArenaBlocks;
    ArenaBlocks := NewBlock;
    
    // Update bump state
    CurrentArenaBlock := NewBlock;
    CurrentArenaBumpPtr := NewBlock^.Data + LocalAlign;
    CurrentArenaBumpEnd := NewBlock^.Data + BlockSize;
    
    Result := NewBlock^.Data;
  finally
    ArenaLock.Release;
  end;
end;

procedure TEngineContext.RegisterGCObject(Obj: TObject);
begin
  // Delegate ke global function yang sudah context-aware
  // (RegisterGC membaca GCurrentContext dan pakai Ctx.Gen0Objects)
  RegisterGC(Obj);
end;

procedure TEngineContext.UnregisterGCObject(Obj: TObject);
begin
  // Delegate ke global function yang sudah context-aware
  // (UnregisterGC membaca GCurrentContext dan pakai Ctx.Gen0Objects/Gen1Objects/ZombieQueue)
  UnregisterGC(Obj);
end;

procedure TEngineContext.Retain;
begin
  InterlockedIncrement(FRefCount);
end;

procedure TEngineContext.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

{ ====================================================================
  TDebugServer Implementation
  ==================================================================== }
constructor TDebugServer.Create;
begin
  inherited Create;
  FInput := nil;
  FOutput := nil;
  FSequence := 0;
  FBreakpointCount := 0;
  SetLength(FBreakpoints, 0);
  FStepMode := dsmNone;
  FIsStopped := False;
  FIsPaused := False;
  FEnabled := False;
  FLock := TCriticalSection.Create;
end;

destructor TDebugServer.Destroy;
begin
  Stop;
  FLock.Free;
  inherited;
end;

{$IFDEF WINDOWS}
function GetStdInputHandle: THandle;
begin
  Result := GetStdHandle(STD_INPUT_HANDLE);
end;

function GetStdOutputHandle: THandle;
begin
  Result := GetStdHandle(STD_OUTPUT_HANDLE);
end;
{$ENDIF}

procedure TDebugServer.Start;
var
  InHandle, OutHandle: THandle;
  IsInvalidIn, IsInvalidOut: Boolean;
  Seq: Integer;
  Method: string;
  Params: TJSONObject;
  HandshakeDone: Boolean;
begin
  FLock.Acquire;
  try
    if FEnabled then Exit;
    
    {$IFDEF WINDOWS}
      InHandle  := GetStdHandle(STD_INPUT_HANDLE);
      OutHandle := GetStdHandle(STD_OUTPUT_HANDLE);
      IsInvalidIn  := (InHandle = INVALID_HANDLE_VALUE) or (InHandle = 0);
      IsInvalidOut := (OutHandle = INVALID_HANDLE_VALUE) or (OutHandle = 0);
    {$ELSE}
      InHandle  := 0;
      OutHandle := 1;
      IsInvalidIn  := False;
      IsInvalidOut := False;
    {$ENDIF}
    
    try
      if not IsInvalidIn then
        FInput := THandleStream.Create(InHandle);
      if not IsInvalidOut then
        FOutput := THandleStream.Create(OutHandle);
    except
      if Assigned(FInput) then begin FInput.Free; FInput := nil; end;
      if Assigned(FOutput) then begin FOutput.Free; FOutput := nil; end;
    end;
    
    FEnabled := Assigned(FInput) and Assigned(FOutput);
  finally
    FLock.Release;
  end;
  
  // ✅ D-1: handshake — baca request sampai configurationDone.
  // Client akan mengirim: initialize, launch, setBreakpoints, configurationDone.
  if FEnabled then
  begin
    FIsDraining := True;
    HandshakeDone := False;
    while FEnabled and not HandshakeDone do
    begin
      if ReadMessage(Seq, Method, Params) then
      begin
        try
          HandleRequest(Method, Params, Seq);
        finally
          if Assigned(Params) then Params.Free;
        end;
        if Method = 'configurationDone' then
          HandshakeDone := True;
      end
      else
        Sleep(5);
    end;
    FIsDraining := False;
  end;
end;

procedure TDebugServer.Stop;
begin
  FLock.Acquire;
  try
    FEnabled := False;
    if Assigned(FInput) then begin FInput.Free; FInput := nil; end;
    if Assigned(FOutput) then begin FOutput.Free; FOutput := nil; end;
  finally
    FLock.Release;
  end;
end;

function TDebugServer.ReadMessage(out Seq: Integer; out Method: string; 
  out Params: TJSONObject): Boolean;
var
  Header: string;
  ContentLen: Integer;
  Content: string;
  C: AnsiChar;
  JSONData: TJSONData;
  Root: TJSONObject;
  PObj: TJSONData;
  P, LineEnd: Integer;
begin
  Seq := 0;
  Method := '';
  Params := nil;
  Result := False;
  
  if not Assigned(FInput) then Exit;
  
  // Baca header (content-length)
  ContentLen := 0;
  Header := '';
  try
    while FInput.Read(C, 1) = 1 do
    begin
      Header := Header + Char(C);
      if (Length(Header) >= 4) and 
         (Copy(Header, Length(Header) - 3, 4) = #13#10#13#10) then
        Break;
      if Length(Header) > 1024 then Exit;
    end;
  except
    Exit;
  end;
  
  P := Pos('Content-Length:', Header);
  if P = 0 then Exit;
  LineEnd := PosEx(#13#10, Header, P + 15);
  if LineEnd = 0 then Exit;
  ContentLen := StrToIntDef(Trim(Copy(Header, P + 15, LineEnd - P - 15)), 0);
  if ContentLen <= 0 then Exit;
  
  SetLength(Content, ContentLen);
  if FInput.Read(Content[1], ContentLen) <> ContentLen then Exit;
  
  JSONData := nil;
  try
    try
      JSONData := GetJSON(Content);
    except
      Exit;
    end;
    
    if not Assigned(JSONData) then Exit;
    
    if JSONData.JSONType = jtObject then
    begin
      Root := TJSONObject(JSONData);
      
      // ✅ D-1: extract seq
      Seq := Root.Get('seq', 0);
      FLastSeq := Seq;
      
      Method := Root.Get('command', '');
      
      PObj := Root.Find('arguments');
      if Assigned(PObj) and (PObj.JSONType = jtObject) then
        Params := TJSONObject(PObj.Clone)
      else
        Params := TJSONObject.Create;
        
      Result := Method <> '';
    end;
  finally
    JSONData.Free;
  end;
end;

procedure TDebugServer.WriteMessage(const JSONStr: string);
var
  Header: string;
begin
  if not Assigned(FOutput) then Exit;
  Header := Format('Content-Length: %d'#13#10#13#10, [Length(JSONStr)]);
  FOutput.WriteBuffer(Header[1], Length(Header));
  if JSONStr <> '' then
    FOutput.WriteBuffer(JSONStr[1], Length(JSONStr));
  // ✨ Tidak ada Flush — THandleStream tidak mendukung, stdio umumnya unbuffered
end;

procedure TDebugServer.SendEvent(const EventName: string; Body: TJSONObject);
var
  Root: TJSONObject;
  JSONStr: string;
begin
  FLock.Acquire;
  try
    Inc(FSequence);
    Root := TJSONObject.Create;
    try
      Root.Add('seq', FSequence);
      Root.Add('type', 'event');
      Root.Add('event', EventName);
      if Assigned(Body) then
        Root.Add('body', Body)   // ← Body di-adopsi oleh Root
      else
        Root.Add('body', TJSONObject.Create);
      JSONStr := Root.AsJSON;
    finally
      Root.Free;   // ← Root.Free akan Free Body juga (karena diadopsi)
    end;
    WriteMessage(JSONStr);
  finally
    FLock.Release;
  end;
end;

procedure TDebugServer.SendResponse(const RequestSeq: Integer; const Command: string; 
  Success: Boolean; Body: TJSONObject; 
  const ErrMsg: string);
var
  Root, BodyObj: TJSONObject;
  JSONStr: string;
begin
  FLock.Acquire;
  try
    Inc(FSequence);
    Root := TJSONObject.Create;
    try
      Root.Add('seq', FSequence);
      Root.Add('type', 'response');
      Root.Add('request_seq', RequestSeq);
      Root.Add('success', Success);
      Root.Add('command', Command);
      
      if Success and Assigned(Body) then
        Root.Add('body', Body)
      else
      begin
        BodyObj := TJSONObject.Create;
        BodyObj.Add('error', TJSONObject.Create(['id', 1, 'format', ErrMsg]));
        Root.Add('body', BodyObj);
      end;
      
      JSONStr := Root.AsJSON;
    finally
      Root.Free;
    end;
    WriteMessage(JSONStr);
  finally
    FLock.Release;
  end;
end;

function TDebugServer.BreakpointAt(const FileName: string; Line: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to FBreakpointCount - 1 do
  begin
    if (FBreakpoints[i].Line = Line) and 
       ((FBreakpoints[i].FileName = FileName) or (FBreakpoints[i].FileName = '')) then
      Exit(i);
  end;
end;

procedure TDebugServer.HandleRequest(const Cmd: string; Params: TJSONObject; 
 RequestSeq: Integer);
var
  Body: TJSONObject;
  BPsArray: TJSONArray;
  BPItem, SrcObj : TJSONData;
  i, Line, WriteIdx: Integer;
  FileName: string;
  NewBP: TDebugBreakpoint;
  ResultArr: TJSONArray;
  BPObj: TJSONObject;
begin
  if Cmd = 'initialize' then
  begin
    Body := TJSONObject.Create;
    Body.Add('supportsConfigurationDoneRequest', True);
    Body.Add('supportsFunctionBreakpoints', False);
    Body.Add('supportsConditionalBreakpoints', False);
    Body.Add('supportsHitConditionalBreakpoints', False);
    Body.Add('supportsEvaluateForHovers', False);
    Body.Add('supportsStepBack', False);
    SendResponse(RequestSeq, Cmd, True, Body);
    SendEvent('initialized', nil);
  end
  else if Cmd = 'launch' then
  begin
    FEnabled := True;
    SendResponse(RequestSeq, Cmd, True, nil);
    SendEvent('initialized', nil);
  end
  else if Cmd = 'setBreakpoints' then
  begin
    if Assigned(Params) then
    begin
      FileName := Params.Get('source', '');
      SrcObj := Params.Find('source');
      if Assigned(SrcObj) and (SrcObj.JSONType = jtObject) then
        FileName := TJSONObject(SrcObj).Get('path', '');
      
      BPsArray := TJSONArray(Params.Find('breakpoints'));
      if Assigned(BPsArray) then
      begin
        WriteIdx := 0;
        for i := 0 to FBreakpointCount - 1 do
        begin
          if FBreakpoints[i].FileName <> FileName then
          begin
            FBreakpoints[WriteIdx] := FBreakpoints[i];
            Inc(WriteIdx);
          end;
        end;
        FBreakpointCount := WriteIdx;
        
        Body := TJSONObject.Create;
        ResultArr := TJSONArray.Create;
        for i := 0 to BPsArray.Count - 1 do
        begin
          BPItem := BPsArray.Items[i];
          if BPItem.JSONType = jtObject then
          begin
            Line := TJSONObject(BPItem).Get('line', 0);
            NewBP.FileName := FileName;
            NewBP.Line := Line;
            NewBP.Verified := True;
            
            if FBreakpointCount >= Length(FBreakpoints) then
              SetLength(FBreakpoints, FBreakpointCount + 8);
            FBreakpoints[FBreakpointCount] := NewBP;
            Inc(FBreakpointCount);
            
            BPObj := TJSONObject.Create;
            BPObj.Add('verified', True);
            BPObj.Add('line', Line);
            ResultArr.Add(BPObj);
          end;
        end;
        Body.Add('breakpoints', ResultArr);
        SendResponse(RequestSeq, Cmd, True, Body);
      end
      else
        SendResponse(RequestSeq, Cmd, True, nil);
    end
    else
      SendResponse(RequestSeq, Cmd, True, nil);
  end
  else if Cmd = 'configurationDone' then
    SendResponse(RequestSeq, Cmd, True, nil)
  else if Cmd = 'continue' then
  begin
    FIsPaused := False;
    FIsStopped := False;
    FStepMode := dsmNone;
    SendResponse(RequestSeq, Cmd, True, nil);
    SendEvent('continued', nil);
  end
  else if Cmd = 'next' then
  begin
    FIsPaused := False;
    FIsStopped := False;
    FStepMode := dsmStepOver;
    if Assigned(FActiveVM) then
      FStepOverFrameDepth := FActiveVM.FFrameCount;
    SendResponse(RequestSeq, Cmd, True, nil);
    SendEvent('continued', nil);
  end
  else if Cmd = 'stepIn' then
  begin
    FIsPaused := False;
    FIsStopped := False;
    FStepMode := dsmStepIn;
    SendResponse(RequestSeq, Cmd, True, nil);
    SendEvent('continued', nil);
  end
  else if Cmd = 'stepOut' then
  begin
    FIsPaused := False;
    FIsStopped := False;
    FStepMode := dsmStepOut;
    if Assigned(FActiveVM) then
      FStepOverFrameDepth := FActiveVM.FFrameCount;
    SendResponse(RequestSeq, Cmd, True, nil);
    SendEvent('continued', nil);
  end
  else if Cmd = 'stackTrace' then
    HandleStackTrace(Params, RequestSeq)
  else if Cmd = 'scopes' then
    HandleScopes(Params, RequestSeq)
  else if Cmd = 'variables' then
    HandleVariables(Params, RequestSeq)
  else if Cmd = 'evaluate' then
    HandleEvaluate(Params, RequestSeq)
  else if Cmd = 'threads' then
    HandleThreads(Params, RequestSeq)
  else if Cmd = 'disconnect' then
  begin
    FEnabled := False;
    SendResponse(RequestSeq, Cmd, True, nil);
    SendEvent('terminated', nil);
  end
  else
    SendResponse(RequestSeq, Cmd, False, nil, 'Unsupported command: ' + Cmd);
end;

function TDebugServer.GetFrameByDapId(DapFrameId: Integer): Integer;
begin
  if not Assigned(FActiveVM) then Exit(-1);
  Result := (FActiveVM.FFrameCount - 1) - DapFrameId;
  if (Result < 0) or (Result >= FActiveVM.FFrameCount) then
    Result := -1;
end;

function TDebugServer.FormatFrameName(FrameIdx: Integer): string;
var
  FV: TValue;
begin
  Result := '<main>';
  if (FrameIdx < 0) or (FrameIdx >= FActiveVM.FFrameCount) then Exit;
  
  FV := FActiveVM.FFrames[FrameIdx].FuncValue;
  if Assigned(FV) and (FV.DataType = dtFunction) and Assigned(FV.FuncVal) then
  begin
    if FV.FuncVal.Name <> '' then
      Result := FV.FuncVal.Name
    else
      Result := '<lambda>';
  end;
end;

function TDebugServer.TValueToDAPVariable(const Name: string; Val: TValue): TJSONObject;
var
  TypeStr, ValueStr: string;
begin
  Result := TJSONObject.Create;
  Result.Add('name', Name);
  
  if not Assigned(Val) then
  begin
    Result.Add('value', 'nil');
    Result.Add('type', 'null');
    Result.Add('variablesReference', 0);
    Exit;
  end;
  
  case Val.DataType of
    dtNumeric:
      begin
        TypeStr := 'number';
        if Frac(Val.NumVal) = 0 then
          ValueStr := IntToStr(Trunc(Val.NumVal))
        else
          ValueStr := FloatToStr(Val.NumVal, FS);
      end;
    dtString:
      begin
        TypeStr := 'string';
        ValueStr := '"' + Val.StrVal + '"';
      end;
    dtBoolean:
      begin
        TypeStr := 'boolean';
        if Val.BoolVal then ValueStr := 'true' else ValueStr := 'false';
      end;
    dtNull:
      begin
        TypeStr := 'null';
        ValueStr := 'null';
      end;
    dtArray:
      begin
        TypeStr := 'array';
        ValueStr := '[Array, count=' + 
          IntToStr(Val.ArrayVal.Count) + ']';
      end;
    dtDict:
      begin
        TypeStr := 'dict';
        ValueStr := '{Dict, count=' + 
          IntToStr(Val.DictVal.Count) + '}';
      end;
    dtObject:
      begin
        TypeStr := 'object';
        if Assigned(Val.ObjVal) and Assigned(Val.ObjVal.Definition) then
          ValueStr := '[' + Val.ObjVal.Definition.Name + ']'
        else
          ValueStr := '[Object]';
      end;
    dtFunction:
      begin
        TypeStr := 'function';
        ValueStr := '[Function]';
      end;
    dtNative:
      begin
        TypeStr := 'native_function';
        ValueStr := '[Native]';
      end;
    dtClassDef:
      begin
        TypeStr := 'class';
        if Assigned(Val.ClassDefVal) then
          ValueStr := '[Class ' + Val.ClassDefVal.Name + ']'
        else
          ValueStr := '[Class]';
      end;
    dtPointer:
      begin
        TypeStr := 'pointer';
        ValueStr := Format('$%p', [Val.PtrVal]);
      end;
  else
    TypeStr := 'unknown';
    ValueStr := '[Unknown]';
  end;
  
  Result.Add('value', ValueStr);
  Result.Add('type', TypeStr);
  Result.Add('variablesReference', 0);   // D-1: tidak support expand
end;

procedure TDebugServer.HandleStackTrace(Params: TJSONObject; RequestSeq: Integer);
var
  Body, FrameObj: TJSONObject;
  ResultArr: TJSONArray;
  i, FrameIdx, LineNo, StartFrame, Levels: Integer;
  FuncName, SrcFile: string;
  F: PCallFrame;
begin
  Body := TJSONObject.Create;
  ResultArr := TJSONArray.Create;
  
  if not Assigned(FActiveVM) then
  begin
    Body.Add('totalFrames', 0);
    Body.Add('stackFrames', ResultArr);
    SendResponse(RequestSeq, 'stackTrace', True, Body);
    Exit;
  end;
  
  StartFrame := 0;
  Levels := FActiveVM.FFrameCount;
  if Assigned(Params) then
  begin
    StartFrame := Params.Get('startFrame', 0);
    Levels := Params.Get('levels', FActiveVM.FFrameCount);
    if Levels <= 0 then Levels := FActiveVM.FFrameCount;
  end;
  
  for i := StartFrame to StartFrame + Levels - 1 do
  begin
    if i >= FActiveVM.FFrameCount then Break;
    
    // DAP id dari internal index
    FrameIdx := (FActiveVM.FFrameCount - 1) - i;
    if FrameIdx < 0 then Continue;
    
    F := @FActiveVM.FFrames[FrameIdx];
    
    // Baris saat ini dari chunk
    LineNo := 0;
    SrcFile := '<unknown>';
    if Assigned(F^.Chunk) then
    begin
      if (F^.IP > 0) and (F^.IP - 1 < Length(F^.Chunk.Lines)) then
        LineNo := F^.Chunk.Lines[F^.IP - 1];
      if F^.Chunk.SourceFile <> '' then
        SrcFile := F^.Chunk.SourceFile;
    end;
    
    FuncName := FormatFrameName(FrameIdx);
    
    FrameObj := TJSONObject.Create;
    FrameObj.Add('id', i);   // DAP id (0 = topmost)
    FrameObj.Add('name', FuncName);
    FrameObj.Add('line', LineNo);
    FrameObj.Add('column', 1);
    
    // Source object
    if SrcFile <> '<unknown>' then
    begin
      FrameObj.Add('source', TJSONObject.Create([
        'name', ExtractFileName(SrcFile),
        'path', SrcFile
      ]));
    end;
    
    ResultArr.Add(FrameObj);
  end;
  
  Body.Add('totalFrames', FActiveVM.FFrameCount);
  Body.Add('stackFrames', ResultArr);
  SendResponse(RequestSeq, 'stackTrace', True, Body);
end;

procedure TDebugServer.HandleScopes(Params: TJSONObject; RequestSeq: Integer);
var
  Body, ScopeObj: TJSONObject;
  ResultArr: TJSONArray;
  DapFrameId, LocalsRef, GlobalsRef: Integer;
begin
  Body := TJSONObject.Create;
  ResultArr := TJSONArray.Create;
  
  DapFrameId := 0;
  if Assigned(Params) then
    DapFrameId := Params.Get('frameId', 0);
  
  LocalsRef := 1000 + (DapFrameId * 2) + 0;
  GlobalsRef := 1000 + (DapFrameId * 2) + 1;
  
  ScopeObj := TJSONObject.Create;
  ScopeObj.Add('name', 'Locals');
  ScopeObj.Add('presentationHint', 'locals');
  ScopeObj.Add('variablesReference', LocalsRef);
  ScopeObj.Add('expensive', False);
  ResultArr.Add(ScopeObj);
  
  ScopeObj := TJSONObject.Create;
  ScopeObj.Add('name', 'Globals');
  ScopeObj.Add('presentationHint', 'globals');
  ScopeObj.Add('variablesReference', GlobalsRef);
  ScopeObj.Add('expensive', False);
  ResultArr.Add(ScopeObj);
  
  Body.Add('scopes', ResultArr);
  SendResponse(RequestSeq, 'scopes', True, Body);
end;

procedure TDebugServer.HandleVariables(Params: TJSONObject; RequestSeq: Integer);
var
  Body, VarObj: TJSONObject;
  ResultArr: TJSONArray;
  VarsRef, DapFrameId, ScopeType, InternalIdx, i, LIdx: Integer;
  Env: TSymbolTable;
  VarNames: TStringArray;
  Val: TValue;
  Frame: PCallFrame;
  LocalNames: TStringList;
begin
  Body := TJSONObject.Create;
  ResultArr := TJSONArray.Create;
  
  VarsRef := 0;
  if Assigned(Params) then
    VarsRef := Params.Get('variablesReference', 0);
  
  if VarsRef < 1000 then
  begin
    // Bukan scope reference — tidak didukung di D-1
    Body.Add('variables', ResultArr);
    SendResponse(RequestSeq, 'variables', True, Body);
    Exit;
  end;
  
  Dec(VarsRef, 1000);
  DapFrameId := VarsRef div 2;
  ScopeType := VarsRef mod 2;
  
  if not Assigned(FActiveVM) then
  begin
    Body.Add('variables', ResultArr);
    SendResponse(RequestSeq, 'variables', True, Body);
    Exit;
  end;
  
  InternalIdx := GetFrameByDapId(DapFrameId);
  if InternalIdx < 0 then
  begin
    Body.Add('variables', ResultArr);
    SendResponse(RequestSeq, 'variables', True, Body);
    Exit;
  end;
  
  Frame := @FActiveVM.FFrames[InternalIdx];
  
  try
    if ScopeType = 1 then
    begin
      // ─── Globals ───
      Env := Frame^.Env.GetGlobal;
      VarNames := Env.GetVariableNames(False);
      for i := 0 to High(VarNames) do
      begin
        if VarNames[i] = 'self' then Continue;
        Val := Env.GetVar(VarNames[i]);
        try
          VarObj := TValueToDAPVariable(VarNames[i], Val);
          ResultArr.Add(VarObj);
        finally
          Val.Free;
        end;
      end;
    end
    else
    begin
      // ─── Locals ───
      // 1) Frame env variables (captured vars dari closure)
      Env := Frame^.Env;
      VarNames := Env.GetVariableNames(False);
      for i := 0 to High(VarNames) do
      begin
        Val := Env.GetVar(VarNames[i]);
        try
          VarObj := TValueToDAPVariable(VarNames[i], Val);
          ResultArr.Add(VarObj);
        finally
          Val.Free;
        end;
      end;
      
      // 2) Stack locals (dari chunk LocalNames)
      if Assigned(Frame^.Chunk) and Assigned(Frame^.Chunk.LocalNames) then
      begin
        LocalNames := Frame^.Chunk.LocalNames;
        for LIdx := 0 to LocalNames.Count - 1 do
        begin
          if (Frame^.BaseSlot + LIdx) < FActiveVM.FTop then
          begin
            Val := FActiveVM.FStack[Frame^.BaseSlot + LIdx];
            if Assigned(Val) then
            begin
              // Jangan duplikat dengan yang sudah ada di env
              VarObj := TValueToDAPVariable(LocalNames[LIdx], Val);
              ResultArr.Add(VarObj);
            end;
          end;
        end;
      end;
    end;
  except
    on E: Exception do
    begin
      // Fail-silent: return empty
    end;
  end;
  
  Body.Add('variables', ResultArr);
  SendResponse(RequestSeq, 'variables', True, Body);
end;

procedure TDebugServer.HandleEvaluate(Params: TJSONObject; RequestSeq: Integer);
var
  Body: TJSONObject;
  Expr: string;
  DapFrameId, InternalIdx: Integer;
  Lex: TLexer;
  Pars: TParser;
  Root: TBlockNode;
  Comp: TCompiler;
  VM: TVM;
  Res: TValue;
  ValVar: TJSONObject;
begin
  Body := TJSONObject.Create;
  ValVar := TJSONObject.Create;
  ValVar.Add('variablesReference', 0);
  
  if not Assigned(Params) then
  begin
    ValVar.Add('value', '');
    ValVar.Add('type', 'unknown');
    Body.Add('result', ValVar);
    SendResponse(RequestSeq, 'evaluate', True, Body);
    Exit;
  end;
  
  Expr := Params.Get('expression', '');
  DapFrameId := Params.Get('frameId', 0);
  
  if Expr = '' then
  begin
    ValVar.Add('value', '');
    ValVar.Add('type', 'unknown');
    Body.Add('result', ValVar);
    SendResponse(RequestSeq, 'evaluate', True, Body);
    Exit;
  end;
  
  InternalIdx := GetFrameByDapId(DapFrameId);
  
  // Wrap expression dalam `begin return <expr>; end.`
  // dan jalankan di env frame
  Root := nil;
  Pars := nil;
  Lex := nil;
  Comp := nil;
  VM := nil;
  Res := nil;
  try
    try
      Lex := TLexer.Create('begin return ' + Expr + '; end.');
      Pars := TParser.Create(Lex);
      Root := Pars.ParseMainProgram;
      
      if Root <> nil then
      begin
        Comp := TCompiler.Create;
        if (InternalIdx >= 0) and Assigned(FActiveVM) then
          VM := TVM.Create(FActiveVM.FFrames[InternalIdx].Env)
        else if Assigned(FActiveVM) then
          VM := TVM.Create(FActiveVM.FFrames[FActiveVM.FFrameCount-1].Env)
        else
          VM := TVM.Create(nil);
        
        Comp.Compile(Root, True);
        Comp.Chunk.OptimizeBytecode;
        
        Res := VM.Run(Comp.Chunk);
        
        ValVar.Add('value', TValueToString(Res, False));
        ValVar.Add('type', Native_TypeOf(nil, nil).StrVal);  // placeholder
      end;
    except
      on E: Exception do
      begin
        ValVar.Add('value', '<error: ' + E.Message + '>');
        ValVar.Add('type', 'error');
      end;
    end;
  finally
    if Assigned(Res) then Res.Free;
    if Assigned(VM) then VM.Free;
    if Assigned(Comp) then Comp.Free;
    if Assigned(Root) then Root.Free;
    if Assigned(Pars) then Pars.Free;
    if Assigned(Lex) then Lex.Free;
    
    Body.Add('result', ValVar);
    SendResponse(RequestSeq, 'evaluate', True, Body);
  end;
end;

procedure TDebugServer.HandleThreads(Params: TJSONObject; RequestSeq: Integer);
var
  Body, ThreadObj: TJSONObject;
  ResultArr: TJSONArray;
begin
  Body := TJSONObject.Create;
  ResultArr := TJSONArray.Create;
  
  ThreadObj := TJSONObject.Create;
  ThreadObj.Add('id', 1);
  ThreadObj.Add('name', 'main');
  ResultArr.Add(ThreadObj);
  
  Body.Add('threads', ResultArr);
  SendResponse(RequestSeq, 'threads', True, Body);
end;

procedure TDebugServer.ReportStackFrame(VM: TVM);
var
  Body: TJSONObject;
  FramesJSON: TJSONArray;
  FrameObj, StopBody: TJSONObject;
  i, FrameCount: Integer;
  FuncName: string;
begin
  if not FEnabled then Exit;
  
  FramesJSON := TJSONArray.Create;
  FrameCount := VM.FFrameCount;
  
  for i := FrameCount - 1 downto 0 do
  begin
    if Assigned(VM.FFrames[i].FuncValue) and 
       (VM.FFrames[i].FuncValue.DataType = dtFunction) then
      FuncName := VM.FFrames[i].FuncValue.FuncVal.Name
    else
      FuncName := '<main>';
    if FuncName = '' then FuncName := '<lambda>';
    
    FrameObj := TJSONObject.Create;
    FrameObj.Add('id', i);
    FrameObj.Add('name', FuncName);
    FrameObj.Add('line', 0);
    FrameObj.Add('column', 1);
    FramesJSON.Add(FrameObj);
  end;
  
  Body := TJSONObject.Create;
  Body.Add('totalFrames', FrameCount);
  Body.Add('stackFrames', FramesJSON);
  
  StopBody := TJSONObject.Create;
  StopBody.Add('reason', FStopReason);
  StopBody.Add('threadId', 1);
  StopBody.Add('allThreadsStopped', True);
  
  SendEvent('stopped', StopBody);
  SendEvent('stackTrace', Body);   // ← Body di-adopsi oleh event
end;

procedure TDebugServer.PollDebugger(VM: TVM; Line: Integer);
var
  ShouldBreak: Boolean;
  Seq: Integer;
  Method: string;
  Params: TJSONObject;
  SrcFile: string;
begin
  if not FEnabled then Exit;
  
  // ✅ D-1: set FActiveVM setiap instruksi supaya stackTrace selalu valid
  // untuk VM yang aktif.
  if FActiveVM <> VM then
    FActiveVM := VM;
  
  ShouldBreak := False;
  FStopReason := 'breakpoint';
  
  // ─── Breakpoint check ───
  SrcFile := '';
  if Assigned(VM.FFrames[VM.FFrameCount - 1].Chunk) then
    SrcFile := VM.FFrames[VM.FFrameCount - 1].Chunk.SourceFile;
  
  if BreakpointAt(SrcFile, Line) <> -1 then
    ShouldBreak := True;
  
  // ─── Step check ───
  if not ShouldBreak then
  begin
    if FStepMode = dsmStepIn then
    begin
      ShouldBreak := True;
      FStopReason := 'step';
    end
    else if FStepMode = dsmStepOver then
    begin
      if VM.FFrameCount <= FStepOverFrameDepth then
      begin
        ShouldBreak := True;
        FStopReason := 'step';
      end;
    end
    else if FStepMode = dsmStepOut then
    begin
      if VM.FFrameCount < FStepOverFrameDepth then
      begin
        ShouldBreak := True;
        FStopReason := 'step';
      end;
    end;
  end;
  
  if not ShouldBreak then Exit;
  
  // ─── STOP ───
  FIsStopped := True;
  FIsPaused := True;
  FStepMode := dsmNone;
  
  ReportStackFrame(VM);
  
  // ─── Interactive loop ───
  while FIsPaused and FEnabled do
  begin
    if ReadMessage(Seq, Method, Params) then
    begin
      try
        HandleRequest(Method, Params, Seq);
      finally
        if Assigned(Params) then Params.Free;
      end;
    end
    else
      Sleep(10);
  end;
  
  FIsStopped := False;
end;

constructor TDictValue.Create;
begin
  FCapacity := 16;
  SetLength(FBuckets, FCapacity);
  FCount := 0;
  FRefCount := 0;
  
  // PERBAIKAN MUTLAK: Lindungi objek dari sapuan GC asinkron yang sedang berjalan!
  FGCState := gcBlack; 
  
  RegisterGC(Self);
  FLock := TCriticalSection.Create; 
end;

destructor TDictValue.Destroy;
begin
  UnregisterGC(Self);
  Clear;
  SetLength(FBuckets, 0);
  FLock.Free;
  inherited;
end;

procedure TDictValue.Retain;
begin
  // Operasi atomik tingkat CPU: Sangat cepat dan thread-safe
  InterlockedIncrement(FRefCount);
end;

procedure TDictValue.Release;
begin
  // Kurangi referensi, jika sudah 0 atau kurang, musnahkan instance ini
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

procedure TDictValue.Resize;
var
  OldBuckets, NewBuckets: array of PDictItem;
  i: Integer;
  Item, NextItem: PDictItem;
  Idx: Cardinal;
  NewCapacity: Integer;
begin
  OldBuckets := FBuckets;
  NewCapacity := FCapacity * 2; // <-- PERBAIKAN: Gunakan variabel sementara
  
  // Jika SetLength gagal (OOM), objek Dictionary tidak korup (State Rollback Aman)
  SetLength(NewBuckets, NewCapacity);
  
  for i := 0 to High(OldBuckets) do
  begin
    Item := OldBuckets[i];
    while Item <> nil do
    begin
      NextItem := Item^.Next;
      Idx := Item^.Hash and (NewCapacity - 1); 
      
      Item^.Next := NewBuckets[Idx];
      NewBuckets[Idx] := Item;
      
      Item := NextItem;
    end;
  end;
  
  FBuckets := NewBuckets; 
  FCapacity := NewCapacity; // <-- PERBAIKAN: Update kapasitas HANYA setelah alokasi mutlak berhasil
end;

procedure TDictValue.Clear;
var
  OrphanedValues: array of TValue;
  OrphanCount, i: Integer;
  Item, NextItem: PDictItem;
begin
  OrphanCount := 0;
  
  FLock.Acquire;
  try
    // ✅ Pre-allocate ukuran maksimum
    SetLength(OrphanedValues, FCount);
    
    for i := 0 to High(FBuckets) do
    begin
      Item := FBuckets[i];
      FBuckets[i] := nil;
      
      while Item <> nil do
      begin
        NextItem := Item^.Next;
        
        if Assigned(Item^.Value) then
        begin
          OrphanedValues[OrphanCount] := Item^.Value;
          Inc(OrphanCount);
          Item^.Value := nil;
        end;
        
        Dispose(Item);
        Item := NextItem;
      end;
    end;
    FCount := 0;
  finally
    FLock.Release;
  end;
  
  // ✅ Shrink ke ukuran aktual
  SetLength(OrphanedValues, OrphanCount);
  for i := 0 to OrphanCount - 1 do
    OrphanedValues[i].Free;
  SetLength(OrphanedValues, 0);
end;

procedure TDictValue.SetValue(const AKey: string; AVal: TValue);
var
  Idx: Integer;
  LHash: Cardinal;
  Item: PDictItem;
  ValueToFree: TValue;
  IsUpdated: Boolean; // <-- PERBAIKAN: Flag deteksi update
begin
  ValueToFree := nil;
  IsUpdated := False; // Inisialisasi
  FLock.Acquire; 
  try
    LHash := GlobalHashString(AKey);
    Idx := LHash and (FCapacity - 1);

    Item := FBuckets[Idx];
    while Item <> nil do
    begin
      if (Item^.Hash = LHash) and (Item^.Key = AKey) then
      begin
        if Item^.Value <> AVal then 
        begin
          ValueToFree := Item^.Value; // Pindahkan untuk di-free di luar lock
          Item^.Value := AVal; 
        end;
        IsUpdated := True;
        Break; // <-- PERBAIKAN (Logika Salah & Memory Leak): Ganti Exit dengan Break
      end;
      Item := Item^.Next;
    end;

    // Jika key belum ada, tambahkan item baru
    if not IsUpdated then 
    begin
      New(Item);
      Item^.Key := AKey;
      Item^.Hash := LHash;  
      Item^.Value := AVal;
      
      Item^.Next := FBuckets[Idx];
      FBuckets[Idx] := Item;
      Inc(FCount);

      if FCount > (FCapacity * 3) div 4 then 
        Resize; 
    end;
  finally
    FLock.Release;
  end;
  
  // Bebaskan tanpa menahan Lock (Thread-Safe)
  // Eksekusi ini sekarang aman dan tidak lagi dilewati oleh Exit
  if Assigned(ValueToFree) then ValueToFree.Free;
end;

function TDictValue.CompoundAssign(const AKey: string; const Op: string; 
    NewVal: TValue; out OldVal: TValue): TValue;
var
  Idx: Integer;
  LHash: Cardinal;
  Item: PDictItem;
  //CurrentVal: TValue;
  ResultVal: TValue;
  NeedsOuterLock: Boolean;
begin
  ResultVal := nil;
  OldVal := nil;
  
  // ✅ FIX P1.6: Deteksi operasi yang berpotensi deadlock
  //    Compound `+` dengan array bisa memanggil Helper_MergeArrays
  //    yang akan acquire lock array — berisiko deadlock.
  NeedsOuterLock := (Op = '+');   // Hanya `+` yang bisa trigger array merge
  
  if NeedsOuterLock then
  begin
    // ============================================================
    // STRATEGI A: Optimistic concurrency — baca, evaluasi, tulis
    // ============================================================
    
    // Step 1: Baca nilai lama (dengan lock)
    FLock.Acquire;
    try
      LHash := GlobalHashString(AKey);
      Idx := LHash and (FCapacity - 1);
      Item := FBuckets[Idx];
      while Item <> nil do
      begin
        if (Item^.Hash = LHash) and (Item^.Key = AKey) then Break;
        Item := Item^.Next;
      end;

      if Item <> nil then
      begin
        if Assigned(Item^.Value) then
          OldVal := Item^.Value.Clone
        else
          OldVal := TValue.CreateNull;
      end else
        OldVal := TValue.CreateNull;
    finally
      FLock.Release;
    end;

    // Step 2: Evaluasi compound DI LUAR lock
    //         → aman dari deadlock karena tidak pegang lock apapun
    ResultVal := VM_CompoundOp(Op, OldVal, NewVal);

    // Step 3: Tulis kembali (dengan lock)
    FLock.Acquire;
    try
      LHash := GlobalHashString(AKey);
      Idx := LHash and (FCapacity - 1);
      Item := FBuckets[Idx];
      while Item <> nil do
      begin
        if (Item^.Hash = LHash) and (Item^.Key = AKey) then Break;
        Item := Item^.Next;
      end;

      if Item <> nil then
      begin
        if Assigned(Item^.Value) then
          Item^.Value.Free;
        Item^.Value := ResultVal.Clone;
      end else
      begin
        New(Item);
        Item^.Key := AKey;
        Item^.Hash := LHash;
        Item^.Value := ResultVal.Clone;
        Item^.Next := FBuckets[Idx];
        FBuckets[Idx] := Item;
        Inc(FCount);

        if FCount > (FCapacity * 3) div 4 then 
          Resize;
      end;
    finally
      FLock.Release;
    end;
  end
  else
  begin
    // ============================================================
    // STRATEGI B: Atomic lock (untuk operasi non-array-merge)
    // ============================================================
    FLock.Acquire;
    try
      LHash := GlobalHashString(AKey);
      Idx := LHash and (FCapacity - 1);
      Item := FBuckets[Idx];
      while Item <> nil do
      begin
        if (Item^.Hash = LHash) and (Item^.Key = AKey) then Break;
        Item := Item^.Next;
      end;

      if Item <> nil then
      begin
        if Assigned(Item^.Value) then
          OldVal := Item^.Value.Clone
        else
          OldVal := TValue.CreateNull;
      end else
        OldVal := TValue.CreateNull;

      ResultVal := VM_CompoundOp(Op, OldVal, NewVal);
      
      if Item <> nil then
      begin
        if Assigned(Item^.Value) then
          Item^.Value.Free;
        Item^.Value := ResultVal.Clone;
      end else
      begin
        New(Item);
        Item^.Key := AKey;
        Item^.Hash := LHash;
        Item^.Value := ResultVal.Clone;
        Item^.Next := FBuckets[Idx];
        FBuckets[Idx] := Item;
        Inc(FCount);

        if FCount > (FCapacity * 3) div 4 then 
          Resize;
      end;
    finally
      FLock.Release;
    end;
  end;
  Result := ResultVal;
end;

function TDictValue.GetValues: TValueList;
var
  i: Integer;
  Item: PDictItem;
  LocalList: TValueList;
begin
  LocalList := TValueList.Create(True);
  try
    FLock.Acquire; 
    try
      for i := 0 to High(FBuckets) do
      begin
        Item := FBuckets[i];
        while Item <> nil do
        begin
          if Assigned(Item^.Value) then
            LocalList.Add(Item^.Value.Clone);
          Item := Item^.Next;
        end;
      end;
    finally
      FLock.Release;
    end;
  except
    LocalList.Free;
    raise;
  end;
  
  Result := LocalList;
end;

function TDictValue.GetValueClone(const AKey: string): TValue;
var
  Idx: Integer;
  LHash: Cardinal;
  Item: PDictItem;
begin
  Result := nil;
  FLock.Acquire;
  try
    LHash := GlobalHashString(AKey);
    Idx := LHash and (FCapacity - 1);

    Item := FBuckets[Idx];
    while Item <> nil do
    begin
      if (Item^.Hash = LHash) and (Item^.Key = AKey) then
      begin
        // ✅ AMAN: Clone sebelum Lock dilepas
        if Assigned(Item^.Value) then
          Result := Item^.Value.Clone
        else
          Result := TValue.CreateNull;
        Exit;
      end;
      Item := Item^.Next;
    end;
  finally
    FLock.Release;
  end;
end;

function TDictValue.GetValue(const AKey: string): TValue;
var
  Idx: Integer;
  LHash: Cardinal;
  Item: PDictItem;
begin
  Result := nil;
  FLock.Acquire; // <-- PERBAIKAN
  try
    LHash := GlobalHashString(AKey);
    Idx := LHash and (FCapacity - 1);

    Item := FBuckets[Idx];
    while Item <> nil do
    begin
      if (Item^.Hash = LHash) and (Item^.Key = AKey) then
        Exit(Item^.Value);
      Item := Item^.Next;
    end;
  finally
    FLock.Release;
  end;
end;

function TDictValue.HasKey(const AKey: string): Boolean;
var
  Idx: Integer;
  LHash: Cardinal;
  Item: PDictItem;
begin
  Result := False;
  FLock.Acquire; // <-- PERBAIKAN
  try
    LHash := GlobalHashString(AKey);
    Idx := LHash and (FCapacity - 1);

    Item := FBuckets[Idx];
    while Item <> nil do
    begin
      if (Item^.Hash = LHash) and (Item^.Key = AKey) then
        Exit(True);
      Item := Item^.Next;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDictValue.Remove(const AKey: string);
var
  Idx: Integer;
  LHash: Cardinal;
  Item, PrevItem: PDictItem;
begin
  FLock.Acquire; // <-- PERBAIKAN
  try
    LHash := GlobalHashString(AKey);
    Idx := LHash and (FCapacity - 1);

    PrevItem := nil;
    Item := FBuckets[Idx];
    while Item <> nil do
    begin
      if (Item^.Hash = LHash) and (Item^.Key = AKey) then
      begin
        if PrevItem = nil then
          FBuckets[Idx] := Item^.Next
        else
          PrevItem^.Next := Item^.Next;
          
        if Assigned(Item^.Value) then 
          Item^.Value.Free;
          
        Dispose(Item);
        Dec(FCount);
        Exit;
      end;
      PrevItem := Item;
      Item := Item^.Next;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDictValue.Mark;
var 
  i: Integer;
  Item: PDictItem;
  Snapshot: array of TValue;
  SnapCount: Integer;
begin
  Snapshot := nil;
  SnapCount := 0;
  
  FLock.Acquire;
  try
    if FGCState = gcBlack then Exit;
    FGCState := gcBlack;
    
    // ✅ FIX P1.3: Baca FCount SETELAH acquire lock
    SetLength(Snapshot, FCount);
    
    for i := 0 to High(FBuckets) do
    begin
      Item := FBuckets[i];
      while Item <> nil do
      begin
        if Assigned(Item^.Value) then 
        begin
          Snapshot[SnapCount] := Item^.Value;
          Inc(SnapCount);
        end;
        Item := Item^.Next;
      end;
    end;
  finally
    FLock.Release;
  end;
  
  for i := 0 to SnapCount - 1 do Snapshot[i].Mark;
  SetLength(Snapshot, 0);
end;

function TDictValue.GetKeys: TStringArray;
var
  i, WriteIdx: Integer;
  Item: PDictItem;
begin
  Result := nil;
  FLock.Acquire;
  try
    SetLength(Result, FCount);
    WriteIdx := 0;
    for i := 0 to High(FBuckets) do
    begin
      Item := FBuckets[i];
      while Item <> nil do
      begin
        Result[WriteIdx] := Item^.Key;
        Inc(WriteIdx);
        Item := Item^.Next;
      end;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TDictValue.ClearReferences;
begin
  Clear; // <-- Tidak perlu Lock ganda, Clear sudah thread-safe
end;

constructor TTypeDefinition.Create(AName: string; AKind: TTypeKind); 
begin 
    Name := AName; 
    Kind := AKind; 
    Methods := TMethodMap.Create; 
    Fields := TStringList.Create; 
end;

destructor TTypeDefinition.Destroy; 
var
  i: Integer;
begin 
  if Assigned(Methods) then
  begin
    for i := 0 to Methods.Count - 1 do
    begin
      if Assigned(Methods.Data[i]) then
        Methods.Data[i].Release;
    end;
    Methods.Clear; // WAJIB clear sebelum Free untuk memutus dangling pointer internal fgl
    Methods.Free; 
  end;
  
  if Assigned(Fields) then Fields.Free; 
  inherited; 
end;

procedure TTypeDefinition.Retain; 
begin 
  InterlockedIncrement(FRefCount); // BENAR: Atomik dan Thread-Safe
end;

procedure TTypeDefinition.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then 
    Self.Free;
end;

constructor TValue.CreateNull; 
begin 
    FDataType := dtNull; 
    FNumVal := 0.0;
    FStrVal := '';
    FBoolVal := False;
    FPtrVal := nil;
    FObjVal := nil;
    FArrayVal := nil;
    FFuncVal := nil;
    FClassDefVal := nil;
    FNativeFunc := nil; 
    FClosureEnv := nil; 
    FDictVal := nil;
    FBoundSelf := nil;
end;

constructor TValue.CreateNum(N: Double); 
begin 
    FDataType := dtNumeric; 
    FNumVal := N; 
    
    {$IFDEF DEBUG}
    Assert(FObjVal = nil, 'TValue.CreateNum: FObjVal tidak nol');
    Assert(FClosureEnv = nil, 'TValue.CreateNum: FClosureEnv tidak nol');
    {$ENDIF}    
end;

constructor TValue.CreateStr(const S: string); 
begin 
    AllocateQuotaCtx(Length(S) * SizeOf(Char));   // ✅ FASE 1.1
    FDataType := dtString;  
    FStrVal := S;           
end;

constructor TValue.CreateBool(B: Boolean); 
begin 
    FDataType := dtBoolean; 
    FBoolVal := B; 
end;

constructor TValue.CreatePtr(P: Pointer);
begin
  FDataType := dtPointer;
  FPtrVal := P;
end;

constructor TValue.CreateObj(Obj: TInstanceValue); 
begin 
    FDataType := dtObject; 
    FObjVal := Obj; 
    if Assigned(FObjVal) then FObjVal.Retain; // GC Kunci Memori
end;

constructor TValue.CreateArray(Arr: TValueList); 
begin 
    FDataType := dtArray; 
    FArrayVal := Arr; 
    if Assigned(FArrayVal) then FArrayVal.Retain; // GC Kunci Memori
end;

constructor TValue.CreateFunc(AFunc: TVMFunction;
  AClosure: TSymbolTable = nil; ABoundSelf: TValue = nil);
begin
  FDataType := dtFunction;

  FFuncVal := AFunc;
  if Assigned(FFuncVal) then
    FFuncVal.Retain;

  FClosureEnv := AClosure;
  if Assigned(FClosureEnv) then
    FClosureEnv.Retain;

  if Assigned(ABoundSelf) then
    FBoundSelf := ABoundSelf.Clone
  else
    FBoundSelf := nil;
end;

constructor TValue.CreateClassDef(ADef: TTypeDefinition); 
begin 
    FDataType := dtClassDef; 
    FClassDefVal := ADef; 
    if Assigned(FClassDefVal) then FClassDefVal.Retain; // GC Kunci Memori
end;

constructor TValue.CreateNative(AFunc: TNativeRoutine);
begin
  FDataType := dtNative; // Mengisi field private
  FNativeFunc := AFunc;
end;

constructor TValue.CreateDict(ADict: TDictValue); // Constructor baru
begin
  inherited Create;           // Memanggil constructor dasar TObject
  FDataType := dtDict;        // Menetapkan tipe data sebagai Dictionary
  FDictVal := ADict;          // Menyimpan referensi ke objek TDictValue
  
  if Assigned(FDictVal) then
    FDictVal.Retain;          // Menaikkan RefCount agar tidak di-sweep saat masih digunakan
end;

constructor TValue.CreateDLL(ACtx: TDLLContext);
begin
  inherited Create;
  FDataType := dtDLLHandle;
  FDLLVal := ACtx;
  if Assigned(FDLLVal) then
    FDLLVal.Retain;
end;

destructor TValue.Destroy;
begin
  { v1.10.4: fast-exit for primitives (skip ICEO + case dispatch).
    Numeric is by far the most common type; the InterlockedCompareExchange
    + case in the refcount path was pure overhead for primitives. }
  case FDataType of
    dtNumeric, dtBoolean, dtNull, dtPointer: Exit;
    dtString:
      begin
        FreeQuotaCtx(Length(FStrVal) * SizeOf(Char));
        Exit;
      end;
  end;

  if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0 then
  begin
    case FDataType of

      dtArray:
        begin
          if Assigned(FArrayVal) then
          begin
            FArrayVal.Release;
            FArrayVal := nil;      // ← nil agar tidak dibaca lagi
          end;
        end;

      dtObject:
        begin
          if Assigned(FObjVal) then
          begin
            FObjVal.Release;
            FObjVal := nil;
          end;
        end;

      dtClassDef:
        begin
          if Assigned(FClassDefVal) then
          begin
            FClassDefVal.Release;
            FClassDefVal := nil;
          end;
        end;

      dtDict:
        begin
          if Assigned(FDictVal) then
          begin
            FDictVal.Release;
            FDictVal := nil;
          end;
        end;

      dtDLLHandle:
        begin
          if Assigned(FDLLVal) then
          begin
            FDLLVal.Release;
            FDLLVal := nil;
          end;
        end;
  
      dtFunction:
        begin
          if Assigned(FBoundSelf) then
          begin
            FBoundSelf.Free;
            FBoundSelf := nil;
          end;

          if Assigned(FClosureEnv) then
          begin
            FClosureEnv.Release;
            FClosureEnv := nil;
          end;

          if Assigned(FFuncVal) then
          begin
            FFuncVal.Release;
            FFuncVal := nil;
          end;
        end;

    end;
  end
  else
  begin
    // Saat shutdown, hindari dereference cascade — cukup nil-kan.
    FArrayVal     := nil;
    FObjVal       := nil;
    FClassDefVal  := nil;
    FDictVal      := nil;
    FBoundSelf    := nil;
    FClosureEnv   := nil;
    FFuncVal      := nil;
    FDLLVal       := nil;
  end;

  inherited Destroy;
end;

constructor EScriptUserThrow.Create(AValue: TValue);
begin
  inherited Create('Script exception');
  ThrownValue := AValue;
end;

destructor EScriptUserThrow.Destroy;
begin
  if Assigned(ThrownValue) then
  begin
    ThrownValue.Free;
    ThrownValue := nil;
  end;
  inherited;
end;

function TValue.Clone: TValue;
begin
  case FDataType of
    dtNumeric:    Result := TValue.CreateNum(FNumVal);
    dtString:     Result := TValue.CreateStr(FStrVal);
    dtBoolean:    Result := TValue.CreateBool(FBoolVal);
    dtPointer:    Result := TValue.CreatePtr(FPtrVal); 
    dtArray:      Result := TValue.CreateArray(FArrayVal);
    dtObject:     Result := TValue.CreateObj(FObjVal);
    dtFunction:   Result := TValue.CreateFunc(FFuncVal, FClosureEnv, FBoundSelf); 
    dtClassDef:   Result := TValue.CreateClassDef(FClassDefVal);
    dtNative:     Result := TValue.CreateNative(FNativeFunc); 
    dtNull:       Result := TValue.CreateNull;
    dtDict:       Result := TValue.CreateDict(FDictVal); 
    dtDLLHandle:  Result := TValue.CreateDLL(FDLLVal);

    else begin 
        Result := nil; // LOGIKA DIPERBAIKI: Cegah memori sampah (garbage result)
        if Assigned(errMSG) then // <-- PERBAIKAN: Cek keberadaan instance
          errMSG.callerror(4,'tvalue.clone',errMSG.xrow,errMSG.xcol); 
    end;
  end;
end;

function TValue.DeepClone(Visited: TCloneMap = nil; Depth: Integer = 0): TValue;
var
  NewArr: TValueList;
  NewDict: TDictValue;
  NewObj: TInstanceValue; 
  i, MapIdx: Integer;
  Key: string; 
  Val: TValue;
  OwnsMap: Boolean;
  Item: PDictItem;
  TempKeys: TStringArray; 
  ExpDict: TDictValue;
begin
  if Depth > MAX_CALL_STACK then 
    raise EScriptRuntimeError.Create('Fatal Error: Struktur objek bersarang terlalu dalam!');

  OwnsMap := False;
  if Visited = nil then 
  begin
    Visited := TCloneMap.Create;
    OwnsMap := True;
  end;

  try
    case FDataType of
      dtArray:
        begin
          MapIdx := Visited.IndexOf(Pointer(FArrayVal));
          if MapIdx <> -1 then Exit(Visited.Data[MapIdx].Clone); 
          
          NewArr := TValueList.Create(True);
          Result := TValue.CreateArray(NewArr); 
          
          Visited.Add(Pointer(FArrayVal), Result); 
          
          FArrayVal.FLock.Acquire;
          try              
            try
              NewArr.Capacity := FArrayVal.Count; 
              for i := 0 to FArrayVal.Count - 1 do
              begin
                if Assigned(FArrayVal[i]) then
                  NewArr.Add(FArrayVal[i].DeepClone(Visited, Depth + 1))
                else
                  NewArr.Add(TValue.CreateNull);
              end;
            except
              Result.Free;
              raise;        
            end;
          finally
            FArrayVal.FLock.Release;
          end;
        end;

      dtDict:
        begin
          MapIdx := Visited.IndexOf(Pointer(FDictVal));
          if MapIdx <> -1 then Exit(Visited.Data[MapIdx].Clone); 
    
          NewDict := TDictValue.Create;
          Result := TValue.CreateDict(NewDict); 
          Visited.Add(Pointer(FDictVal), Result);

          try
            FDictVal.FLock.Acquire;
            try
              for i := 0 to High(FDictVal.FBuckets) do
              begin
                Item := FDictVal.FBuckets[i];
                while Item <> nil do
                begin
                  if Assigned(Item^.Value) then
                    NewDict.SetValue(Item^.Key, Item^.Value.DeepClone(Visited, Depth + 1));
                  Item := Item^.Next;
                end;
              end;
            finally
              FDictVal.FLock.Release;
            end;
          except
            Result.Free;
            raise;
          end;
        end;
        
      dtObject:
        begin
          MapIdx := Visited.IndexOf(Pointer(FObjVal));
          if MapIdx <> -1 then Exit(Visited.Data[MapIdx].Clone);
          
          NewObj := TInstanceValue.Create(FObjVal.Definition);
          Result := TValue.CreateObj(NewObj);
          Visited.Add(Pointer(FObjVal), Result);
          
          try
            // KOREKSI MUTLAK: FLock.Acquire dihapus dari sini! 
            // Fungsi GetExportedDict SUDAH melakukan Locking. 
            // Memanggil Acquire 2 kali = Deadlock Permanen.
            ExpDict := FObjVal.Members.GetExportedDict; 
            try
              TempKeys := ExpDict.GetKeys; 
              for i := 0 to High(TempKeys) do
              begin
                Key := TempKeys[i];
                
                // ✅ FIX P1.5: GetValueClone + Free
                Val := ExpDict.GetValueClone(Key);
                try
                  if Assigned(Val) then
                    NewObj.Members.DefineVar(Key, Val.DeepClone(Visited, Depth + 1))
                  else
                    NewObj.Members.DefineVar(Key, TValue.CreateNull);
                finally
                  Val.Free;
                end;
              end;
            finally
              ExpDict.Free; 
            end;
          except
            Result.Free;
            raise;
          end;
        end;
        
      dtFunction:
        begin
          Result := TValue.CreateFunc(FFuncVal, FClosureEnv, nil); 
          if Assigned(FBoundSelf) then
             Result.FBoundSelf := FBoundSelf.DeepClone(Visited);
        end;

      dtPointer: 
        begin
          Result := TValue.CreatePtr(FPtrVal);
        end;      
      else Result := Self.Clone; 
    end;
  finally
    if OwnsMap then Visited.Free;
  end;
end;

function TValue.IsTrue: Boolean;
begin
  if FDataType = dtBoolean then Result := FBoolVal
  else if FDataType = dtNumeric then Result := FNumVal <> 0
  else if FDataType = dtString then Result := Length(FStrVal) > 0
  else if FDataType = dtDLLHandle then Result := Assigned(FDLLVal) and (FDLLVal.Handle <> NilHandle)
  else Result := False;
end;

procedure TValue.Mark;
var
  LocalType: TDataType;
  LocalArr: TValueList;
  LocalObj: TInstanceValue;
  LocalDict: TDictValue;
  LocalClosure: TSymbolTable;
  LocalBound: TValue;
begin
  // Snapshot atomic
  LocalType := FDataType;
  LocalArr := nil; LocalObj := nil; LocalDict := nil;
  LocalClosure := nil; LocalBound := nil;

  case LocalType of
    dtArray:  LocalArr := FArrayVal;
    dtObject: LocalObj := FObjVal;
    dtDict:   LocalDict := FDictVal;
    dtFunction:
      begin
        LocalClosure := FClosureEnv;
        LocalBound := FBoundSelf;
      end;
  end;

  // Traverse dengan referensi yang sudah stabil
  if Assigned(LocalArr) then LocalArr.Mark;
  if Assigned(LocalObj) then LocalObj.Mark;
  if Assigned(LocalDict) then LocalDict.Mark;
  if Assigned(LocalClosure) then LocalClosure.Mark;
  if Assigned(LocalBound) then LocalBound.Mark;
end;

class function TValue.NewInstance: TObject;
var
  P: Pointer;
  Ctx: TEngineContext;
  UseCtx: Boolean;
begin
  // ✅ FIX: Jamin AlignedValueSize selalu >= 16 sebelum dipakai.
  if AlignedValueSize < 16 then
    InterlockedCompareExchange(
      AlignedValueSize,
      (TValue.InstanceSize + 15) and not 15,
      0);

  Ctx := GCurrentContext;
  UseCtx := False;
  
  // ✅ Cek magic value + range check, TANPA exception
  if Assigned(Ctx) then
  begin
    UseCtx := Assigned(Ctx) and 
             (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) and 
             Assigned(Ctx.MemLock);

  end;
  
  // 1. Alokasi quota (per-engine via context, fallback global)
  if UseCtx then
    InterlockedIncrement64(Ctx.AllocationCounter)
  else
    InterlockedIncrement(TotalAllocations);  // Fallback single-instance

  // 2. Ambil dari thread-local freelist
  if ThreadFreeValueList <> nil then
  begin
    P := ThreadFreeValueList;
    ThreadFreeValueList := PPointer(P)^;
  end else
  begin
    P := nil;
    if Assigned(GlobalFreeValueLock) then
    begin
      GlobalFreeValueLock.Acquire;
      try
        if GlobalFreeValueList <> nil then
        begin
          P := GlobalFreeValueList;
          GlobalFreeValueList := PPointer(P)^;
          PPointer(P)^ := nil;   // putuskan reference ke next
        end;
      finally
        GlobalFreeValueLock.Release;
      end;
    end;
  
    // Alokasi dari arena jika freelist kosong
    if P = nil then
    begin
      if UseCtx and Assigned(Ctx.ArenaLock) then
        P := Ctx.AllocateFromArena(AlignedValueSize)
      else
      begin
        if (ThreadBumpPtr = nil) or (ThreadBumpPtr + AlignedValueSize > ThreadBumpEnd) then
          AllocateNewArena;
        P := ThreadBumpPtr;
        Inc(ThreadBumpPtr, AlignedValueSize);
      end;
    end;
  
    Result := TObject(P);
    InitInstance(Result);
    
    // 5. Tracking
    if UseCtx and Assigned(Ctx.AllocTracker) and Ctx.AllocTracker.FEnabled then
      Ctx.AllocTracker.Track(P, AlignedValueSize, 'TValue', 
        IfThen(Assigned(errMSG), errMSG.xrow, 0));
  end;
end;

procedure TValue.FreeInstance;
var
  RawMem: Pointer;
  Ctx: TEngineContext;
  UseCtx: Boolean;
begin
  RawMem := Pointer(Self);

  // 1. Finalize managed fields (FStrVal, dll).
  Self.CleanupInstance;

  // 2. Zero ALL reference fields manually — mencegah stale data
  //    ketika blok memori ini di-reuse.
  Self.FObjVal       := nil;
  Self.FArrayVal     := nil;
  Self.FFuncVal      := nil;
  Self.FClosureEnv   := nil;
  Self.FClassDefVal  := nil;
  Self.FNativeFunc   := nil;
  Self.FDictVal      := nil;
  Self.FBoundSelf    := nil;
  Self.FDLLVal       := nil;   // ✅ F-1
  Self.FPtrVal       := nil;
  Self.FNumVal       := 0.0;
  Self.FBoolVal      := False;
  Self.FDataType     := dtNull;

  // 3. Probe context dengan aman.
  Ctx := GCurrentContext;
  UseCtx := False;

  if Assigned(Ctx) then
  begin
    UseCtx := Assigned(Ctx) and
             (Ctx.FEngineMagic = ENGINE_MAGIC_CONST) and
             Assigned(Ctx.MemLock);
  end;

  // 4. Return ke GLOBAL freelist (thread-safe untuk cross-thread free).
  if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0 then
  begin
    if Assigned(GlobalFreeValueLock) then
    begin
      GlobalFreeValueLock.Acquire;
      try
        PPointer(RawMem)^ := GlobalFreeValueList;
        GlobalFreeValueList := RawMem;
      finally
        GlobalFreeValueLock.Release;
      end;
    end;
  end;

  // 5. Untrack + FreeQuota (dengan guard).
  if UseCtx and Assigned(Ctx.AllocTracker) and Ctx.AllocTracker.FEnabled then
    Ctx.AllocTracker.Untrack(RawMem);

  // NOTE: JANGAN panggil Ctx.FreeQuota di sini — TValue alloc tidak
  // pernah memanggil AllocateQuota (hanya string yang melakukannya
  // via CreateStr, dan sudah di-free di TValue.Destroy).
end;

function Helper_SliceData(Target, VStart, VEnd, VStep: TValue): TValue;
var
  IdxStart, IdxEnd, IdxStep, Len, i, WriteIdx: Integer; 
  EstCount: Int64; 
  IterArr: TValueList;
  WideStrVal, WideStrKey: UnicodeString; 
begin
  if not (Target.DataType in [dtArray, dtString]) then
  begin
    if Assigned(errMSG) then
      errMSG.callerror(48, 'Helper_SliceData: Hanya mendukung Array dan String', errMSG.xrow, errMSG.xcol); 
    Exit(nil);
  end;

  if Target.DataType = dtArray then 
    Target.ArrayVal.FLock.Acquire;
    
  try
    if Target.DataType = dtArray then 
      Len := Target.ArrayVal.Count
    else 
    begin
      WideStrVal := UnicodeString(Target.StrVal); 
      Len := Length(WideStrVal);
    end;

    if Len = 0 then
    begin
      if Target.DataType = dtArray then Exit(TValue.CreateArray(TValueList.Create(True)))
      else Exit(TValue.CreateStr(''));
    end;
    
    IdxStep := 1;
    if Assigned(VStep) and (VStep.DataType = dtNumeric) then IdxStep := Trunc(VStep.NumVal);
    
    // PERBAIKAN: Mencegah CPU Crash akibat Division By Zero
    if IdxStep = 0 then
    begin
      if Assigned(errMSG) then
        errMSG.callerror(12, 'Helper_SliceData: Nilai Step (loncatan) tidak boleh 0', errMSG.xrow, errMSG.xcol);
      if Target.DataType = dtArray then Exit(TValue.CreateArray(TValueList.Create(True)))
      else Exit(TValue.CreateStr(''));
    end;

    if IdxStep > 0 then IdxStart := 0 else IdxStart := Len - 1;
    if Assigned(VStart) and (VStart.DataType = dtNumeric) then IdxStart := Trunc(VStart.NumVal);
    if IdxStep > 0 then IdxEnd := Len else IdxEnd := -1;
    if Assigned(VEnd) and (VEnd.DataType = dtNumeric) then IdxEnd := Trunc(VEnd.NumVal);
    
    if IdxStart < -1 then IdxStart := -1; if IdxStart > Len then IdxStart := Len;
    if IdxEnd < -1 then IdxEnd := -1; if IdxEnd > Len then IdxEnd := Len;
    
    if (IdxStep > 0) and (IdxEnd > IdxStart) then EstCount := (Int64(IdxEnd) - Int64(IdxStart) - 1) div IdxStep + 1
    else if (IdxStep < 0) and (IdxEnd < IdxStart) then EstCount := (Int64(IdxStart) - Int64(IdxEnd) - 1) div (-IdxStep) + 1
    else EstCount := 0;
      
    if Target.DataType = dtArray then
    begin
      if EstCount > arrMax then 
      begin
        if Assigned(errMSG) then
          errMSG.callerror(86, 'Helper_SliceData: Melebihi array max', errMSG.xrow, errMSG.xcol); 
        Exit(TValue.CreateArray(TValueList.Create(True))); 
      end;
        
      IterArr := TValueList.Create(True);
      try
        if EstCount > 0 then
        begin
          IterArr.Capacity := Integer(EstCount); 
          i := IdxStart;
          while ((IdxStep > 0) and (i < IdxEnd)) or ((IdxStep < 0) and (i > IdxEnd)) do
          begin
            if (i >= 0) and (i < Target.ArrayVal.Count) then
            begin
              if Assigned(Target.ArrayVal[i]) then
                IterArr.Add(Target.ArrayVal[i].Clone)
              else
                IterArr.Add(TValue.CreateNull); 
            end;
            Inc(i, IdxStep);
          end;
        end;
        Result := TValue.CreateArray(IterArr);
      except
        IterArr.Free;
        raise;
      end;      
    end else
    begin
      if EstCount > strMax then 
      begin
        if Assigned(errMSG) then
          errMSG.callerror(85, 'Helper_SliceData: Melebihi string max', errMSG.xrow, errMSG.xcol); 
        Exit(TValue.CreateStr('')); 
      end;

      if EstCount <= 0 then Exit(TValue.CreateStr(''));

      SetLength(WideStrKey, Integer(EstCount));
      WriteIdx := 1;
      i := IdxStart;
      
      while (WriteIdx <= Integer(EstCount)) and (i >= 0) and (i < Len) do
      begin
        WideStrKey[WriteIdx] := WideStrVal[i + 1]; 
        Inc(WriteIdx);
        Inc(i, IdxStep);
      end;
      
      SetLength(WideStrKey, WriteIdx - 1); 
      Result := TValue.CreateStr(UTF8Encode(WideStrKey));
    end;
  finally
    if Target.DataType = dtArray then Target.ArrayVal.FLock.Release;
  end;
end;

constructor TSymbolTable.Create(AParent: TSymbolTable = nil); 
begin 
  FCapacity := 16; 
  SetLength(FBuckets, FCapacity);
  FCount := 0;
  FGeneration := 1;              // ✅ C-3: start di 1, 0 = "belum pernah diisi"
  
  FConsts := TConstSet.Create;
  
  FParent := AParent; 
  if Assigned(FParent) then 
    FParent.Retain; 
    
  FRefCount := 1; 
  FLock := TCriticalSection.Create; 
  FGCState := gcBlack;
  RegisterGC(Self);
end;

destructor TSymbolTable.Destroy; 
begin 
  UnregisterGC(Self);
  
  // ✅ FIX P0.2: Cek dulu apakah sudah di-clear oleh ClearReferences
  //    (GC Zombie mungkin memanggil ClearReferences sebelum Destroy)
  if (FCount > 0) or (Length(FBuckets) > 0) then
    ClearMap;
  
  SetLength(FBuckets, 0);
  FConsts.Free; 
  FLock.Free;
  
  if Assigned(FParent) then 
    FParent.Release; 
    
  inherited; 
end;

procedure TSymbolTable.Resize;
var
  OldBuckets,NewBuckets: array of PHashItem;
  i: Integer;
  Item, NextItem: PHashItem;
  Idx: Cardinal;
  NewCap: Integer; // <-- PERBAIKAN: Gunakan variabel sementara
begin
  OldBuckets := FBuckets;
  NewCap := FCapacity * 2;
  
  // SetLength yang gagal tidak akan mengganggu FCapacity asli
  SetLength(NewBuckets, NewCap);
  
  for i := 0 to High(OldBuckets) do
  begin
    Item := OldBuckets[i];
    while Item <> nil do
    begin
      NextItem := Item^.Next;
      Idx := GlobalHashString(Item^.Key) and (NewCap - 1);
      
      Item^.Next := NewBuckets[Idx];
      NewBuckets[Idx] := Item;
      
      Item := NextItem;
    end;
  end;
  
  FBuckets := NewBuckets; 
  FCapacity := NewCap; // <-- PERBAIKAN: Kapasitas diupdate HANYA setelah alokasi array mutlak berhasil
end;

procedure TSymbolTable.ClearMap;
var
  i: Integer;
  Item, NextItem: PHashItem;
begin
  // ✅ FIX P0.2: Guard jika sudah di-clear
  if (FCount = 0) and (Length(FBuckets) = 0) then Exit;
  
  FLock.Acquire;   // ← Tambahan lock untuk thread safety
  try
    for i := 0 to High(FBuckets) do
    begin
      Item := FBuckets[i];
      FBuckets[i] := nil; 
      
      while Item <> nil do
      begin
        NextItem := Item^.Next;
        if Assigned(Item^.Value) then
        begin
          if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0 then
          begin
            Item^.Value.Free;
          end else
          begin
            // KOREKSI: Kosongkan string secara manual agar OS Heap tidak bocor
            if Item^.Value.DataType = dtString then
              Item^.Value.FStrVal := '';
          end;
          Item^.Value := nil;
        end;
        Dispose(Item); 
        Item := NextItem;
      end;
    end;
    FCount := 0;
    InterlockedIncrement(FGeneration);
  finally
    FLock.Release;
  end;
end;

procedure TSymbolTable.Mark;
var 
  i: Integer;
  Item: PHashItem;
  Snapshot: array of TValue;
  SnapCount: Integer;
begin
  if FGCState = gcBlack then Exit;
  FGCState := gcBlack;
  
  FLock.Acquire; 
  try
    SetLength(Snapshot, FCount);
    SnapCount := 0;
    for i := 0 to High(FBuckets) do
    begin
      Item := FBuckets[i];
      while Item <> nil do
      begin
        if Assigned(Item^.Value) then
        begin
          Snapshot[SnapCount] := Item^.Value;
          Inc(SnapCount);
        end;
        Item := Item^.Next;
      end;
    end;
  finally
    FLock.Release;
  end;
  
  for i := 0 to SnapCount - 1 do Snapshot[i].Mark;
  SetLength(Snapshot, 0);
  
  if Assigned(FParent) then FParent.Mark;
end;

procedure TSymbolTable.Retain; 
begin 
  InterlockedIncrement(FRefCount);
end;

procedure TSymbolTable.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then 
    Self.Free;
end;

procedure TSymbolTable.DefineVar(Name: string; Val: TValue; IsConst: Boolean = False);
var 
  Idx: Cardinal;
  Item: PHashItem;
begin
  if not Assigned(Val) then
  begin
    if Assigned(errMSG) then
      errMSG.callerror(4, 'TSymbolTable.DefineVar; Nil value for '+Name, errMSG.xrow, errMSG.xcol);
    Exit;
  end;
  
  FLock.Acquire;
  try 
    Idx := GlobalHashString(Name) and (FCapacity - 1);
    
    Item := FBuckets[Idx];
    while Item <> nil do
    begin
      if Item^.Key = Name then
      begin
        // ✅ FIX P0.6: Free Val DULU, baru throw
        //    Ini mencegah double-free jika caller juga Free Val di except handler
        Val.Free;
        
        if Assigned(errMSG) then
          errMSG.callerror(9, 'TSymbolTable.DefineVar;' + Name, 
                           errMSG.xrow, errMSG.xcol); 
        // callerror akan raise — tidak akan sampai sini
        Exit;
      end;
      Item := Item^.Next;
    end;
    
    New(Item);
    Item^.Key := Name;
    Item^.Value := Val;
    Item^.Next := FBuckets[Idx];
    FBuckets[Idx] := Item;
    Inc(FCount);
    
    if IsConst then FConsts.Add(Name);
    
    if FCount > (FCapacity * 3) div 4 then Resize;
  finally
    FLock.Release; 
  end;
end;

procedure TSymbolTable.DefineOrReplaceVar(Name: string; Val: TValue; IsConst: Boolean = False);
var
  Idx: Cardinal;
  Item: PHashItem;
  OldVal: TValue;
begin
  if not Assigned(Val) then
  begin
    if Assigned(errMSG) then
      errMSG.callerror(4, 'TSymbolTable.DefineOrReplaceVar; Nil for ' + Name,
                       errMSG.xrow, errMSG.xcol);
    Exit;
  end;

  OldVal := nil;

  FLock.Acquire;
  try
    Idx := GlobalHashString(Name) and (FCapacity - 1);
    Item := FBuckets[Idx];

    while Item <> nil do
    begin
      if Item^.Key = Name then
      begin
        // Overwrite existing binding
        OldVal := Item^.Value;
        Item^.Value := Val;
        Break;
      end;
      Item := Item^.Next;
    end;

    if Item = nil then
    begin
      // Fresh entry — sama seperti DefineVar
      New(Item);
      Item^.Key := Name;
      Item^.Value := Val;
      Item^.Next := FBuckets[Idx];
      FBuckets[Idx] := Item;
      Inc(FCount);

      if IsConst then FConsts.Add(Name);

      if FCount > (FCapacity * 3) div 4 then Resize;
    end;
  finally
    FLock.Release;
  end;

  // ✅ S-2 pattern: deferred free di luar lock
  if Assigned(OldVal) then
  begin
    OldVal.Free;
    OldVal := nil;
  end;
end;

procedure TSymbolTable.AssignVar(Name: string; Val: TValue);
var
  Idx: Cardinal;
  Item: PHashItem;
  OldVal: TValue;
  FoundLocal: Boolean;
  ParentRef: TSymbolTable;
begin
  OldVal := nil;
  FoundLocal := False;
  ParentRef := nil;

  FLock.Acquire;
  try
    if FConsts.Contains(Name) then
    begin
      if Assigned(errMSG) then
        errMSG.callerror(10, 'TSymbolTable.AssignVar;'+Name, errMSG.xrow, errMSG.xcol);
      Exit;
    end;

    Idx := GlobalHashString(Name) and (FCapacity - 1);
    Item := FBuckets[Idx];

    while Item <> nil do
    begin
      if Item^.Key = Name then
      begin
        FoundLocal := True;
        if Item^.Value <> Val then
        begin
          OldVal := Item^.Value;
          Item^.Value := Val;   // ← swap atomik di dalam lock
          if FGCState = gcBlack then Val.Mark;
        end;
        Break;
      end;
      Item := Item^.Next;
    end;

    ParentRef := FParent;
    if Assigned(ParentRef) then
      ParentRef.Retain;
  finally
    FLock.Release;
  end;

  // ✅ S-2: Deferred free — di LUAR lock.
  // Race window sudah ditutup karena Item^.Value sudah di-swap
  // ke Val baru DI DALAM lock. Thread lain yang baca akan mendapat
  // Val baru (fresh), bukan OldVal (stale).
  if Assigned(OldVal) then
  begin
    OldVal.Free;
    OldVal := nil;
  end;

  if not FoundLocal then
  begin
    if Assigned(ParentRef) then
    begin
      try
        ParentRef.AssignVar(Name, Val);
      finally
        ParentRef.Release;
      end;
    end
    else
    begin
      Val.Free;
      if Assigned(errMSG) then
        errMSG.callerror(11, 'TSymbolTable.AssignVar;'+Name, errMSG.xrow, errMSG.xcol);
    end;
  end
  else
  begin
    if Assigned(ParentRef) then
      ParentRef.Release;
  end;
end;

function TSymbolTable.GetVar(Name: string): TValue;
var 
  Idx: Cardinal;
  Item: PHashItem;
  FoundVal: TValue;
  ParentRef: TSymbolTable;
begin
  FoundVal := nil;
  ParentRef := nil;
  
  FLock.Acquire;
  try
    Idx := GlobalHashString(Name) and (FCapacity - 1);
    Item := FBuckets[Idx];
    
    while Item <> nil do
    begin
      if (Item^.Key = Name) then
      begin
        if Assigned(Item^.Value) then
          FoundVal := Item^.Value.Clone
        else
          FoundVal := TValue.CreateNull;
        Break;
      end;
      Item := Item^.Next;
    end;
    
    // ✅ FIX P1.7: Snapshot + retain parent di dalam lock
    ParentRef := FParent;
    if Assigned(ParentRef) then
      ParentRef.Retain;
  finally
    FLock.Release; 
  end;
  
  if Assigned(FoundVal) then 
  begin
    if Assigned(ParentRef) then ParentRef.Release;
    Exit(FoundVal);
  end;
  
  if Assigned(ParentRef) then 
  begin
    try
      Result := ParentRef.GetVar(Name);
    finally
      ParentRef.Release;
    end;
  end
  else 
  begin
    if Assigned(errMSG) then
      errMSG.callerror(11, 'TSymbolTable.GetVar;'+ Name, errMSG.xrow, errMSG.xcol);
    Result := nil;
  end;
end;

function TSymbolTable.GetGlobal: TSymbolTable;
var
  P: TSymbolTable;
begin
  P := Self;
  while (P <> nil) and (P.FParent <> nil) do
    P := P.FParent;
  Result := P;
end;

function TSymbolTable.HasVar(Name: string): Boolean;
var
  Idx: Cardinal;
  Item: PHashItem;
  ParentRef: TSymbolTable;
begin
  Result := False;
  ParentRef := nil;
  
  FLock.Acquire; 
  try
    Idx := GlobalHashString(Name) and (FCapacity - 1);
    Item := FBuckets[Idx];
    
    while Item <> nil do
    begin
      if Item^.Key = Name then 
      begin
        Result := True;
        Exit;   // FLock akan di-release oleh finally
      end;
      Item := Item^.Next;
    end;
    
    ParentRef := FParent;
    if Assigned(ParentRef) then ParentRef.Retain;
  finally
    FLock.Release;
  end;
  
  if Assigned(ParentRef) then 
  begin
    try
      Result := ParentRef.HasVar(Name);
    finally
      ParentRef.Release;
    end;
  end;
end;

function TSymbolTable.GetExportedDict: TDictValue;
var
  i: Integer;
  Item: PHashItem;
  ResultDict: TDictValue;
begin
  ResultDict := TDictValue.Create;
  
  FLock.Acquire;
  try
    try
      for i := 0 to High(FBuckets) do
      begin
        Item := FBuckets[i];
        while Item <> nil do
        begin
          // Salin semua variabel dan fungsi, KECUALI variabel built-in VM
          if (Length(Item^.Key) > 0) and (Item^.Key[1] <> '#') then
          begin
            if Assigned(Item^.Value) then
              ResultDict.SetValue(Item^.Key, Item^.Value.Clone);
          end;
          Item := Item^.Next;
        end;
      end;
    except
      // PROTEKSI MEMORI MUTLAK: Bersihkan instance dan seluruh hashmap internalnya jika gagal!
      ResultDict.Free; 
      raise;
    end;
  finally
    FLock.Release;
  end;
  
  Result := ResultDict;
end;

procedure TSymbolTable.ClearReferences;
begin
  FLock.Acquire;
  try ClearMap; finally FLock.Release; end;
end;

function TSymbolTable.AtomicAddNumeric(const Name: string; Delta: Double): Boolean;
var
  Idx: Cardinal;
  Item: PHashItem;
  ParentRef: TSymbolTable;
  NewVal: TValue;
begin
  Result := False;
  ParentRef := nil;
  
  FLock.Acquire;
  try
    if FConsts.Contains(Name) then Exit; // const — bail
    
    Idx := GlobalHashString(Name) and (FCapacity - 1);
    Item := FBuckets[Idx];
    
    while Item <> nil do
    begin
      if Item^.Key = Name then
      begin
        if Assigned(Item^.Value) and (Item^.Value.DataType = dtNumeric) then
        begin
          // ✅ FAST PATH: mutasi FNumVal langsung. Karena kita di dalam FLock,
          // ini serialized terhadap AtomicAddNumeric lain → benar-benar atomic.
          Item^.Value.FNumVal := Item^.Value.FNumVal + Delta;
          Result := True;
          Exit;
        end
        else if (not Assigned(Item^.Value)) or (Item^.Value.DataType = dtNull) then
        begin
          // Null → coerce to numeric
          NewVal := TValue.CreateNum(Delta);
          if Assigned(Item^.Value) then Item^.Value.Free;
          Item^.Value := NewVal;
          Result := True;
          Exit;
        end
        else
        begin
          // Non-numeric — bail, caller falls back ke Helper_MergeStrings dll.
          Exit;
        end;
      end;
      Item := Item^.Next;
    end;
    
    // Not found locally — walk to parent
    ParentRef := FParent;
    if Assigned(ParentRef) then ParentRef.Retain;
  finally
    FLock.Release;
  end;
  
  if Assigned(ParentRef) then
  begin
    try
      Result := ParentRef.AtomicAddNumeric(Name, Delta);
    finally
      ParentRef.Release;
    end;
  end;
end;

function TSymbolTable.GetVariableNames(IncludeInternal: Boolean = False): TStringArray;
var
  i, Count: Integer;
  Item: PHashItem;
begin
  Result := nil;
  FLock.Acquire;
  try
    SetLength(Result, FCount);
    Count := 0;
    for i := 0 to High(FBuckets) do
    begin
      Item := FBuckets[i];
      while Item <> nil do
      begin
        if IncludeInternal or 
           (Length(Item^.Key) = 0) or (Item^.Key[1] <> '#') then
        begin
          Result[Count] := Item^.Key;
          Inc(Count);
        end;
        Item := Item^.Next;
      end;
    end;
    SetLength(Result, Count);
  finally
    FLock.Release;
  end;
end;

function TSymbolTable.FindLocalEntry(const Name: string; ForWrite: Boolean = False): PHashItem;
var
  Idx: Cardinal;
  Item: PHashItem;
begin
  Result := nil;
  FLock.Acquire;
  try
    // PERBAIKAN: jika ForWrite dan entry adalah const, return nil
    if ForWrite and FConsts.Contains(Name) then Exit;
    
    Idx := GlobalHashString(Name) and (FCapacity - 1);
    Item := FBuckets[Idx];
    
    while Item <> nil do
    begin
      if Item^.Key = Name then
      begin
        Result := Item;
        Exit;
      end;
      Item := Item^.Next;
    end;
  finally
    FLock.Release;
  end;
end;

constructor TLiteralNode.Create(AVal: TValue); 
begin 
    Val := AVal; 
end;

destructor TLiteralNode.Destroy; 
begin 
    Val.Free; inherited; 
end;  

constructor TCSEOptimizer.Create;
begin
  FExprCache := TCSECacheMap.Create;
  FVarDeps := TVarDependencyMap.Create;
  FTempCount := 0;
end;

destructor TCSEOptimizer.Destroy;
var
  i: Integer;
begin
  FExprCache.Free;
  for i := 0 to FVarDeps.Count - 1 do
    FVarDeps.Data[i].Free; // Bersihkan TStringList internal
  FVarDeps.Free;
  inherited;
end;

function TCSEOptimizer.HashPureExpression(Node: TNode; DepVars: TStringList): string;
var
  HashL, HashR: string;
begin
  Result := '';
  if Node = nil then Exit;
  
  if Node is TVariableNode then 
  begin
    Result := 'VAR:' + TVariableNode(Node).VarName;
    if DepVars.IndexOf(TVariableNode(Node).VarName) = -1 then
      DepVars.Add(TVariableNode(Node).VarName);
  end else 
  if Node is TLiteralNode then
  begin
    case TLiteralNode(Node).Val.DataType of
      dtNumeric: Result := 'NUM:' + FloatToStr(TLiteralNode(Node).Val.NumVal, FS); 
      dtString:  Result := 'STR:' + TLiteralNode(Node).Val.StrVal;
      dtBoolean: if TLiteralNode(Node).Val.BoolVal then Result := 'BOOL:T' else Result := 'BOOL:F';
      dtNull:    Result := 'NULL:0';
      else       Result := 'UNK:?';
    end;
  end else 
  if Node is TUnaryOpNode then
  begin
    Result := 'UNARY:' + TUnaryOpNode(Node).Op + '(' + HashPureExpression(TUnaryOpNode(Node).Expr, DepVars) + ')';
  end else 
  if Node is TBinaryOpNode then
  begin
    HashL := HashPureExpression(TBinaryOpNode(Node).Left, DepVars);
    HashR := HashPureExpression(TBinaryOpNode(Node).Right, DepVars);
    
    // Pertahankan opAdd di luar blok komutatif demi mengamankan konkatenasi String.
    if TBinaryOpNode(Node).Op in [opMul, opEq, opNotEq] then
    begin
      // Pengurutan komutatif untuk ekspresi murni O(1)
      if CompareStr(HashL, HashR) > 0 then
        Result := '(' + HashR + '|' + IntToStr(Integer(TBinaryOpNode(Node).Op)) + '|' + HashL + ')'
      else
        Result := '(' + HashL + '|' + IntToStr(Integer(TBinaryOpNode(Node).Op)) + '|' + HashR + ')';
    end else
    begin
      // Mode Kaku (Kiri ke Kanan mutlak)
      Result := '(' + HashL + '|' + IntToStr(Integer(TBinaryOpNode(Node).Op)) + '|' + HashR + ')';
    end;
  end;
end;

procedure TCSEOptimizer.RegisterDependencies(const HashStr: string; DepVars: TStringList);
var
  i, Idx: Integer;
  List: TStringList;
begin
  for i := 0 to DepVars.Count - 1 do
  begin
    Idx := FVarDeps.IndexOf(DepVars[i]);
    if Idx = -1 then
    begin
      List := TStringList.Create;
      FVarDeps.Add(DepVars[i], List);
    end
    else
      List := FVarDeps.Data[Idx];
      
    if List.IndexOf(HashStr) = -1 then
      List.Add(HashStr);
  end;
end;

procedure TCSEOptimizer.InvalidateCache(const VarName: string);
var
  Idx, CacheIdx, i: Integer;
  List: TStringList;
begin
  Idx := FVarDeps.IndexOf(VarName);
  if Idx <> -1 then
  begin
    List := FVarDeps.Data[Idx];
    for i := 0 to List.Count - 1 do
    begin
      // PERBAIKAN LOGIKA: Gunakan IndexOf dan Delete untuk menjamin kompatibilitas FGL
      CacheIdx := FExprCache.IndexOf(List[i]);
      if CacheIdx <> -1 then 
        FExprCache.Delete(CacheIdx);
    end;
    List.Clear; 
  end;
end;

function TCSEOptimizer.IsPure(Node: TNode): Boolean;
begin
  if (Node is TVariableNode) or (Node is TLiteralNode) then Result := True
  else if Node is TUnaryOpNode then 
    Result := IsPure(TUnaryOpNode(Node).Expr)
  else if Node is TBinaryOpNode then
    Result := IsPure(TBinaryOpNode(Node).Left) and IsPure(TBinaryOpNode(Node).Right)
  else
    Result := False; 
end;

function TCSEOptimizer.HasSideEffect(Node: TNode): Boolean;
var i: Integer;
begin
  Result := False;
  if Node = nil then Exit;

  // PERBAIKAN: Penambahan (Node is TReturnNode) untuk mencegah optimasi ilegal setelah Return
  if (Node is TArrayAssignNode)  or (Node is TMemberAssignNode) or 
     (Node is TLockNode)         or (Node is TYieldNode) or 
     (Node is TNewNode)          or (Node is TListComprehensionNode) or 
     (Node is TWhileNode)        or (Node is TForNode) or
     (Node is TForEachNode)      or (Node is TRepeatNode) or
     (Node is TMethodCallNode)   or (Node is TIfNode) or 
     (Node is TTryCatchNode)     or (Node is TCaseNode) or 
     (Node is TDeferNode)        or (Node is TReturnNode) then Exit(True); 
     
  // Evaluasi side-effect berdasarkan ekspresi (RHS)
  if Node is TAssignmentNode then Exit(HasSideEffect(TAssignmentNode(Node).Expr));
  if Node is TMultiAssignNode then Exit(HasSideEffect(TMultiAssignNode(Node).Expr));
  if Node is TVarDeclNode then Exit(HasSideEffect(TVarDeclNode(Node).Expr));

  if Node is TBinaryOpNode then 
    Result := HasSideEffect(TBinaryOpNode(Node).Left) or HasSideEffect(TBinaryOpNode(Node).Right)
  else if Node is TUnaryOpNode then 
    Result := HasSideEffect(TUnaryOpNode(Node).Expr)
  else if Node is TFunctionCallNode then
  begin
    for i := 0 to TFunctionCallNode(Node).Args.Count - 1 do
      if HasSideEffect(TNode(TFunctionCallNode(Node).Args[i])) then Exit(True);
    Result := True; 
  end
  else if Node is TBlockNode then
  begin
    for i := 0 to TBlockNode(Node).Statements.Count - 1 do
      if HasSideEffect(TNode(TBlockNode(Node).Statements[i])) then Exit(True);
  end;
end;

procedure TCSEOptimizer.CountExpressions(Block: TBlockNode; var Counts: TStringList);
var
  i: Integer;
  Node: TNode;
  HashStr: string;
  DepVars: TStringList;
begin
  if Block = nil then Exit;
  for i := 0 to Block.Statements.Count - 1 do
  begin
    Node := TNode(Block.Statements[i]);
    if (Node is TAssignmentNode) 
       and IsPure(TAssignmentNode(Node).Expr)
       and (TAssignmentNode(Node).Expr is TBinaryOpNode) then
    begin
      DepVars := TStringList.Create;
      try
        HashStr := HashPureExpression(TAssignmentNode(Node).Expr, DepVars);
        Counts.Values[HashStr] := 
          IntToStr(StrToIntDef(Counts.Values[HashStr], 0) + 1);
      finally
        DepVars.Free;
      end;
    end;
  end;
end;

procedure TCSEOptimizer.OptimizeBlock(Block: TBlockNode);
var
  i, CacheIdx: Integer;
  Node, RHS: TNode;
  HashStr, TempName: string;
  DeclNode: TVarDeclNode;
  DepVars: TStringList;
  HashCounts: TStringList;   // ✅ TAHAP B — B-1
  HashFreq: Integer;         // ✅ TAHAP B — B-1
begin
  if Block = nil then Exit;

  // ✅ TAHAP B — B-1: Pre-count frekuensi ekspresi di block ini
  HashCounts := TStringList.Create;
  try
    CountExpressions(Block, HashCounts);

    i := 0;
    while i < Block.Statements.Count do
    begin
      Node := TNode(Block.Statements[i]);
      
      if HasSideEffect(Node) then
      begin
        FExprCache.Clear; 
        for CacheIdx := 0 to FVarDeps.Count - 1 do
          FVarDeps.Data[CacheIdx].Free;
        FVarDeps.Clear;
      end;

      // --- 2. INVALIDASI TARGET LOKAL (LHS) ---
      // (Aman dipanggil meski Cache baru saja di-clear, karena InvalidateCache tidak akan menemukan apa-apa)
      if Node is TAssignmentNode then
        InvalidateCache(TAssignmentNode(Node).TargetName)
      else if Node is TVarDeclNode then
        InvalidateCache(TVarDeclNode(Node).VarName)
      else if Node is TMultiAssignNode then
      begin
        for CacheIdx := 0 to TMultiAssignNode(Node).Targets.Count - 1 do
          InvalidateCache(TMultiAssignNode(Node).Targets[CacheIdx]);
      end;

      // --- 3. SUBSTITUSI EKSPRESI (Mencegah Eksekusi Ulang Kode) ---
      if Node is TAssignmentNode then
      begin
        RHS := TAssignmentNode(Node).Expr;
        if IsPure(RHS) and (RHS is TBinaryOpNode) then
        begin
          DepVars := TStringList.Create;
          try
            HashStr := HashPureExpression(RHS, DepVars);
            
            // ✅ TAHAP B — B-1: Hanya promote jika ekspresi muncul ≥ 2×
            HashFreq := StrToIntDef(HashCounts.Values[HashStr], 0);
            
            if HashFreq >= 2 then
            begin
              CacheIdx := FExprCache.IndexOf(HashStr);
              
              if CacheIdx <> -1 then
              begin
                // CACHE HIT
                TempName := FExprCache.Data[CacheIdx];
                TAssignmentNode(Node).Expr := TVariableNode.Create(TempName);
                RHS.Free;
              end
              else
              begin
                // CACHE MISS
                Inc(FTempCount);
                TempName := '#cse_' + IntToStr(FTempCount);
                
                DeclNode := TVarDeclNode.Create(TempName, RHS, True);
                Block.Statements.Insert(i, DeclNode); 
                
                Inc(i); 
                Node := TNode(Block.Statements[i]);
                
                TAssignmentNode(Node).Expr := TVariableNode.Create(TempName);
                
                FExprCache.Add(HashStr, TempName);
                RegisterDependencies(HashStr, DepVars);
              end;
            end;
            // else: skip — biarkan ekspresi apa adanya
          finally
            DepVars.Free;
          end;
        end;
      end;
      
      // 4. TRAVERSAL REKURSIF MENDALAM
      if Node is TBlockNode then OptimizeBlock(TBlockNode(Node));
      if Node is TIfNode then
      begin
        if TIfNode(Node).ThenBranch is TBlockNode then OptimizeBlock(TBlockNode(TIfNode(Node).ThenBranch));
        if TIfNode(Node).ElseBranch is TBlockNode then OptimizeBlock(TBlockNode(TIfNode(Node).ElseBranch));
      end;
      
      if Node is TWhileNode then
        if TWhileNode(Node).Body is TBlockNode then OptimizeBlock(TBlockNode(TWhileNode(Node).Body));
      if Node is TForNode then
        if TForNode(Node).Body is TBlockNode then OptimizeBlock(TBlockNode(TForNode(Node).Body));
      if Node is TForEachNode then
        if TForEachNode(Node).Body is TBlockNode then OptimizeBlock(TBlockNode(TForEachNode(Node).Body));
      if Node is TRepeatNode then
        if TRepeatNode(Node).Body is TBlockNode then OptimizeBlock(TBlockNode(TRepeatNode(Node).Body));
      if Node is TCaseNode then
      begin
        for CacheIdx := 0 to High(TCaseNode(Node).Branches) do
          if TCaseNode(Node).Branches[CacheIdx].Body is TBlockNode then 
            OptimizeBlock(TBlockNode(TCaseNode(Node).Branches[CacheIdx].Body));
        if TCaseNode(Node).ElseBranch is TBlockNode then 
          OptimizeBlock(TBlockNode(TCaseNode(Node).ElseBranch));
      end;
      if Node is TTryCatchNode then
      begin
        if TTryCatchNode(Node).TryBlock is TBlockNode then OptimizeBlock(TBlockNode(TTryCatchNode(Node).TryBlock));
        if TTryCatchNode(Node).CatchBlock is TBlockNode then OptimizeBlock(TBlockNode(TTryCatchNode(Node).CatchBlock));
        if TTryCatchNode(Node).FinallyBlock is TBlockNode then OptimizeBlock(TBlockNode(TTryCatchNode(Node).FinallyBlock));
      end;
      if Node is TLockNode then
        if TLockNode(Node).Body is TBlockNode then OptimizeBlock(TBlockNode(TLockNode(Node).Body));
  
      Inc(i);
    end;
  finally
    HashCounts.free;
  end;
end;

function CompareTValue(Item1, Item2: TValue): Integer;
begin
  // Cegah pelanggaran transivitas QuickSort
  if (not Assigned(Item1)) and (not Assigned(Item2)) then Exit(0);
  if not Assigned(Item1) then Exit(-1); // Dorong nilai nil ke sisi terkiri
  if not Assigned(Item2) then Exit(1);  // Dorong nilai nil ke sisi terkiri
  
  if Item1.DataType = Item2.DataType then
  begin
    case Item1.DataType of
      dtNumeric: 
        if Item1.NumVal < Item2.NumVal then Result := -1
        else if Item1.NumVal > Item2.NumVal then Result := 1
        else Result := 0;
      dtString:  
        if Item1.StrVal < Item2.StrVal then Result := -1
        else if Item1.StrVal > Item2.StrVal then Result := 1
        else Result := 0;
      dtBoolean: 
        if Item1.BoolVal = Item2.BoolVal then Result := 0
        else if Item1.BoolVal then Result := 1
        else Result := -1;
      else Result := 0;
    end;
  end else
  begin
    if Ord(Item1.DataType) < Ord(Item2.DataType) then Result := -1
    else if Ord(Item1.DataType) > Ord(Item2.DataType) then Result := 1
    else Result := 0;
  end;
end;

procedure QuickSortTValueList(List: TValueList; iLo, iHi: Integer);
var
  Lo, Hi: Integer;
  Pivot: TValue;
begin
  if (List = nil) or (List.Count = 0) then Exit;
  Lo := iLo;
  Hi := iHi;
  Pivot := List[(Lo + Hi) div 2];
  repeat
    while CompareTValue(List[Lo], Pivot) < 0 do Inc(Lo);
    while CompareTValue(List[Hi], Pivot) > 0 do Dec(Hi);
    if Lo <= Hi then
    begin
      // : Gunakan Exchange agar TFPGObjectList HANYA menukar pointer
      // tanpa menghancurkan (Free) instance TValue lama secara sepihak.
      List.Exchange(Lo, Hi);
      Inc(Lo); Dec(Hi);
    end;
  until Lo > Hi;
  if Hi > iLo then QuickSortTValueList(List, iLo, Hi);
  if Lo < iHi then QuickSortTValueList(List, Lo, iHi);
end;

function Helper_GetArraySnapshot(ArrVal: TValueList; out SnapCount: Integer): TValueArray;
var
  i, j: Integer;
begin
  Result := nil;
  ArrVal.FLock.Acquire;
  try
    SnapCount := ArrVal.Count;
    SetLength(Result, SnapCount);
    try
      for i := 0 to SnapCount - 1 do
      begin
        if Assigned(ArrVal[i]) then Result[i] := ArrVal[i].Clone 
        else Result[i] := TValue.CreateNull;
      end;
    except
      for j := 0 to i - 1 do
        if Assigned(Result[j]) then Result[j].Free;
      SetLength(Result, 0);
      SnapCount := 0;
      raise;
    end;
  finally 
    ArrVal.FLock.Release; 
  end;
end;

//shortcut array
function BuiltIn_Array_Push(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i: Integer;
  ClonedVal: TValue;
begin
  if Length(Args) < 1 then errMSG.callerror(60, 'Array.push', errMSG.xrow, errMSG.xcol);
  
  TargetObj.ArrayVal.FLock.Acquire;
  try
    if TargetObj.ArrayVal.Count + Length(Args) > arrMax then 
      errMSG.callerror(161, 'Array.push', errMSG.xrow, errMSG.xcol);
      
    for i := 0 to High(Args) do
    begin
      // PERBAIKAN: Proteksi ketat untuk mencegah Access Violation
      if Assigned(Args[i]) then
        ClonedVal := Args[i].Clone
      else
        ClonedVal := TValue.CreateNull;
        
      try
        TargetObj.ArrayVal.Add(ClonedVal);
      except
        ClonedVal.Free; // Mencegah memory leak jika Add gagal
        raise;
      end;
    end;
    
    Result := TValue.CreateNum(TargetObj.ArrayVal.Count);
  finally 
    TargetObj.ArrayVal.FLock.Release; 
  end;
end;

function BuiltIn_Array_Pop(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if Length(Args) <> 0 then errMSG.callerror(61, 'Array.pop', errMSG.xrow, errMSG.xcol);
  TargetObj.ArrayVal.FLock.Acquire;
  try
    if TargetObj.ArrayVal.Count > 0 then 
    begin
      Result := TargetObj.ArrayVal[TargetObj.ArrayVal.Count - 1].Clone;
      TargetObj.ArrayVal.Delete(TargetObj.ArrayVal.Count - 1);
    end 
    else Result := TValue.CreateNull;
  finally 
    TargetObj.ArrayVal.FLock.Release; 
  end;
end;

function BuiltIn_Array_Sort(TargetObj: TValue; const Args: array of TValue): TValue;
var
  MiniVM: TVM;
  SortChunk: TChunk;
  i, j, ArrCount: Integer;
  CmpRes, Temp: TValue;
  TempSnapshot: TValueArray;
begin
  if (Length(Args) > 1) or ((Length(Args) = 1) and (Args[0].DataType <> dtFunction)) then 
    errMSG.callerror(62, 'Array.sort([callback]) hanya menerima maksimal 1 argumen fungsi', errMSG.xrow, errMSG.xcol);
  
  if Length(Args) = 1 then
  begin
    // PERBAIKAN FATAL: Gunakan Snapshot untuk mengisolasi mutasi array dari dalam callback user
    // saat proses sort berjalan (mencegah Access Violation & Out-of-bounds crash).
    TempSnapshot := Helper_GetArraySnapshot(TargetObj.ArrayVal, ArrCount);
    try
      if ArrCount > 1 then
      begin
        if Assigned(Args[0].ClosureEnv) then MiniVM := TVM.Create(Args[0].ClosureEnv)
        else MiniVM := TVM.Create(nil);
        
        SortChunk := TChunk.Create;
        try
          SortChunk.AddInstruction(opcCall, 2); 
          SortChunk.AddInstruction(opcReturn);
          
          for i := 0 to ArrCount - 2 do
            for j := 0 to ArrCount - i - 2 do
            begin
              MiniVM.Push(Args[0].Clone);
              MiniVM.Push(TempSnapshot[j].Clone);
              MiniVM.Push(TempSnapshot[j+1].Clone);
              CmpRes := MiniVM.Run(SortChunk);
              try
                // Jika callback mengembalikan > 0, swap pointer langsung di dalam snapshot
                if (CmpRes.DataType = dtNumeric) and (CmpRes.NumVal > 0) then
                begin
                  Temp := TempSnapshot[j];
                  TempSnapshot[j] := TempSnapshot[j+1];
                  TempSnapshot[j+1] := Temp;
                end;
              finally
                CmpRes.Free;
              end;
            end;
        finally
          if Assigned(SortChunk) then SortChunk.Free;
          if Assigned(MiniVM) then MiniVM.Free;
        end;
      end;

      // Kunci objek dan terapkan kembali Snapshot yang sudah terurut
      TargetObj.ArrayVal.FLock.Acquire;
      try
        TargetObj.ArrayVal.Clear;
        for i := 0 to ArrCount - 1 do
        begin
          if Assigned(TempSnapshot[i]) then 
            TargetObj.ArrayVal.Add(TempSnapshot[i].Clone);
        end;
      finally
        TargetObj.ArrayVal.FLock.Release;
      end;
      
    finally
      Helper_FreeArraySnapshot(TempSnapshot);
    end;
  end
  else
  begin
    // Native sort (tanpa callback VM) aman dilakukan secara in-place
    TargetObj.ArrayVal.FLock.Acquire;
    try
      if TargetObj.ArrayVal.Count > 1 then
        QuickSortTValueList(TargetObj.ArrayVal, 0, TargetObj.ArrayVal.Count - 1);
    finally 
      TargetObj.ArrayVal.FLock.Release; 
    end;
  end;
  
  Result := TargetObj.Clone; 
end;

function BuiltIn_Array_Clear(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if Length(Args) <> 0 then errMSG.callerror(144, 'Array.clear() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
  TargetObj.ArrayVal.FLock.Acquire;
  try
    TargetObj.ArrayVal.Clear;
  finally
    TargetObj.ArrayVal.FLock.Release;
  end;
  Result := TValue.CreateNull;
end;

function BuiltIn_Array_Reverse(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i, j: Integer;
begin
  if Length(Args) <> 0 then errMSG.callerror(144, 'Array.reverse() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
  TargetObj.ArrayVal.FLock.Acquire;
  try
    i := 0;
    j := TargetObj.ArrayVal.Count - 1;
    while i < j do
    begin
      TargetObj.ArrayVal.Exchange(i, j); 
      Inc(i);
      Dec(j);
    end;
  finally
    TargetObj.ArrayVal.FLock.Release;
  end;
  Result := TargetObj.Clone; 
end;

function BuiltIn_Array_Join(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i, WritePos, SepLen: Integer;
  TotalLen: Int64; 
  Sep, ResStr: string;
  StrArr: array of string;
begin
  if Length(Args) > 1 then errMSG.callerror(144, 'Array.join([separator]) menerima maksimal 1 argumen', errMSG.xrow, errMSG.xcol);

  Sep := ',';
  // PERBAIKAN: Jika argumen ada namun bukan string (misal: numerik), konversi argumen tersebut,
  // BUKAN mengabaikannya lalu menggunakan default separator koma.
  if Length(Args) = 1 then
  begin
    if Args[0].DataType = dtString then Sep := Args[0].StrVal
    else Sep := TValueToString(Args[0], False); 
  end;
  SepLen := Length(Sep);

  TargetObj.ArrayVal.FLock.Acquire;
  try
    SetLength(StrArr, TargetObj.ArrayVal.Count);
    TotalLen := 0;
    
    for i := 0 to TargetObj.ArrayVal.Count - 1 do
    begin
      StrArr[i] := TValueToString(TargetObj.ArrayVal[i], False);
      TotalLen := TotalLen + Int64(Length(StrArr[i]));
    end;

    if TargetObj.ArrayVal.Count > 1 then
      TotalLen := TotalLen + (Int64(SepLen) * Int64(TargetObj.ArrayVal.Count - 1));

    if TotalLen > strMax then
      errMSG.callerror(40, 'BuiltIn_Array_Join: Ukuran string melampaui batas!', errMSG.xrow, errMSG.xcol);

    SetLength(ResStr, Integer(TotalLen)); 
    WritePos := 1;

    for i := 0 to High(StrArr) do
    begin
      if Length(StrArr[i]) > 0 then
      begin
        Move(StrArr[i][1], ResStr[WritePos], Length(StrArr[i]));
        Inc(WritePos, Length(StrArr[i]));
      end;
      if (i < High(StrArr)) and (SepLen > 0) then
      begin
        Move(Sep[1], ResStr[WritePos], SepLen);
        Inc(WritePos, SepLen);
      end;
    end;
  finally
    TargetObj.ArrayVal.FLock.Release;
    SetLength(StrArr, 0); 
  end;
  Result := TValue.CreateStr(ResStr);
end;
//batas rapikan
function BuiltIn_Array_IndexOf(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i: Integer;
begin
  if Length(Args) <> 1 then errMSG.callerror(144, 'Array.indexOf(value) butuh tepat 1 argumen', errMSG.xrow, errMSG.xcol);
  
  TargetObj.ArrayVal.FLock.Acquire;
  try
    for i := 0 to TargetObj.ArrayVal.Count - 1 do
    begin
      if ValuesAreEqual(TargetObj.ArrayVal[i], Args[0]) then
        Exit(TValue.CreateNum(i)); 
    end;
  finally
    TargetObj.ArrayVal.FLock.Release;
  end;
  
  Result := TValue.CreateNum(-1); 
end;

function BuiltIn_Array_Map(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i, ArrCount: Integer;
  CallbackFunc, MappedVal, ValIndex: TValue;
  NewArr: TValueList;
  TempSnapshot: TValueArray;
  MiniVM: TVM;
  LoopChunk: TChunk;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtFunction) then 
    errMSG.callerror(137, 'Array.map(callback)', errMSG.xrow, errMSG.xcol);
    
  CallbackFunc := Args[0];
  NewArr := TValueList.Create(True);
  NewArr.Retain;
  TempSnapshot := Helper_GetArraySnapshot(TargetObj.ArrayVal, ArrCount);
  
  if Assigned(CallbackFunc.ClosureEnv) then MiniVM := TVM.Create(CallbackFunc.ClosureEnv)
  else MiniVM := TVM.Create(nil); 
  
  LoopChunk := TChunk.Create;
  LoopChunk.AddInstruction(opcCall, 3); 
  LoopChunk.AddInstruction(opcReturn);  
  
  try
    for i := 0 to ArrCount - 1 do
    begin
      ValIndex := TValue.CreateNum(i); 
      try
        MiniVM.Push(CallbackFunc.Clone);
        MiniVM.Push(TempSnapshot[i].Clone);  
        MiniVM.Push(ValIndex.Clone);         
        MiniVM.Push(TargetObj.Clone);        
        MappedVal := MiniVM.Run(LoopChunk);  
      finally
        ValIndex.Free; 
      end;
      
      try NewArr.Add(MappedVal);
      except MappedVal.Free; raise; end;
    end;
    Result := TValue.CreateArray(NewArr); 
  finally
    LoopChunk.Free;
    MiniVM.Free;
    Helper_FreeArraySnapshot(TempSnapshot); 
    NewArr.Release;
  end;
end;

function BuiltIn_Array_Filter(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i, ArrCount: Integer;
  CallbackFunc, BoolRes, ValIndex, ClonedVal: TValue;
  NewArr: TValueList; 
  TempSnapshot: TValueArray;
  MiniVM: TVM;
  LoopChunk: TChunk;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtFunction) then 
    errMSG.callerror(137, 'Array.filter(callback)', errMSG.xrow, errMSG.xcol);
    
  CallbackFunc := Args[0]; 
  NewArr := TValueList.Create(True); 
  NewArr.Retain;
  TempSnapshot := Helper_GetArraySnapshot(TargetObj.ArrayVal, ArrCount);

  if Assigned(CallbackFunc.ClosureEnv) then MiniVM := TVM.Create(CallbackFunc.ClosureEnv)
  else MiniVM := TVM.Create(nil);
  
  LoopChunk := TChunk.Create;
  LoopChunk.AddInstruction(opcCall, 3); 
  LoopChunk.AddInstruction(opcReturn);

  try
    for i := 0 to ArrCount - 1 do
    begin
      ValIndex := TValue.CreateNum(i); 
      try 
        MiniVM.Push(CallbackFunc.Clone);
        MiniVM.Push(TempSnapshot[i].Clone);
        MiniVM.Push(ValIndex.Clone);
        MiniVM.Push(TargetObj.Clone);
        BoolRes := MiniVM.Run(LoopChunk);
      finally 
        ValIndex.Free; 
      end;
      
      try
        if BoolRes.IsTrue then 
        begin
          ClonedVal := TempSnapshot[i].Clone;
          try NewArr.Add(ClonedVal); 
          except ClonedVal.Free; raise; end;
        end;      
      finally 
        BoolRes.Free; 
      end;
    end;
    Result := TValue.CreateArray(NewArr); 
  finally
    LoopChunk.Free;
    MiniVM.Free;
    Helper_FreeArraySnapshot(TempSnapshot); 
    NewArr.Release;
  end;
end;

function BuiltIn_Array_Reduce(TargetObj: TValue; const Args: array of TValue): TValue;
var
  i, ArrCount: Integer; 
  CallbackFunc, Accumulator, IterVal, ValIndex: TValue;
  TempSnapshot: TValueArray;
  MiniVM: TVM;
  LoopChunk: TChunk;
begin
  if (Length(Args) < 1) or (Length(Args) > 2) or (Args[0].DataType <> dtFunction) then 
    errMSG.callerror(137, 'Array.reduce', errMSG.xrow, errMSG.xcol);
    
  CallbackFunc := Args[0];
  TempSnapshot := Helper_GetArraySnapshot(TargetObj.ArrayVal, ArrCount);

  if ArrCount = 0 then 
  begin 
    SetLength(TempSnapshot, 0); 
    if Length(Args) = 2 then Exit(Args[1].Clone) else Exit(TValue.CreateNull); 
  end;

  i := 0;
  if Length(Args) = 2 then Accumulator := Args[1].Clone 
  else 
  begin 
    if Assigned(TempSnapshot[0]) then Accumulator := TempSnapshot[0].Clone
    else Accumulator := TValue.CreateNull; 
    i := 1; 
  end;

  if Assigned(CallbackFunc.ClosureEnv) then MiniVM := TVM.Create(CallbackFunc.ClosureEnv)
  else MiniVM := TVM.Create(nil);
  
  LoopChunk := TChunk.Create;
  LoopChunk.AddInstruction(opcCall, 4); 
  LoopChunk.AddInstruction(opcReturn);

  try
    try
      while i < ArrCount do
      begin
        ValIndex := TValue.CreateNum(i); 
        try
          MiniVM.Push(CallbackFunc.Clone);
          MiniVM.Push(Accumulator.Clone);     
          MiniVM.Push(TempSnapshot[i].Clone); 
          MiniVM.Push(ValIndex.Clone);        
          MiniVM.Push(TargetObj.Clone);       
          IterVal := MiniVM.Run(LoopChunk);
        finally
          ValIndex.Free; 
        end;

        Accumulator.Free; 
        Accumulator := IterVal; 
        Inc(i);
      end;
    except
      Accumulator.Free; 
      raise;
    end;
  finally
    LoopChunk.Free;
    MiniVM.Free;
    Helper_FreeArraySnapshot(TempSnapshot); 
  end;
  Result := Accumulator;
end;

function BuiltIn_String_Upper(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  // Tambahan keamanan parameter
  if Length(Args) <> 0 then errMSG.callerror(144, 'String.upper() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
  Result := TValue.CreateStr(UpperCase(TargetObj.StrVal));
end;

function BuiltIn_String_Lower(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  // Tambahan keamanan parameter
  if Length(Args) <> 0 then errMSG.callerror(144, 'String.lower() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
  Result := TValue.CreateStr(LowerCase(TargetObj.StrVal));
end;

function BuiltIn_String_Trim(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if Length(Args) <> 0 then errMSG.callerror(144, 'String.trim() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
  Result := TValue.CreateStr(Trim(TargetObj.StrVal));
end;

function BuiltIn_String_Replace(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if (Length(Args) <> 2) or (Args[0].DataType <> dtString) or (Args[1].DataType <> dtString) then
  begin
    errMSG.callerror(144, 'String.replace(old, new) butuh 2 argumen string', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull); // DIPERBAIKI: Crash Immunity
  end;
  
  // Proteksi Dasar untuk Replace Built-in
  if (Length(Args[1].StrVal) > Length(Args[0].StrVal)) and 
     (Length(TargetObj.StrVal) * 2 > strMax) then 
  begin
    errMSG.callerror(40, 'String.replace Security Halt: Resiko Memory Overflow!', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
    
  Result := TValue.CreateStr(StringReplace(TargetObj.StrVal, Args[0].StrVal, Args[1].StrVal, [rfReplaceAll]));
end;

function BuiltIn_String_IndexOf(TargetObj: TValue; const Args: array of TValue): TValue;
var PosIdx: Integer;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
  begin
    errMSG.callerror(144, 'String.indexOf(str) butuh 1 argumen string', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull); // DIPERBAIKI
  end;
    
  PosIdx := Pos(Args[0].StrVal, TargetObj.StrVal);
  if PosIdx > 0 then Result := TValue.CreateNum(PosIdx - 1) else Result := TValue.CreateNum(-1);
end;

function BuiltIn_String_Split(TargetObj: TValue; const Args: array of TValue): TValue;
var
  Sep: string; TempList: TStringArray; NewArr: TValueList;
  i, CharLen: Integer;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
  begin
    errMSG.callerror(144, 'String.split(sep) butuh 1 argumen string', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull); // DIPERBAIKI
  end;

  Sep := Args[0].StrVal;
  NewArr := TValueList.Create(True);
  
  try
    if Sep = '' then
    begin
      // KEMBANGKAN: Kapasitas array diatur di awal agar mencegah realokasi RAM saat loop (Sangat Cepat)
      NewArr.Capacity := Length(TargetObj.StrVal);
      i := 1;
      while i <= Length(TargetObj.StrVal) do
      begin
        CharLen := GetUTF8CharLen(TargetObj.StrVal, i);
        NewArr.Add(TValue.CreateStr(Copy(TargetObj.StrVal, i, CharLen)));
        Inc(i, CharLen);
      end;
    end else
    begin
      TempList := TargetObj.StrVal.Split([Sep]);
      NewArr.Capacity := Length(TempList); // Pre-alokasi RAM
      for i := 0 to High(TempList) do NewArr.Add(TValue.CreateStr(TempList[i]));
    end;
  except
    NewArr.Free;
    raise EScriptRuntimeError.Create('VM Memory Error: Gagal mengalokasikan hasil split()');
  end;
  Result := TValue.CreateArray(NewArr);
end;

function BuiltIn_String_StartsWith(TargetObj: TValue; const Args: array of TValue): TValue;
var SearchStr: string;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
    errMSG.callerror(144, 'String.startsWith(str) butuh 1 argumen string', errMSG.xrow, errMSG.xcol);
    
  SearchStr := Args[0].StrVal;
  // Pos() = 1 berarti string ditemukan tepat di karakter pertama
  Result := TValue.CreateBool(Pos(SearchStr, TargetObj.StrVal) = 1);
end;

function BuiltIn_String_EndsWith(TargetObj: TValue; const Args: array of TValue): TValue;
var TargetStr, SearchStr: string; L1, L2: Integer;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
    errMSG.callerror(144, 'String.endsWith(str) butuh 1 argumen string', errMSG.xrow, errMSG.xcol);
    
  TargetStr := TargetObj.StrVal; 
  SearchStr := Args[0].StrVal;
  L1 := Length(TargetStr); 
  L2 := Length(SearchStr);
  
  if L2 > L1 then Result := TValue.CreateBool(False)
  else Result := TValue.CreateBool(Copy(TargetStr, L1 - L2 + 1, L2) = SearchStr);
end;

//===dict
function BuiltIn_Dict_Keys(TargetObj: TValue; const Args: array of TValue): TValue;
var
  TempKeys: TStringArray;
  NewArr: TValueList;
  i: Integer;
begin
  if Length(Args) <> 0 then 
  begin
    errMSG.callerror(144, 'Dict.keys() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  NewArr := TValueList.Create(True);
  try
    TempKeys := TargetObj.DictVal.GetKeys;  // sudah thread-safe
    for i := 0 to High(TempKeys) do
      NewArr.Add(TValue.CreateStr(TempKeys[i]));
  except
    NewArr.Free;
    raise;
  end;
  Result := TValue.CreateArray(NewArr);
end;

function BuiltIn_Dict_Values(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if Length(Args) <> 0 then 
  begin
    errMSG.callerror(144, 'Dict.values() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  // GetValues sudah thread-safe sendiri (acquires FLock internally)
  Result := TValue.CreateArray(TargetObj.DictVal.GetValues);
end;

function BuiltIn_Dict_Omit(TargetObj: TValue; const Args: array of TValue): TValue;
var
  OmitKeys: TStringList;
  SourceKeys: TStringArray;
  NewDict: TDictValue;
  I, J: Integer;
  ShouldOmit: Boolean;
  TmpVal: TValue;
begin
  if Length(Args) <> 1 then
  begin
    errMSG.callerror(144, 'Dict.omit() butuh 1 argumen (array of keys)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  if Args[0].DataType <> dtArray then
  begin
    errMSG.callerror(144, 'Dict.omit() argumen harus array', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  OmitKeys := TStringList.Create;
  try
    Args[0].ArrayVal.FLock.Acquire;
    try
      for I := 0 to Args[0].ArrayVal.Count - 1 do
        if Assigned(Args[0].ArrayVal[I]) and (Args[0].ArrayVal[I].DataType = dtString) then
          OmitKeys.Add(Args[0].ArrayVal[I].StrVal);
    finally
      Args[0].ArrayVal.FLock.Release;
    end;

    NewDict := TDictValue.Create;
    try
      TargetObj.DictVal.FLock.Acquire;
      try
        SourceKeys := TargetObj.DictVal.GetKeys;
      finally
        TargetObj.DictVal.FLock.Release;
      end;

      for I := 0 to High(SourceKeys) do
      begin
        ShouldOmit := False;
        for J := 0 to OmitKeys.Count - 1 do
          if OmitKeys[J] = SourceKeys[I] then
          begin
            ShouldOmit := True;
            Break;
          end;
        if not ShouldOmit then
        begin
          TmpVal := TargetObj.DictVal.GetValue(SourceKeys[I]);
          if Assigned(TmpVal) then
            NewDict.SetValue(SourceKeys[I], TmpVal.Clone);
        end;
      end;

      Result := TValue.CreateDict(NewDict);
    except
      NewDict.Free;
      raise;
    end;
  finally
    OmitKeys.Free;
  end;
end;

function BuiltIn_Dict_Clear(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if Length(Args) <> 0 then 
    errMSG.callerror(144, 'Dict.clear() tidak menerima argumen', errMSG.xrow, errMSG.xcol);
    
  TargetObj.DictVal.FLock.Acquire;
  try
    TargetObj.DictVal.Clear;
  finally
    TargetObj.DictVal.FLock.Release;
  end;
  Result := TValue.CreateNull;
end;

function BuiltIn_Dict_HasKey(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
  begin
    errMSG.callerror(144, 'Dict.hasKey(keyStr) butuh 1 argumen string', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull); 
  end;
  
  // PERBAIKAN: Pengecekan kunci wajib Thread-Safe
  TargetObj.DictVal.FLock.Acquire;
  try
    Result := TValue.CreateBool(TargetObj.DictVal.HasKey(Args[0].StrVal));
  finally
    TargetObj.DictVal.FLock.Release;
  end;
end;

function BuiltIn_Dict_Remove(TargetObj: TValue; const Args: array of TValue): TValue;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
  begin
    errMSG.callerror(144, 'Dict.remove(keyStr) butuh 1 argumen string', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull); 
  end;
  
  // PERBAIKAN: Penghapusan node dictionary mutlak harus dikunci
  TargetObj.DictVal.FLock.Acquire;
  try
    TargetObj.DictVal.Remove(Args[0].StrVal); 
  finally
    TargetObj.DictVal.FLock.Release;
  end;
  
  Result := TValue.CreateNull;
end;

function BuiltIn_Dict_Update(TargetObj: TValue; const Args: array of TValue): TValue;
var 
  SourceDict: TDictValue; 
  Keys: TStringArray; 
  Vals: array of TValue;
  i: Integer; 
  //Val: TValue;
begin
  if (Length(Args) <> 1) or (Args[0].DataType <> dtDict) then
  begin
    errMSG.callerror(144, 'Dict.update(dictionary) butuh 1 argumen dictionary', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull); 
  end;

  SourceDict := Args[0].DictVal;
  
  // PERBAIKAN: Ekstrak key beserta value-nya SECARA BERSAMAAN selama Source dikunci
  SourceDict.FLock.Acquire;
  try 
    Keys := SourceDict.GetKeys;
    SetLength(Vals, Length(Keys));
    for i := 0 to High(Keys) do
    begin
      // ✅ FIX P1.5: GetValueClone — aman
      Vals[i] := SourceDict.GetValueClone(Keys[i]);
    end;
  finally 
    SourceDict.FLock.Release; 
  end;

  // Lakukan penyuntikan nilai batch dengan aman (mengurangi durasi penahanan Lock Target)
  TargetObj.DictVal.FLock.Acquire;
  try
    for i := 0 to High(Keys) do
    begin
      if Assigned(Vals[i]) then 
        TargetObj.DictVal.SetValue(Keys[i], Vals[i]); 
    end;
  finally
    TargetObj.DictVal.FLock.Release;
  end;
  
  SetLength(Keys, 0);
  SetLength(Vals, 0);
  Result := TValue.CreateNull; 
end;
//shortcut end

//shortcut init
procedure InitBuiltInRegistries;
begin
  ArrayMethodsRegistry  := TBuiltInMethodMap.Create;
  StringMethodsRegistry := TBuiltInMethodMap.Create;
  DictMethodsRegistry   := TBuiltInMethodMap.Create;

  // Set agar case-sensitive (pencarian hash map lebih cepat logaritmis)
  ArrayMethodsRegistry.Sorted := True;
  StringMethodsRegistry.Sorted := True;
  DictMethodsRegistry.Sorted := True;

  // Daftarkan Array Methods
  ArrayMethodsRegistry.Add('push', @BuiltIn_Array_Push);
  ArrayMethodsRegistry.Add('pop', @BuiltIn_Array_Pop);
  ArrayMethodsRegistry.Add('sort', @BuiltIn_Array_Sort);
  ArrayMethodsRegistry.Add('clear', @BuiltIn_Array_Clear);
  ArrayMethodsRegistry.Add('reverse', @BuiltIn_Array_Reverse);
  ArrayMethodsRegistry.Add('join', @BuiltIn_Array_Join);
  ArrayMethodsRegistry.Add('indexOf', @BuiltIn_Array_IndexOf);
  ArrayMethodsRegistry.Add('map', @BuiltIn_Array_Map);
  ArrayMethodsRegistry.Add('filter', @BuiltIn_Array_Filter);
  ArrayMethodsRegistry.Add('reduce', @BuiltIn_Array_Reduce);

  // Daftarkan String Methods
  StringMethodsRegistry.Add('upper', @BuiltIn_String_Upper);
  StringMethodsRegistry.Add('lower', @BuiltIn_String_Lower);
  StringMethodsRegistry.Add('trim', @BuiltIn_String_Trim);
  StringMethodsRegistry.Add('replace', @BuiltIn_String_Replace);
  StringMethodsRegistry.Add('indexOf', @BuiltIn_String_IndexOf);
  StringMethodsRegistry.Add('split', @BuiltIn_String_Split);
  StringMethodsRegistry.Add('startsWith', @BuiltIn_String_StartsWith);
  StringMethodsRegistry.Add('endsWith', @BuiltIn_String_EndsWith);

  // Daftarkan Dictionary Methods
  DictMethodsRegistry.Add('keys', @BuiltIn_Dict_Keys);
  DictMethodsRegistry.Add('values', @BuiltIn_Dict_Values);
  DictMethodsRegistry.Add('clear', @BuiltIn_Dict_Clear);
  DictMethodsRegistry.Add('hasKey', @BuiltIn_Dict_HasKey);
  DictMethodsRegistry.Add('remove', @BuiltIn_Dict_Remove);
  DictMethodsRegistry.Add('update', @BuiltIn_Dict_Update);
  DictMethodsRegistry.Add('omit', @BuiltIn_Dict_Omit);

end;
//shortcut init end

procedure PascakLexerError(AId: Integer; const AMessage: string; ALine, ACol: Integer);
begin
  if Assigned(errMSG) then
    errMSG.callERROR(AId, AMessage, ALine, ACol)
  else
    raise Exception.Create(AMessage);
end;

constructor TParser.Create(ALexer: TLexer); 
begin 
    FLexer := ALexer; 
    FParseDepth := 0; // Inisialisasi awal
    FCurrToken := FLexer.GetNextToken; 
end;

function TParser.OptimizeBinaryOp(L: TNode; Op: TOpKind; R: TNode): TNode;
var
  LVal, RVal, ResVal: TValue;
  TotalLen: Int64;
begin
  if (L is TLiteralNode) and (R is TLiteralNode) then
  begin
    LVal := TLiteralNode(L).Val;
    RVal := TLiteralNode(R).Val;
    ResVal := nil;

    if (LVal.DataType = dtNumeric) and (RVal.DataType = dtNumeric) then
    begin
      try
        case Op of
          opAdd:      ResVal := TValue.CreateNum(SafeNumericMath('+', LVal.NumVal, RVal.NumVal));
          opSub:      ResVal := TValue.CreateNum(SafeNumericMath('-', LVal.NumVal, RVal.NumVal));
          opMul:      ResVal := TValue.CreateNum(SafeNumericMath('*', LVal.NumVal, RVal.NumVal));
          opDiv:      ResVal := TValue.CreateNum(SafeNumericMath('/', LVal.NumVal, RVal.NumVal));
          opMod:      ResVal := TValue.CreateNum(SafeNumericMath('%', LVal.NumVal, RVal.NumVal));
          opEq:       ResVal := TValue.CreateBool(SameValue(LVal.NumVal, RVal.NumVal, 1E-12));
          opNotEq:    ResVal := TValue.CreateBool(not SameValue(LVal.NumVal, RVal.NumVal, 1E-12));
          opLess:     ResVal := TValue.CreateBool(LVal.NumVal < RVal.NumVal);
          opGreater:  ResVal := TValue.CreateBool(LVal.NumVal > RVal.NumVal);
          opLessEq:   ResVal := TValue.CreateBool(LVal.NumVal <= RVal.NumVal);
          opGreaterEq:ResVal := TValue.CreateBool(LVal.NumVal >= RVal.NumVal);
        end;
      except
        // Jika pembagian nol memicu callerror, tangkap agar Node tidak dioptimasi dan dieksekusi VM
        ResVal := nil; 
      end;
    end else 
    if (LVal.DataType = dtString) and (RVal.DataType = dtString) then
    begin
      if Op = opAdd then
      begin
        TotalLen := Int64(Length(LVal.StrVal)) + Int64(Length(RVal.StrVal));
        if TotalLen > strMax then
          errMSG.callerror(40, 'TParser.OptimizeBinaryOp: Overflow Penggabungan Konstanta', L.Line, L.Col)
        else
          ResVal := TValue.CreateStr(LVal.StrVal + RVal.StrVal);
      end
      else if Op = opEq then
        ResVal := TValue.CreateBool(LVal.StrVal = RVal.StrVal)
      else if Op = opNotEq then
        ResVal := TValue.CreateBool(LVal.StrVal <> RVal.StrVal);
    end;

    if Assigned(ResVal) then
    begin
      Result := TLiteralNode.Create(ResVal);
      Result.Line := L.Line;
      Result.Col := L.Col;
      L.Free; 
      R.Free;
      Exit;
    end;
  end;

  Result := TBinaryOpNode.Create(L, Op, R);
  if Assigned(L) then 
  begin
    Result.Line := L.Line;
    Result.Col := L.Col;
  end;  
end;

function TParser.OptimizeUnaryOp(AOp: string; AExpr: TNode): TNode;
var
  ExprVal, ResVal: TValue;
begin
  if AExpr is TLiteralNode then
  begin
    ExprVal := TLiteralNode(AExpr).Val;
    ResVal := nil;
    
    try
      if (AOp = 'not') or (AOp = '!') then
        ResVal := TValue.CreateBool(not ExprVal.IsTrue)
      else if (AOp = '-') and (ExprVal.DataType = dtNumeric) then
        ResVal := TValue.CreateNum(-ExprVal.NumVal)
      else if (AOp = '+') and (ExprVal.DataType = dtNumeric) then
        ResVal := TValue.CreateNum(ExprVal.NumVal);
    except
      ResVal := nil;
    end;
    
    if Assigned(ResVal) then
    begin
      Result := TLiteralNode.Create(ResVal);
      Result.Line := AExpr.Line;
      Result.Col := AExpr.Col;
      AExpr.Free;
      Exit;
    end;
  end;
  
  Result := TUnaryOpNode.Create(AOp, AExpr);
  if Assigned(AExpr) then
  begin
    Result.Line := AExpr.Line;
    Result.Col := AExpr.Col;
  end;  
end;

function TParser.ParseCase: TNode;
var
  Node: TCaseNode;
  Branch: TCaseBranch;
  TargetNode: TNode;
  BranchCount, BranchCap, i: Integer;
begin
  Eat(ttCase);
  TargetNode := ParseExpression;
  
  try
    Eat(ttOf);
    Node := TCaseNode.Create(TargetNode);
  except
    TargetNode.Free;
    raise;
  end;
  
  BranchCount := 0;
  try 
    BranchCap := 4; 
    SetLength(Node.Branches, BranchCap);
    for i := 0 to BranchCap - 1 do 
    begin
      Node.Branches[i].MatchExpr := nil;
      Node.Branches[i].Body := nil;
    end;

    while (FCurrToken.Typ <> ttEnd) and (FCurrToken.Typ <> ttElse) and (FCurrToken.Typ <> ttEOF) do
    begin
      if BranchCount >= BranchCap then
      begin
        BranchCap := BranchCap * 2;
        SetLength(Node.Branches, BranchCap);
        for i := BranchCount to BranchCap - 1 do 
        begin
          Node.Branches[i].MatchExpr := nil;
          Node.Branches[i].Body := nil;
        end;
      end;

      Branch.MatchExpr := ParseExpression;
      try
        Eat(ttColon); 
        Branch.Body := ParseStatement; 
      except
        Branch.MatchExpr.Free;
        raise; 
      end;
      
      Node.Branches[BranchCount] := Branch;
      Inc(BranchCount);
    end;
    
    // Parsing Else opsional
    if FCurrToken.Typ = ttElse then
    begin
      Eat(ttElse);
      Eat(ttColon);
      Node.ElseBranch := ParseStatement;
    end;
    
    Eat(ttEnd);
    SetLength(Node.Branches, BranchCount); // Menyesuaikan batas akhir memori dinamis
    Result := Node;
    
  except
    // Bersihkan Tree yang mengambang jika Parser Crash
    Node.Free; 
    raise;
  end;
end;

procedure TParser.Eat(ATyp: TTokenType);
var
  Hint: string;
begin
  errMSG.xcol := FCurrToken.Col;
  errMSG.xrow := FCurrToken.line;
  
  if FCurrToken.Typ = ATyp then
    FCurrToken := FLexer.GetNextToken
  else 
  begin
    // ✅ Hint kontekstual: deteksi compound-assignment yang muncul
    // di dalam konteks ekspresi (biasanya karena user menulis
    // `lambda : x += 1` yang tidak valid sebagai ekspresi).
    Hint := '';
    case FCurrToken.Typ of
      ttPlusAssign, ttMinusAssign, ttMulAssign, 
      ttDivAssign, ttModAssign:
        Hint := '  Hint: operator `' + FCurrToken.Str + 
                '` hanya valid sebagai statement, bukan ekspresi. ' +
                'Gunakan `lambda : begin x += 1; end` atau ' +
                'deklarasikan fungsi bernama dengan `function ... begin ... end`.';
      ttAssign:
        Hint := '  Hint: `=` adalah assignment, bukan operator ekspresi. ' +
                'Gunakan `==` untuk perbandingan.';
      ttSemiColon:
        Hint := '  Hint: statement tidak lengkap sebelum `;`.';
    end;
    
    errMSG.callerror(25, 
      'Expected token tapi mendapat [' + FCurrToken.Str + ']' + Hint, 
      FCurrToken.Line, FCurrToken.Col);
    raise Exception.Create('Syntax Error pada baris ' + IntToStr(FCurrToken.Line)); 
  end;
end;

function TParser.ParseFactor: TNode;
var 
  LHS: TNode; 
  Obj, Mem: string; 
  Arr: TArrayLiteralNode;
  CallNode: TFunctionCallNode;
  UnaryOpStr: string;
  MethodCall: TMethodCallNode;
  DictNode: TDictLiteralNode;
  KeyStr: string;
  FuncNode: TFunctionNode;
  BlockNode: TBlockNode;
  NStart, NEnd, NStep: TNode;
  FirstExpr, ColExpr, CondExpr: TNode; 
  IterVar: string;
  Idx: TNode;
  StartLine, StartCol: Integer;
begin
  LHS := nil; Arr := nil; CallNode := nil; MethodCall := nil;
  DictNode := nil; FuncNode := nil; BlockNode := nil;
  NStart := nil; NEnd := nil; NStep := nil;
  FirstExpr := nil; ColExpr := nil; CondExpr := nil;

  StartLine := FCurrToken.Line; // <-- TAMBAHAN 2: Kunci koordinat awal
  StartCol  := FCurrToken.Col;  // <-- TAMBAHAN 3: Kunci koordinat awal
  
  try
    // --- FASE 1: EVALUASI BASE LHS (Left-Hand Side) ---
    if FCurrToken.Typ in [ttMinus, ttPlus, ttNot, ttSpread] then 
    begin
      UnaryOpStr := FCurrToken.Str;
      Eat(FCurrToken.Typ); 
      LHS := OptimizeUnaryOp(UnaryOpStr, Self.ParseFactor()); 
    end else
    
    if FCurrToken.Typ = ttImport then 
    begin
      Eat(ttImport);
      Eat(ttLParen);
      LHS := TImportExprNode.Create(ParseExpression); // Parsing path string di dalamnya
      Eat(ttRParen);
    end else
    
    if FCurrToken.Typ = ttLParen then 
    begin
      Eat(ttLParen); 
      LHS := ParseExpression; 
      Eat(ttRParen); 
    end else
    
    if FCurrToken.Typ = ttLBrace then 
    begin
      Eat(ttLBrace);
      DictNode := TDictLiteralNode.Create;
      try 
        if FCurrToken.Typ <> ttRBrace then 
        begin
          if not (FCurrToken.Typ in [ttStr, ttId]) then 
          begin
            errMSG.callerror(25, 'TParser.ParseFactor: Kunci Dictionary tidak valid', FCurrToken.Line, FCurrToken.Col);
            raise Exception.Create('Invalid Dictionary Key'); // <-- FIX: Putuskan eksekusi agar AST tidak korup
          end;
          
          KeyStr := FCurrToken.Str;
          Eat(FCurrToken.Typ);
          Eat(ttColon);
          DictNode.AddPair(KeyStr, ParseExpression); 
          
          while FCurrToken.Typ = ttComma do 
          begin
            Eat(ttComma);
            if FCurrToken.Typ = ttRBrace then Break; 

            if not (FCurrToken.Typ in [ttStr, ttId]) then 
            begin
              errMSG.callerror(25, 'TParser.ParseFactor: Kunci Dictionary tidak valid', FCurrToken.Line, FCurrToken.Col);
              raise Exception.Create('Invalid Dictionary Key'); // <-- FIX: Proteksi yang sama pada iterasi lanjutan
            end;
            
            KeyStr := FCurrToken.Str;
            Eat(FCurrToken.Typ);
            Eat(ttColon);
            DictNode.AddPair(KeyStr, ParseExpression);
          end;
        end;
        Eat(ttRBrace);
        LHS := DictNode;
      except
        DictNode.Free; 
        raise;
      end;
    end else  
    
    if FCurrToken.Typ = ttLBracket then 
    begin
      Eat(ttLBracket); 
      if FCurrToken.Typ = ttRBracket then 
      begin 
        LHS := TArrayLiteralNode.Create;
        Eat(ttRBracket);
      end else 
      begin
        FirstExpr := ParseExpression;
        
        if FCurrToken.Typ = ttFor then
        begin
          Eat(ttFor);
          ColExpr := nil;
          CondExpr := nil;
          
          try
            IterVar := FCurrToken.Str;
            Eat(ttId);
            Eat(ttIn);
            
            ColExpr := ParseExpression;
            if FCurrToken.Typ = ttIf then
            begin
              Eat(ttIf);
              CondExpr := ParseExpression;
            end;
            Eat(ttRBracket);
            LHS := TListComprehensionNode.Create(FirstExpr, IterVar, ColExpr, CondExpr);
          except
            // Bebaskan seluruh node yang menggantung jika gagal di titik manapun
            FirstExpr.Free;
            if Assigned(ColExpr) then ColExpr.Free;
            if Assigned(CondExpr) then CondExpr.Free;
            raise;
          end;
        end else 
        begin
          Arr := TArrayLiteralNode.Create;
          try 
            Arr.AddElement(FirstExpr); 
    
            while FCurrToken.Typ = ttComma do 
            begin 
               Eat(ttComma); 
               if FCurrToken.Typ = ttRBracket then Break; 
               Arr.AddElement(ParseExpression); // Parser akan otomatis mengurus ttSpread!
            end; 
            Eat(ttRBracket); 
            LHS := Arr;
          except
            Arr.Free; 
            raise;
          end;
        end;
      end;
    end else
    
    if FCurrToken.Typ = ttYield then 
    begin
      Eat(ttYield);
      LHS := TYieldNode.Create(ParseExpression); // Tangkap ekspresi untuk di-yield
    end else
    
    if FCurrToken.Typ = ttNum then 
    begin 
      LHS := TLiteralNode.Create(TValue.CreateNum(FCurrToken.Num)); 
      Eat(ttNum); 
    end else
    if FCurrToken.Typ = ttStr then 
    begin 
      LHS := TLiteralNode.Create(TValue.CreateStr(FCurrToken.Str)); 
      Eat(ttStr);
    end else
    if FCurrToken.Typ = ttFString then 
    begin 
      LHS := ParseFStringContent(FCurrToken.Str); 
      Eat(ttFString);
    end else  
    if FCurrToken.Typ = ttTrue then 
    begin
      LHS := TLiteralNode.Create(TValue.CreateBool(True));
      Eat(ttTrue);
    end else
    if FCurrToken.Typ = ttFalse then 
    begin
      LHS := TLiteralNode.Create(TValue.CreateBool(False));
      Eat(ttFalse);
    end else
    if FCurrToken.Typ = ttNull then 
    begin
      LHS := TLiteralNode.Create(TValue.CreateNull);
      Eat(ttNull);
    end else
    
    if FCurrToken.Typ = ttLambda then 
    begin
      Eat(ttLambda);
      FuncNode := TFunctionNode.Create;
      try
        FuncNode.Name := ''; 
      
        // ── Parse parameter list (opsional) ──
        if FCurrToken.Typ <> ttColon then 
        begin
          SetLength(FuncNode.Params, 1);
          FuncNode.Params[0].Name := FCurrToken.Str;
          FuncNode.Params[0].DefaultExpr := nil;
          Eat(ttId);
          
          while FCurrToken.Typ = ttComma do 
          begin
            Eat(ttComma);
            SetLength(FuncNode.Params, Length(FuncNode.Params) + 1);
            FuncNode.Params[High(FuncNode.Params)].Name := FCurrToken.Str;
            FuncNode.Params[High(FuncNode.Params)].DefaultExpr := nil;
            Eat(ttId);
          end;
        end;
      
        Eat(ttColon);
        
        // ✅ TAHAP B — B-3: Deteksi body block vs body ekspresi
        if FCurrToken.Typ = ttBegin then
        begin
          // Lambda dengan block body: `lambda : begin stmt; stmt; end`
          FuncNode.Body := Self.ParseStatement;
          if not (FuncNode.Body is TBlockNode) then
            errMSG.callerror(27, 
              'TParser.ParseFactor: body lambda begin..end harus blok',
              FCurrToken.Line, FCurrToken.Col);
        end
        else
        begin
          // Lambda ekspresi: `lambda : expr` (otomatis di-wrap Return)
          BlockNode := TBlockNode.Create;
          try 
            BlockNode.Statements.Add(TReturnNode.Create(ParseExpression));
            FuncNode.Body := BlockNode;
          except
            BlockNode.Free;
            raise;
          end;
        end;
        
        LHS := FuncNode;
      except
        FuncNode.Free;
        raise;
      end;
    end else

    if FCurrToken.Typ = ttId then 
    begin
      Obj := FCurrToken.Str; 
      Eat(ttId);
      LHS := TVariableNode.Create(Obj); // Jadikan node baca variabel biasa dahulu
    end else
    
    if FCurrToken.Typ = ttNew then 
    begin
      Eat(ttNew);
      Obj := FCurrToken.Str; 
      Eat(ttId);
      
      // Pindahkan pembuatan objek ke atas agar bisa menerima argumen
      LHS := TNewNode.Create(Obj); 
    
      if FCurrToken.Typ = ttLParen then 
      begin
        Eat(ttLParen); 
        if FCurrToken.Typ <> ttRParen then 
        begin
          TNewNode(LHS).Args.Add(ParseExpression);
          while FCurrToken.Typ = ttComma do 
          begin
            Eat(ttComma);
            TNewNode(LHS).Args.Add(ParseExpression);
          end;
        end;
        Eat(ttRParen);
      end;  
    end else
      errMSG.callerror(68,'TParser.ParseFactor;'+FCurrToken.Str,FCurrToken.Line, FCurrToken.Col); 
  
    // --- FASE 2: POSTFIX CHAINING (Berlaku untuk semua tipe LHS) ---
    while FCurrToken.Typ in [ttDot, ttOptionalDot, ttLBracket, ttLParen] do
    begin
      if FCurrToken.Typ = ttLParen then 
      begin
        Eat(ttLParen);
        CallNode := TFunctionCallNode.Create(LHS); 
        LHS := nil; // : Serahkan kepemilikan untuk mencegah Double-Free
        try
          if FCurrToken.Typ <> ttRParen then 
          begin
            CallNode.Args.Add(ParseExpression);
            while FCurrToken.Typ = ttComma do 
            begin 
              Eat(ttComma); 
              CallNode.Args.Add(ParseExpression); 
            end;
          end;
          Eat(ttRParen);
          LHS := CallNode; // Tarik kembali jika sukses
        except
          CallNode.Free;
          raise;
        end;
      end else
     
      if FCurrToken.Typ = ttDot then 
      begin
        Eat(ttDot); 
        Mem := FCurrToken.Str; 
        Eat(ttId); 
        
        if FCurrToken.Typ = ttLParen then 
        begin
          Eat(ttLParen);
          MethodCall := TMethodCallNode.Create(LHS, Mem);
          LHS := nil; // PERBAIKAN 4: Putuskan LHS SEKARANG secara konsisten, sama seperti TFunctionCallNode
          try 
            if FCurrToken.Typ <> ttRParen then 
            begin
              MethodCall.Args.Add(ParseExpression);
              while FCurrToken.Typ = ttComma do 
              begin 
                Eat(ttComma); 
                MethodCall.Args.Add(ParseExpression); 
              end;
            end;
            Eat(ttRParen);
            LHS := MethodCall; 
          except
            MethodCall.Free; // Karena LHS sudah menjadi milik MethodCall, ini aman 100%
            raise;
          end;
        end else 
        begin
          LHS := TMemberAccessNode.Create(LHS, Mem); 
        end;
      end else

      if FCurrToken.Typ = ttOptionalDot then
      begin
        Eat(ttOptionalDot);
        { v1.10.2: obj?.[idx] optional array access }
        if FCurrToken.Typ = ttLBracket then
        begin
          Eat(ttLBracket);
          Idx := ParseExpression;
          try
            Eat(ttRBracket);
            LHS := TArrayAccessNode.Create(LHS, Idx, True);
          except
            Idx.Free;
            raise;
          end;
        end else begin

        Mem := FCurrToken.Str;
        Eat(ttId);
        // v1.2.7: obj?.method(args) - method call with optional chain
        if FCurrToken.Typ = ttLParen then
        begin
          Eat(ttLParen);
          MethodCall := TMethodCallNode.Create(LHS, Mem, True);
          try
            if FCurrToken.Typ <> ttRParen then
            begin
              MethodCall.Args.Add(ParseExpression);
              while FCurrToken.Typ = ttComma do
              begin
                Eat(ttComma);
                MethodCall.Args.Add(ParseExpression);
              end;
            end;
            Eat(ttRParen);
            LHS := MethodCall;
          except
            MethodCall.Free;
            raise;
          end;
        end else
          LHS := TMemberAccessNode.Create(LHS, Mem, True);
        end;
      end else

      if FCurrToken.Typ = ttLBracket then 
      begin 
        Eat(ttLBracket); 
        NStart := nil; NEnd := nil; NStep := nil;
        try
          if FCurrToken.Typ <> ttColon then
            NStart := ParseExpression;
            
          if FCurrToken.Typ = ttColon then
          begin
            Eat(ttColon);
            if (FCurrToken.Typ <> ttRBracket) and (FCurrToken.Typ <> ttColon) then
              NEnd := ParseExpression;
              
            if FCurrToken.Typ = ttColon then
            begin
              Eat(ttColon);
              if FCurrToken.Typ <> ttRBracket then
                NStep := ParseExpression;
            end;
            
            LHS := TArraySliceNode.Create(LHS, NStart, NEnd, NStep);
            // FIX: Putuskan pointer referensi setelah kepemilikan pindah ke LHS
            NStart := nil; 
            NEnd := nil; 
            NStep := nil;
          end else 
          begin
            LHS := TArrayAccessNode.Create(LHS, NStart);
            // FIX: Putuskan pointer
            NStart := nil;
          end;
          Eat(ttRBracket);
        except
          // Aman dari Double-Free karena pointer sudah di-nil jika sukses terpasang
          if Assigned(NStart) then NStart.Free;
          if Assigned(NEnd) then NEnd.Free;
          if Assigned(NStep) then NStep.Free;
          raise;
        end;
      end;
    end;
   
  except
    // Benteng Terakhir: Hancurkan LHS jika ada exception yang tidak tertangkap oleh wrapper
    if Assigned(LHS) then LHS.Free;
    raise;
  end;
  
  if Assigned(LHS) and (LHS.Line = 0) then
  begin
    LHS.Line := StartLine;
    LHS.Col  := StartCol;
  end;  
  Result := LHS;
end;

function TParser.ParseTerm: TNode; 
var 
  N, RightNode: TNode; 
  OpK: TOpKind; 
begin 
  N := ParseFactor; 
  try
    while FCurrToken.Typ in [ttMul, ttDiv, ttMod] do 
    begin 
      if FCurrToken.Typ = ttMul then OpK := opMul else
      if FCurrToken.Typ = ttDiv then OpK := opDiv else
      OpK := opMod;
      
      Eat(FCurrToken.Typ); 
      RightNode := ParseFactor;
      try
        N := OptimizeBinaryOp(N, OpK, RightNode);
      except
        RightNode.Free; // <-- CEGAH LEAK JIKA OPTIMASI GAGAL
        raise;
      end;
    end; 
    Result := N; 
  except
    if Assigned(N) then N.Free;
    raise;
  end;
end;

function TParser.ParseMathExpr: TNode; 
var 
  N, RightNode: TNode; 
  OpK: TOpKind; 
begin 
  N := ParseTerm; 
  try
    while FCurrToken.Typ in [ttPlus, ttMinus] do 
    begin 
      if FCurrToken.Typ = ttPlus then OpK := opAdd else OpK := opSub;
      Eat(FCurrToken.Typ); 
      
      RightNode := ParseTerm; 
      try
        N := OptimizeBinaryOp(N, OpK, RightNode);
      except
        RightNode.Free; // <-- CEGAH LEAK
        raise;
      end;
    end; 
    Result := N; 
  except
    if Assigned(N) then N.Free; 
    raise;
  end;
end;

function TParser.ParseComparison: TNode; 
var N, RightNode: TNode; OpK: TOpKind;
begin 
  N := ParseMathExpr; 
  try
    if FCurrToken.Typ in [ttEqual, ttLess, ttGreater, ttLessEqual, ttGreaterEqual, ttNotEqual, ttIn] then 
    begin 
      case FCurrToken.Typ of
        ttEqual:        OpK := opEq;
        ttNotEqual:     OpK := opNotEq;
        ttLess:         OpK := opLess;
        ttGreater:      OpK := opGreater;
        ttLessEqual:    OpK := opLessEq;
        ttGreaterEqual: OpK := opGreaterEq;
        ttIn:           OpK := opIn;
      end;

      Eat(FCurrToken.Typ); 
      RightNode := ParseMathExpr;
      try
        N := OptimizeBinaryOp(N, OpK, RightNode); 
      except
        RightNode.Free;
        raise;
      end;
    end; 
    Result := N; 
  except
    if Assigned(N) then N.Free; 
    raise;
  end;
end;

// Prioritas AND dipisah dari OR (AND dievaluasi lebih dulu)
function TParser.ParseLogicalAnd: TNode; 
var N, RightNode: TNode; 
begin
  N := ParseComparison; 
  try
    while FCurrToken.Typ = ttAnd do
    begin
      Eat(ttAnd);
      RightNode := ParseComparison;
      try
        N := OptimizeBinaryOp(N, opAnd, RightNode); 
      except
        RightNode.Free;
        raise;
      end;
    end;
    Result := N;
  except
    if Assigned(N) then N.Free;
    raise;
  end;
end;

function TParser.ParseNullCoalesce: TNode;
var
  N, RightNode: TNode;
begin
  N := ParseLogicalAnd;
  try
    while FCurrToken.Typ = ttNullCoalesce do
    begin
      Eat(ttNullCoalesce);
      RightNode := ParseLogicalAnd;
      try
        N := TBinaryOpNode.Create(N, opNullCoalesce, RightNode);
      except
        RightNode.Free;
        raise;
      end;
    end;
    Result := N;
  except
    if Assigned(N) then N.Free;
    raise;
  end;
end;

function TParser.ParseLogicalOr: TNode;
var N, RightNode: TNode; 
begin
  N := ParseNullCoalesce; 
  try
    while FCurrToken.Typ = ttOr do
    begin
      Eat(ttOr);
      RightNode := ParseLogicalAnd;
      try
        N := OptimizeBinaryOp(N, opOr, RightNode); 
      except
        RightNode.Free;
        raise;
      end;
    end;
    Result := N;
  except
    if Assigned(N) then N.Free;
    raise;
  end;
end;

function TParser.ParseExpression: TNode; 
begin 
    Inc(FParseDepth);
    try
      if FParseDepth > 500 then 
      begin
          errMSG.callerror(41, 'Stack Overflow: Ekspresi terlalu dalam', FCurrToken.Line, FCurrToken.Col);
          // KEMBALIKAN NO-OP UNTUK MENCEGAH ACCESS VIOLATION DI NODE PARENT
          Result := TNoOpNode.Create;
          Exit;
      end;
      
      Result := ParseTernary; 
    finally
      Dec(FParseDepth); 
    end;
end;

function TParser.ParseIf: TNode; 
var 
  Cond, ThenBr, ElseBr: TNode; 
  CondVal: TValue;
  IsTruthy: Boolean; // <-- PERBAIKAN: Variabel evaluasi Truthy
begin 
  Eat(ttIf); 
  Cond := ParseExpression; 
  ThenBr := nil; // Inisialisasi wajib untuk keamanan pointer
  ElseBr := nil;
  
  try
    Eat(ttThen); 
    ThenBr := ParseStatement; 
    
    // Mengizinkan titik koma secara opsional sebelum blok Else 
    if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);

    if FCurrToken.Typ = ttElse then 
    begin 
      Eat(ttElse); 
      ElseBr := ParseStatement; 
    end; 
  except
    // Bersihkan seluruh cabang yang sudah telanjur terbuat sebelum error
    Cond.Free;
    if Assigned(ThenBr) then ThenBr.Free;
    if Assigned(ElseBr) then ElseBr.Free;
    raise;
  end;

  // --- PERBAIKAN LOGIKA: DEAD CODE ELIMINATION DENGAN TRUTHY EVAL ---
  if Cond is TLiteralNode then
  begin
    CondVal := TLiteralNode(Cond).Val;
    IsTruthy := False;
    
    // Evaluasi Dinamis Universal
    case CondVal.DataType of
      dtBoolean: IsTruthy := CondVal.BoolVal;
      dtNumeric: IsTruthy := not SameValue(CondVal.NumVal, 0.0, 1E-12);
      dtString:  IsTruthy := (Length(CondVal.StrVal) > 0);
      dtNull:    IsTruthy := False;
    end;

    if IsTruthy then
    begin
      if Assigned(ElseBr) then ElseBr.Free;
      Cond.Free;
      
      if Assigned(ThenBr) then Result := ThenBr 
      else Result := TNoOpNode.Create; 
      Exit;
    end else
    begin
      if Assigned(ThenBr) then ThenBr.Free;
      Cond.Free;
      
      if Assigned(ElseBr) then Result := ElseBr 
      else Result := TNoOpNode.Create;
      Exit;
    end;
  end;

  Result := TIfNode.Create(Cond, ThenBr, ElseBr); 
end;

function TParser.ParseWhile: TNode; 
var 
  Cond, Body: TNode; 
  CondVal: TValue;
  IsTruthy: Boolean; // <-- PERBAIKAN: Variabel evaluasi Truthy
begin 
  Eat(ttWhile); 
  Cond := ParseExpression; 
  
  try
    Eat(ttDo); 
    Body := ParseStatement; 
  except
    Cond.Free; // Node kondisi harus dibebaskan jika parser tersedak di token Body.
    raise;
  end;
  
  // --- PERBAIKAN LOGIKA: DEAD CODE ELIMINATION DENGAN TRUTHY EVAL ---
  if Cond is TLiteralNode then
  begin
    CondVal := TLiteralNode(Cond).Val;
    IsTruthy := False;
    
    // Evaluasi Dinamis Universal
    case CondVal.DataType of
      dtBoolean: IsTruthy := CondVal.BoolVal;
      dtNumeric: IsTruthy := not SameValue(CondVal.NumVal, 0.0, 1E-12);
      dtString:  IsTruthy := (Length(CondVal.StrVal) > 0);
      dtNull:    IsTruthy := False;
    end;
    
    if not IsTruthy then
    begin
      Cond.Free;
      Body.Free;
      Result := TNoOpNode.Create; 
      Exit;
    end;
  end;

  Result := TWhileNode.Create(Cond, Body); 
end;

function TParser.ParseFunctionDecl(IsStructMethod: Boolean = False): TFunctionNode; 
var 
  Func: TFunctionNode;
  FuncBodyBlock: TBlockNode;
  ParamCount, ParamCap: Integer;
  Prelude: TObjectList;
  RestPath, RestPrefix, RestLeaf, RestSib: string;
  RestTarget: TNode;
  OmitCall: TMethodCallNode;
  KeysArr: TArrayLiteralNode;
  InnerK: Integer;
  IsPatObj: Boolean;
  SynthName, Seg, RemPath: string;
  PatNames, PatLeafs, PatRest: TStringList;
  PatDefaults: TList;
  DotPos, OutK: Integer;
  Cur, ExtractNode: TNode;
  VarNode: TVarDeclNode;
  
  procedure AddParam;
  begin
    if ParamCount >= ParamCap then
    begin
      ParamCap := ParamCap * 2;
      SetLength(Func.Params, ParamCap);
    end;
    
    { v1.6.0: function param destructure }
    if FCurrToken.Typ in [ttLBrace, ttLBracket] then
    begin
      IsPatObj := (FCurrToken.Typ = ttLBrace);
      Eat(FCurrToken.Typ);
      SynthName := '__fp_' + IntToStr(ParamCount);
      PatNames := TStringList.Create;
      PatLeafs := TStringList.Create;
      PatRest := TStringList.Create;
      PatDefaults := TList.Create;
      try
        ParsePattern('', IsPatObj, PatNames, PatLeafs, PatRest, PatDefaults);
        if IsPatObj then Eat(ttRBrace) else Eat(ttRBracket);
        OutK := 0;
        while OutK <= PatLeafs.Count - 1 do
        begin
          if PatRest[OutK] = 'R' then
          begin
            { v1.6.1: rest in param - reuse v1.2.6 rest-in-nested approach }
            RestPath := PatNames[OutK];
            DotPos := 0;
            InnerK := Length(RestPath);
            while InnerK >= 1 do
            begin
              if RestPath[InnerK] = '.' then
              begin
                DotPos := InnerK;
                Break;
              end;
              Dec(InnerK);
            end;
            if DotPos > 0 then
            begin
              RestPrefix := Copy(RestPath, 1, DotPos - 1);
              RestLeaf := Copy(RestPath, DotPos + 1, Length(RestPath) - DotPos);
            end else
            begin
              RestPrefix := '';
              RestLeaf := RestPath;
            end;
            RestTarget := TVariableNode.Create(SynthName);
            if RestPrefix <> '' then
            begin
              RemPath := RestPrefix;
              while RemPath <> '' do
              begin
                DotPos := Pos('.', RemPath);
                if DotPos > 0 then
                begin
                  Seg := Copy(RemPath, 1, DotPos - 1);
                  RemPath := Copy(RemPath, DotPos + 1, Length(RemPath));
                end else
                begin
                  Seg := RemPath;
                  RemPath := '';
                end;
                if (Seg <> '') and (Seg[1] in ['0'..'9']) then
                  RestTarget := TArrayAccessNode.Create(RestTarget,
                    TLiteralNode.Create(TValue.CreateNum(StrToInt(Seg))))
                else
                  RestTarget := TMemberAccessNode.Create(RestTarget, Seg);
              end;
            end;
            if (RestLeaf <> '') and (RestLeaf[1] in ['0'..'9']) then
              ExtractNode := TArraySliceNode.Create(RestTarget,
                TLiteralNode.Create(TValue.CreateNum(StrToInt(RestLeaf))),
                nil, nil)
            else
            begin
              KeysArr := TArrayLiteralNode.Create;
              InnerK := 0;
              while InnerK < OutK do
              begin
                if PatRest[InnerK] <> 'R' then
                begin
                  RestSib := PatNames[InnerK];
                  if RestPrefix = '' then
                  begin
                    DotPos := Pos('.', RestSib);
                    if DotPos > 0 then RestSib := Copy(RestSib, 1, DotPos - 1);
                    KeysArr.AddElement(TLiteralNode.Create(TValue.CreateStr(RestSib)));
                  end else if Copy(RestSib, 1, Length(RestPrefix) + 1) = RestPrefix + '.' then
                  begin
                    RestSib := Copy(RestSib, Length(RestPrefix) + 2, Length(RestSib));
                    if (RestSib <> '') and (Pos('.', RestSib) = 0) then
                      KeysArr.AddElement(TLiteralNode.Create(TValue.CreateStr(RestSib)));
                  end;
                end;
                Inc(InnerK);
              end;
              OmitCall := TMethodCallNode.Create(RestTarget, 'omit');
              OmitCall.Args.Add(KeysArr);
              ExtractNode := OmitCall;
            end;
          end else
          begin
            Cur := TVariableNode.Create(SynthName);
            RemPath := PatNames[OutK];
            while RemPath <> '' do
            begin
              DotPos := Pos('.', RemPath);
              if DotPos > 0 then
              begin
                Seg := Copy(RemPath, 1, DotPos - 1);
                RemPath := Copy(RemPath, DotPos + 1, Length(RemPath));
              end else
              begin
                Seg := RemPath;
                RemPath := '';
              end;
              if (Seg <> '') and (Seg[1] in ['0'..'9']) then
                Cur := TArrayAccessNode.Create(Cur,
                  TLiteralNode.Create(TValue.CreateNum(StrToInt(Seg))))
              else
                Cur := TMemberAccessNode.Create(Cur, Seg);
            end;
            ExtractNode := Cur;
            if PatDefaults[OutK] <> nil then
              ExtractNode := TBinaryOpNode.Create(ExtractNode, opNullCoalesce,
                TNode(PatDefaults[OutK]));
          end;
          VarNode := TVarDeclNode.Create(PatLeafs[OutK], ExtractNode, False);
          Prelude.Add(VarNode);
          Inc(OutK);
        end;
        Func.Params[ParamCount].Name := SynthName;
        Func.Params[ParamCount].DefaultExpr := nil;
        Inc(ParamCount);
      finally
        PatNames.Free;
        PatLeafs.Free;
        PatRest.Free;
        PatDefaults.Free;
      end;
      Exit;
    end;

    Func.Params[ParamCount].Name := FCurrToken.Str;
    Eat(ttId);
    
    if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
    begin
      Eat(FCurrToken.Typ);
      Func.Params[ParamCount].DefaultExpr := ParseExpression;
    end else 
      Func.Params[ParamCount].DefaultExpr := nil;
      
    Inc(ParamCount);
  end;
        
begin
  Prelude := TObjectList.Create(True);
  Func := TFunctionNode.Create;
  FuncBodyBlock := nil;
  try
    Func.Name := FCurrToken.Str;

    if (LowerCase(Func.Name) = 'create') and (not IsStructMethod) then
      errMSG.callerror(42, 'TParser.ParseFunctionDecl', FCurrToken.Line, FCurrToken.Col);

    Eat(ttId);

    if FCurrToken.Typ = ttLParen then 
    begin
      Eat(ttLParen);
      if FCurrToken.Typ <> ttRParen then 
      begin
        ParamCount := 0;
        ParamCap := 4; // Kapasitas awal untuk alokasi memori
        SetLength(Func.Params, ParamCap);
        
        AddParam; // Parameter pertama
        
        while FCurrToken.Typ = ttComma do 
        begin
          Eat(ttComma);
          AddParam;
        end;
        
        SetLength(Func.Params, ParamCount); // Pangkas sisa memori dinamis
      end;
      Eat(ttRParen);
    end;

    FuncBodyBlock := TBlockNode.Create;
    Eat(ttBegin);
    
    while (FCurrToken.Typ <> ttEnd) and (FCurrToken.Typ <> ttEOF) do 
    begin
      FuncBodyBlock.Statements.Add(ParseStatement); 
      if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
    end;
    
    Eat(ttEnd);

    Func.Body := FuncBodyBlock;
    { v1.6.0: inject prelude var decls at body start }
    if Prelude.Count > 0 then
    begin
      OutK := Prelude.Count - 1;
      while OutK >= 0 do
      begin
        FuncBodyBlock.Statements.Insert(0, TNode(Prelude[OutK]));
        Dec(OutK);
      end;
      Prelude.OwnsObjects := False;
    end;
    Prelude.Free;
    Result := Func;

  except
    if Assigned(FuncBodyBlock) then FuncBodyBlock.Free;
    Prelude.Free;
    Func.Free;
    raise;
  end;
end;

procedure TParser.ParsePattern(const Prefix: string; IsObj: Boolean;
  Names, LeafNames, RestFlags: TStringList; Defaults: TList);
var
  EntryIdx: Integer;
  IsRest, ChildIsObj: Boolean;
  EntryName, EntryPrefix: string;
begin
  EntryIdx := 0;
  repeat
    IsRest := (FCurrToken.Typ = ttSpread);
    if IsRest then Eat(ttSpread);

    if FCurrToken.Typ in [ttLBrace, ttLBracket] then
    begin
      if IsRest then
        errMSG.callerror(25, 'rest element tidak bisa nested',
          FCurrToken.Line, FCurrToken.Col);
      ChildIsObj := (FCurrToken.Typ = ttLBrace);
      Eat(FCurrToken.Typ);
      if Prefix <> '' then
        EntryPrefix := Prefix + '.' + IntToStr(EntryIdx)
      else
        EntryPrefix := IntToStr(EntryIdx);
      ParsePattern(EntryPrefix, ChildIsObj, Names, LeafNames, RestFlags, Defaults);
      if ChildIsObj then Eat(ttRBrace) else Eat(ttRBracket);
    end
    else
    begin
      EntryName := FCurrToken.Str;
      Eat(ttId);
      if FCurrToken.Typ = ttColon then
      begin
        if IsRest then
          errMSG.callerror(25, 'rest element tidak bisa nested',
            FCurrToken.Line, FCurrToken.Col);
        if not IsObj then
          errMSG.callerror(25, 'nested dengan nama hanya di objek {..}',
            FCurrToken.Line, FCurrToken.Col);
        Eat(ttColon);
        if not (FCurrToken.Typ in [ttLBrace, ttLBracket]) then
          errMSG.callerror(25, 'nested pattern harus {..} atau [..]',
            FCurrToken.Line, FCurrToken.Col);
        ChildIsObj := (FCurrToken.Typ = ttLBrace);
        Eat(FCurrToken.Typ);
        if Prefix <> '' then
          EntryPrefix := Prefix + '.' + EntryName
        else
          EntryPrefix := EntryName;
        ParsePattern(EntryPrefix, ChildIsObj, Names, LeafNames, RestFlags, Defaults);
        if ChildIsObj then Eat(ttRBrace) else Eat(ttRBracket);
      end
      else
      begin
        if IsObj then
        begin
          if Prefix <> '' then
            EntryPrefix := Prefix + '.' + EntryName
          else
            EntryPrefix := EntryName;
        end else
        begin
          if Prefix <> '' then
            EntryPrefix := Prefix + '.' + IntToStr(EntryIdx)
          else
            EntryPrefix := IntToStr(EntryIdx);
        end;
        Names.Add(EntryPrefix);
        LeafNames.Add(EntryName);
        if IsRest then
        begin
          if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
            errMSG.callerror(25, 'rest element: default tidak diizinkan',
              FCurrToken.Line, FCurrToken.Col);
          Defaults.Add(nil);
          RestFlags.Add('R');
          if FCurrToken.Typ = ttComma then
            errMSG.callerror(25, 'rest element harus di posisi terakhir',
              FCurrToken.Line, FCurrToken.Col);
          Break;
        end;
        RestFlags.Add('');
        if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
        begin
          Eat(FCurrToken.Typ);
          Defaults.Add(ParseExpression);
        end else
          Defaults.Add(nil);
      end;
    end;

    Inc(EntryIdx);
    if FCurrToken.Typ = ttComma then Eat(ttComma) else Break;
  until False;
end;

function TParser.ParseStatement: TNode;
var DeclNode,node1, node2, node3: TNode;
    Obj, ObjType, Mem, OpStr : string;     
    Idx: TNode; 
    CallNode: TFunctionCallNode;
    MethodCall: TMethodCallNode;
    IsConst, IsDownto: Boolean;
    IsOpt: Boolean;
    DeclBlock: TBlockNode; 
    StartLine, StartCol: Integer; // FIX: Tambahkan StartCol
     IsObjDestr: Boolean;
     DtNames: TStringList;
     DtRhs, DtAccess: TNode;
     DtTempName: string;
     DtIdx: Integer;
     DtDefaults: TList;
     DtRestFlags: TStringList;
     DtLeafNames: TStringList;
     DtName, SubName : string;
     DotPos: Integer;
     DtOmitCall: TMethodCallNode;
     DtKeysArr: TArrayLiteralNode;
     DtJ: Integer;
     RestPath, RestPrefix, RestLeaf, DtRestSib: string;
     DtRestTarget: TNode;
     EnumName: string;
     EnumDict: TDictLiteralNode;
     EnumIdx: Integer;
begin
  node1 := nil; node2 := nil; node3 := nil; Idx := nil;
  CallNode := nil; MethodCall := nil; DeclBlock := nil;

  // Tangkap posisi baris DAN kolom saat ini dari Lexer
  StartLine := FCurrToken.Line; 
  StartCol  := FCurrToken.Col; 
  Result    := nil;   

  if FCurrToken.Typ = ttSemiColon then
  begin
    Eat(ttSemiColon);
    Result := TNoOpNode.Create;
    Result.Line := StartLine;
    Result.Col := StartCol;
    Exit(Result);
  end;
  
  if FCurrToken.Typ = ttBegin then 
  begin 
    Eat(ttBegin); 
    Result := ParseBlock(ttEnd); 
  end else 

  if FCurrToken.Typ = ttTry then 
  begin
    Eat(ttTry);
    node1 := TBlockNode.Create(True); 
    
    try
      while not (FCurrToken.Typ in [ttCatch, ttFinally, ttEnd, ttEOF]) do
      begin
        TBlockNode(node1).Statements.Add(self.ParseStatement());
        if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
      end;
      
      Obj := ''; node2 := nil; node3 := nil;
      ObjType := '';   
      
      if FCurrToken.Typ = ttCatch then
      begin
        Eat(ttCatch);
        
        if FCurrToken.Typ = ttLParen then 
        begin
          Eat(ttLParen);
          Obj := FCurrToken.Str;   
          Eat(ttId);
          Eat(ttRParen);
        end
        else if FCurrToken.Typ = ttId then
        begin
          Obj := FCurrToken.Str;
          Eat(ttId);
          
          if FCurrToken.Typ = ttColon then
          begin
            Eat(ttColon);
            ObjType := FCurrToken.Str;
            Eat(ttId);
          end;
        end;
        
        // Optional `do`
        if FCurrToken.Typ = ttDo then Eat(ttDo);
        
        node2 := TBlockNode.Create(True); 
        while not (FCurrToken.Typ in [ttFinally, ttEnd, ttEOF]) do
        begin
          TBlockNode(node2).Statements.Add(self.ParseStatement());
          if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
        end;
      end;
      
      if FCurrToken.Typ = ttFinally then
      begin
        Eat(ttFinally);
        node3 := TBlockNode.Create(True); // <-- Menampung blok finally
        while not (FCurrToken.Typ in [ttEnd, ttEOF]) do
        begin
          TBlockNode(node3).Statements.Add(self.ParseStatement());
          if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
        end;
      end;

      if (node2 = nil) and (node3 = nil) then
      begin
        errMSG.callerror(34, 'ParseStatement (Try butuh Catch atau Finally)', FCurrToken.Line, FCurrToken.Col); 
        raise Exception.Create('Try requires Catch or Finally block'); // <-- FIX: Mencegah VM mengeksekusi node Try yang korup
      end;

      if FCurrToken.Typ = ttEnd then Eat(ttEnd);
      Result := TTryCatchNode.Create(node1, Obj, ObjType, node2, node3);
      
    except
      if Assigned(node1) then node1.Free;
      if Assigned(node2) then node2.Free;
      if Assigned(node3) then node3.Free;
      raise;
    end;
  end else

  if FCurrToken.Typ = ttEnum then
  begin
    // ── v1.2.0 Phase A2: enum in function/statement scope ──
    Eat(ttEnum);
    EnumName := FCurrToken.Str;
    Eat(ttId);
    Eat(ttLBrace);
    EnumDict := TDictLiteralNode.Create;
    EnumIdx := 0;
    repeat
      EnumDict.FKeys.Add(FCurrToken.Str);
      EnumDict.FValues.Add(TLiteralNode.Create(TValue.CreateNum(EnumIdx)));
      Eat(ttId);
      Inc(EnumIdx);
      if FCurrToken.Typ = ttComma then Eat(ttComma) else Break;
    until False;
    Eat(ttRBrace);
    if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
    DeclNode := TVarDeclNode.Create(EnumName, EnumDict, True);
    DeclNode.Line := StartLine;
    DeclNode.Col := StartCol;
    Result := DeclNode;
    Exit;
  end else

  if (FCurrToken.Typ = ttVar) or (FCurrToken.Typ = ttConst) then 
  begin
    IsConst := (FCurrToken.Typ = ttConst);
    Eat(FCurrToken.Typ);
    DeclBlock := TBlockNode.Create(False);
  
    try
      // ── v1.1.0 Phase 3: destructuring (statement scope) ──
      if FCurrToken.Typ in [ttLBrace, ttLBracket] then
      begin
        IsObjDestr := (FCurrToken.Typ = ttLBrace);
        Eat(FCurrToken.Typ);
        DtNames := TStringList.Create;
        DtDefaults := TList.Create;
        DtRestFlags := TStringList.Create;
        DtLeafNames := TStringList.Create;
        ParsePattern('', IsObjDestr, DtNames, DtLeafNames, DtRestFlags, DtDefaults);
        if IsObjDestr then Eat(ttRBrace) else Eat(ttRBracket);
        if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
          Eat(FCurrToken.Typ)
        else
          errMSG.callerror(25,
            'destructuring: butuh = / := setelah pattern',
            FCurrToken.Line, FCurrToken.Col);
        DtRhs := ParseExpression;
        DtTempName := '__pascak_dt_' + IntToStr(StartLine) + '_' + IntToStr(StartCol);
        DeclNode := TVarDeclNode.Create(DtTempName, DtRhs, False);
        DeclNode.Line := StartLine;
        DeclNode.Col := StartCol;
        DeclBlock.Statements.Add(DeclNode);
        for DtIdx := 0 to DtNames.Count - 1 do
        begin
          if DtRestFlags[DtIdx] = 'R' then
          begin
            // v1.2.6: unified rest — path-aware (root + nested, obj + array)
            RestPath := DtNames[DtIdx];
            DotPos := 0;
            for DtJ := Length(RestPath) downto 1 do
              if RestPath[DtJ] = '.' then begin DotPos := DtJ; Break; end;
            if DotPos > 0 then
            begin
              RestPrefix := Copy(RestPath, 1, DotPos - 1);
              RestLeaf := Copy(RestPath, DotPos + 1, Length(RestPath) - DotPos);
            end else
            begin
              RestPrefix := '';
              RestLeaf := RestPath;
            end;

            // Build target chain (temp + all prefix segments)
            DtRestTarget := TVariableNode.Create(DtTempName);
            if RestPrefix <> '' then
            begin
              SubName := RestPrefix;
              while SubName <> '' do
              begin
                DotPos := Pos('.', SubName);
                if DotPos > 0 then
                begin
                  DtName := Copy(SubName, 1, DotPos - 1);
                  SubName := Copy(SubName, DotPos + 1, Length(SubName));
                end else
                begin
                  DtName := SubName;
                  SubName := '';
                end;
                if (DtName <> '') and (DtName[1] in ['0'..'9']) then
                  DtRestTarget := TArrayAccessNode.Create(DtRestTarget,
                    TLiteralNode.Create(TValue.CreateNum(StrToInt(DtName))))
                else
                  DtRestTarget := TMemberAccessNode.Create(DtRestTarget, DtName);
              end;
            end;

            // Numeric leaf = array rest (slice), string leaf = obj rest (omit)
            if (RestLeaf <> '') and (RestLeaf[1] in ['0'..'9']) then
              DtAccess := TArraySliceNode.Create(DtRestTarget,
                TLiteralNode.Create(TValue.CreateNum(StrToInt(RestLeaf))),
                nil, nil)
            else
            begin
              DtKeysArr := TArrayLiteralNode.Create;
              for DtJ := 0 to DtIdx - 1 do
                if DtRestFlags[DtJ] <> 'R' then
                begin
                  SubName := DtNames[DtJ];
                  if RestPrefix = '' then
                  begin
                    DotPos := Pos('.', SubName);
                    if DotPos > 0 then
                      SubName := Copy(SubName, 1, DotPos - 1);
                    DtKeysArr.AddElement(TLiteralNode.Create(TValue.CreateStr(SubName)));
                  end
                  else if Copy(SubName, 1, Length(RestPrefix) + 1) = RestPrefix + '.' then
                  begin
                    DtRestSib := Copy(SubName, Length(RestPrefix) + 2, Length(SubName));
                    if (DtRestSib <> '') and (Pos('.', DtRestSib) = 0) then
                      DtKeysArr.AddElement(TLiteralNode.Create(TValue.CreateStr(DtRestSib)));
                  end;
                end;
              DtOmitCall := TMethodCallNode.Create(DtRestTarget, 'omit');
              DtOmitCall.Args.Add(DtKeysArr);
              DtAccess := DtOmitCall;
            end;
          end
          else
          begin
            // v1.2.4: iterate all '.' in path (obj and array unified)
            DtAccess := TVariableNode.Create(DtTempName);
            SubName := DtNames[DtIdx];
            while SubName <> '' do
            begin
              DotPos := Pos('.', SubName);
              if DotPos > 0 then
              begin
                DtName := Copy(SubName, 1, DotPos - 1);
                SubName := Copy(SubName, DotPos + 1, Length(SubName));
              end else
              begin
                DtName := SubName;
                SubName := '';
              end;
              if (DtName <> '') and (DtName[1] in ['0'..'9']) then
                DtAccess := TArrayAccessNode.Create(DtAccess,
                  TLiteralNode.Create(TValue.CreateNum(StrToInt(DtName))))
              else
                DtAccess := TMemberAccessNode.Create(DtAccess, DtName);
            end;
          end;
          if DtDefaults[DtIdx] <> nil then
            DtAccess := TBinaryOpNode.Create(DtAccess, opNullCoalesce, TNode(DtDefaults[DtIdx]));
          DeclNode := TVarDeclNode.Create(DtLeafNames[DtIdx], DtAccess, IsConst);
          DeclNode.Line := StartLine;
          DeclNode.Col := StartCol;
          DeclBlock.Statements.Add(DeclNode);
        end;
        DtNames.Free;
        DtDefaults.Free;
        DtRestFlags.Free;
        DtLeafNames.Free;
        Result := DeclBlock;
        Exit;
      end;

      repeat
        // PERBAIKAN: Capture posisi identifier SEKARANG, sebelum Eat
        Obj := FCurrToken.Str;
        StartLine := FCurrToken.Line;
        StartCol := FCurrToken.Col;  // <-- PENTING: Capture kolom identifier
        
        Eat(ttId);
        
        if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then 
        begin
          Eat(FCurrToken.Typ);
          DeclNode := TVarDeclNode.Create(Obj, ParseExpression, IsConst);
          // Set posisi ke identifier, bukan ke operator :=
          DeclNode.Line := StartLine;
          DeclNode.Col := StartCol;
          DeclBlock.Statements.Add(DeclNode);
        end else 
        begin 
          if IsConst then 
            errMSG.callerror(26,'ParseStatement',FCurrToken.Line, FCurrToken.Col);
          DeclNode := TVarDeclNode.Create(Obj, TLiteralNode.Create(TValue.CreateNull), IsConst);
          DeclNode.Line := StartLine;
          DeclNode.Col := StartCol;
          DeclBlock.Statements.Add(DeclNode);
        end;  
        
        if FCurrToken.Typ = ttComma then Eat(ttComma)
        else Break;
      until False;
  
      Result := DeclBlock;
    except
      DeclBlock.Free;
      raise;
    end;
  end else

  if FCurrToken.Typ = ttFor then 
  begin
    Eat(ttFor);
    Obj := FCurrToken.Str; 
    Eat(ttId); 
    
    if FCurrToken.Typ = ttIn then
    begin
      // --- forEach (unchanged) ---
      Eat(ttIn);
      Node1 := ParseExpression; 
      try
        Eat(ttDo);
        Result := TForEachNode.Create(Obj, Node1, Self.ParseStatement());
      except
        Node1.Free;
        raise;
      end;
    end else
    begin
      // --- numeric for (extended with downto + step) ---
      Eat(ttAssign);
      Node1 := ParseExpression;                 // start
      try
        // ✅ TAHAP C — C-1: detect to | downto
        case FCurrToken.Typ of
          ttTo:     IsDownto := False;
          ttDownto: IsDownto := True;
        else
          errMSG.callerror(25,
            'TParser.ParseStatement: "for" butuh "to" atau "downto"',
            FCurrToken.Line, FCurrToken.Col);
          IsDownto := False;
        end;
        Eat(FCurrToken.Typ);
  
        Node2 := ParseExpression;               // end
        try
          // ✅ TAHAP C — C-1: optional step
          Node3 := nil;
          if FCurrToken.Typ = ttStep then
          begin
            Eat(ttStep);
            Node3 := ParseExpression;
          end;
  
          Eat(ttDo);
          Result := TForNode.Create(Obj, Node1, Node2, Node3,
                                     Self.ParseStatement(), IsDownto);
        except
          if Assigned(Node3) then Node3.Free;
          raise;
        end;
      except
        Node1.Free;
        raise;
      end;
    end;
  end else
  
  if FCurrToken.Typ = ttThrow then
  begin
    Eat(ttThrow);
    Result := TThrowNode.Create(ParseExpression);
    if Assigned(Result) and (Result.Line = 0) then
    begin
      Result.Line := StartLine;
      Result.Col := StartCol;
    end;
    Exit(Result);
  end else
  
  if FCurrToken.Typ = ttReturn then
  begin
      Eat(ttReturn);
      if FCurrToken.Typ <> ttSemiColon then
        Result := TReturnNode.Create(ParseExpression)
      else Result := TReturnNode.Create(nil);
  end else
  
  if FCurrToken.Typ = ttLock then
  begin
      Eat(ttLock);
      Result := TLockNode.Create(Self.ParseStatement()); 
  end else
  
  if FCurrToken.Typ = ttBreak then
  begin
      Eat(ttBreak);
      Result := TBreakNode.Create;
  end else
  
  if FCurrToken.Typ = ttContinue then
  begin
      Eat(ttContinue);
      Result := TContinueNode.Create;
  end else
  
  if FCurrToken.Typ = ttYield then
  begin
      Eat(ttYield);
      // Cek apakah ada ekspresi setelah yield (misal: yield i;) 
      // atau hanya yield kosong (misal: yield;)
      if (FCurrToken.Typ <> ttSemiColon) and (FCurrToken.Typ <> ttEnd) then
        Result := TYieldNode.Create(ParseExpression)
      else 
        Result := TYieldNode.Create(nil);
  end else
  
  if FCurrToken.Typ = ttDefer then
  begin
      Eat(ttDefer);
      Result := TDeferNode.Create(Self.ParseStatement());
  end else
  
  if FCurrToken.Typ = ttCase then 
  begin
      Result := ParseCase 
  end else 

  if FCurrToken.Typ = ttFunction then 
  begin 
      Eat(ttFunction); 
      Result := ParseFunctionDecl; 
  end else 
  
  if FCurrToken.Typ = ttIf      then Result := ParseIf else 
  if FCurrToken.Typ = ttWhile   then Result := ParseWhile else 

  if FCurrToken.Typ = ttRepeat  then 
  begin
    Eat(ttRepeat);
    DeclBlock := ParseBlock(ttUntil); 
    try
      Node1 := ParseExpression;         
    except
      DeclBlock.Free;
      raise;
    end;
    Result := TRepeatNode.Create(DeclBlock, Node1);
  end else

  if FCurrToken.Typ = ttId then 
  begin
    Obj := FCurrToken.Str; Eat(ttId);
    
    if FCurrToken.Typ = ttComma then
    begin
      node1 := TMultiAssignNode.Create(nil); 
      try 
        TMultiAssignNode(node1).Targets.Add(Obj); 
        
        while FCurrToken.Typ = ttComma do 
        begin
          Eat(ttComma);
          TMultiAssignNode(node1).Targets.Add(FCurrToken.Str);
          Eat(ttId);
        end;
        
        if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
        begin
          Eat(FCurrToken.Typ);
          TMultiAssignNode(node1).Expr := ParseExpression; 
          Result := node1;
          
          if Assigned(Result) and (Result.Line = 0) then 
          begin
             Result.Line := StartLine;
             Result.Col := StartCol; // <-- PERBAIKAN: Koordinat akurat
          end;
          Exit(Result); 
        end else
        begin
          errMSG.callerror(35, 'ParseStatement', FCurrToken.Line, FCurrToken.Col);
          node1.Free;
          Result := TNoOpNode.Create;
          Result.Line := StartLine;
          Result.Col := StartCol; // <-- PERBAIKAN: Koordinat akurat
          Exit(Result); 
        end;
      except
        node1.Free; 
        raise;
      end;
    end;
    
    Result := TVariableNode.Create(Obj);

    try
      while FCurrToken.Typ in [
          ttLBracket, ttDot, ttOptionalDot, ttAssign, ttLParen, ttPlusAssign, 
          ttMinusAssign, ttMulAssign, ttDivAssign, ttModAssign] do
      begin
        if FCurrToken.Typ = ttLParen then
        begin
          Eat(ttLParen);
          CallNode := TFunctionCallNode.Create(Result); 
          Result := nil; // Mencegah Double-Free
          try 
            if FCurrToken.Typ <> ttRParen then
            begin
              CallNode.Args.Add(ParseExpression);
              while FCurrToken.Typ = ttComma do begin Eat(ttComma); CallNode.Args.Add(ParseExpression); end;
            end;
            Eat(ttRParen);
            Result := CallNode; 
          except
            CallNode.Free;
            raise;
          end;
        end else    
        
        if FCurrToken.Typ in [ttAssign, ttPlusAssign, ttMinusAssign, ttMulAssign, ttDivAssign, ttModAssign] then
        begin
          case FCurrToken.Typ of
            ttPlusAssign : OpStr := '+';
            ttMinusAssign: OpStr := '-';
            ttMulAssign  : OpStr := '*';
            ttDivAssign  : OpStr := '/';
            ttModAssign  : OpStr := '%';
            else OpStr := '='; 
          end;          
          
          Eat(FCurrToken.Typ);
          
          try
            node3 := ParseExpression; 
          except
            raise;
          end;
          
          if Result is TVariableNode then
          begin
            Obj := TVariableNode(Result).VarName;
            Result.Free; 
            Result := nil; 
            
            try 
              Result := TAssignmentNode.Create(Obj, node3);
              TAssignmentNode(Result).OpAssign := OpStr;
            except
              node3.Free;
              raise;
            end;
          end else           
          if Result is TMemberAccessNode then
          begin
            Mem := TMemberAccessNode(Result).MemberName;
            IsOpt := TMemberAccessNode(Result).IsOptional;
            node2 := TMemberAccessNode(Result).Target;
            
            TMemberAccessNode(Result).Target := nil; 
            Result.Free;
            Result := nil; // <-- PERBAIKAN FATAL: Cegah Double-Free di handler except terluar

            try
              Result := TMemberAssignNode.Create(node2, Mem, node3, IsOpt);
              TMemberAssignNode(Result).OpAssign := OpStr;
            except
              node2.Free; 
              node3.Free; 
              raise;
            end;          
          end else 
          if Result is TArrayAccessNode then
          begin
            node1 := TArrayAccessNode(Result).fIndexExpr;
            node2 := TArrayAccessNode(Result).fTarget;
            
            IsOpt := TArrayAccessNode(Result).IsOptional;
            TArrayAccessNode(Result).fIndexExpr := nil; 
            TArrayAccessNode(Result).fTarget := nil; 
            Result.Free;
            Result := nil; // <-- PERBAIKAN FATAL
            
            try
              Result := TArrayAssignNode.Create(node2, node1, node3, IsOpt);
              TArrayAssignNode(Result).FAssignOp := OpStr;
            except
              node1.Free; 
              node2.Free;
              node3.Free; 
              raise;
            end;          
          end else 
          begin
            node3.Free; 
            errMSG.callerror(29, 'ParseStatement',FCurrToken.Line, FCurrToken.Col); 
            Result.Free; 
            Result := TNoOpNode.Create; 
          end;
          
          if Assigned(Result) and (Result.Line = 0) then 
          begin
            Result.Line := StartLine;
            Result.Col := StartCol; // <-- PERBAIKAN: Koordinat akurat
          end;
          Exit(Result);
        end else  
  
        if FCurrToken.Typ = ttDot then
        begin
          Eat(ttDot);
          Mem := FCurrToken.Str; Eat(ttId);
          
          if FCurrToken.Typ = ttLParen then
          begin
            Eat(ttLParen);
            MethodCall := TMethodCallNode.Create(Result, Mem);
            Result := nil; // <-- PERBAIKAN FATAL: Putuskan referensi LHS
            try 
              if FCurrToken.Typ <> ttRParen then
              begin
                MethodCall.Args.Add(ParseExpression);
                while FCurrToken.Typ = ttComma do begin Eat(ttComma); MethodCall.Args.Add(ParseExpression); end;
              end;
              Eat(ttRParen);
              Result := MethodCall;
            except
              //MethodCall.Target := nil; 
              MethodCall.Free;
              // Result.Free; <-- PERBAIKAN: Hapus pemicu Double-Free ini
              raise;
            end;
          end else
          begin
            Result := TMemberAccessNode.Create(Result, Mem);
          end;
        end else

        if FCurrToken.Typ = ttOptionalDot then
        begin
          { v1.6.2: optional dot chain in statement context }
          Eat(ttOptionalDot);
          { v1.10.2: obj?.[idx] read in statement context }
          if FCurrToken.Typ = ttLBracket then
          begin
            Eat(ttLBracket);
            Idx := ParseExpression;
            try
              Eat(ttRBracket);
              Result := TArrayAccessNode.Create(Result, Idx, True);
            except
              Idx.Free;
              raise;
            end;
          end else begin

          Mem := FCurrToken.Str; Eat(ttId);
          
          if FCurrToken.Typ = ttLParen then
          begin
            Eat(ttLParen);
            MethodCall := TMethodCallNode.Create(Result, Mem, True);
            Result := nil;
            try
              if FCurrToken.Typ <> ttRParen then
              begin
                MethodCall.Args.Add(ParseExpression);
                while FCurrToken.Typ = ttComma do begin Eat(ttComma); MethodCall.Args.Add(ParseExpression); end;
              end;
              Eat(ttRParen);
              Result := MethodCall;
            except
              MethodCall.Free;
              raise;
            end;
          end else
          begin
            Result := TMemberAccessNode.Create(Result, Mem, True);
          end;
          end;
        end else
        
        if FCurrToken.Typ = ttLBracket then
        begin
          Eat(ttLBracket);
          Idx := ParseExpression;
          // PERBAIKAN 2: Lindungi Idx agar tidak bocor jika Eat(ttRBracket) gagal
          try
            Eat(ttRBracket);
            Result := TArrayAccessNode.Create(Result, Idx);
          except
            Idx.Free;
            raise;
          end;
        end;
      end;
  
      if not ((Result is TAssignmentNode) or (Result is TArrayAssignNode) or 
              (Result is TMemberAssignNode) or (Result is TMethodCallNode) or 
              (Result is TFunctionCallNode)) then
      begin
        Result.Free;
        Result := nil;              // ← cegah double-free di except
        errMSG.callerror(25, 'Statement tidak valid atau identifier menggantung (Periksa kemungkinan typo seperti "retun" alih-alih "return")', FCurrToken.Line, FCurrToken.Col); 
        Result := TNoOpNode.Create; 
      end;
      
    except
      if Assigned(Result) then Result.Free;
      raise;
    end; 
  end;

  if not Assigned(Result) then 
  begin 
    errMSG.callerror(25, 'ParseStatement', FCurrToken.Line, FCurrToken.Col); 
    Result := TNoOpNode.Create; 
  end;

  if Assigned(Result) and (Result.Line = 0) then 
  begin
    Result.Line := StartLine;
    Result.Col := StartCol;
  end;
end;

function TParser.ParseBlock(EndToken: TTokenType): TBlockNode;
var B: TBlockNode; S: TNode;
begin
  B := TBlockNode.Create;
  try
    while (FCurrToken.Typ <> EndToken) and (FCurrToken.Typ <> ttEOF) do 
    begin
      S := ParseStatement; 
      if Assigned(S) then B.Statements.Add(S);
    end;
    if EndToken <> ttEOF then Eat(EndToken);
    Result := B;
  except
    B.Free;
    raise;
  end;
end;

function TParser.ParseMainProgram: TBlockNode;
var 
  B: TBlockNode;
  IsConst: Boolean;
  ObjName: string;
  DeclNode,s: TNode;
  StartLine: Integer;
  EnumName: string;
  EnumDict: TDictLiteralNode;
  EnumIdx: Integer;
  IsObjDestr: Boolean;
  DtNames: TStringList;
  DtRhs, DtAccess: TNode;
  DtTempName: string;
  DtIdx: Integer;
  DtDefaults: TList;
  DtRestFlags: TStringList;
  DtLeafNames: TStringList;
  
  DtName, SubName: string;
  
  DotPos: Integer;
  DtOmitCall: TMethodCallNode;
  DtKeysArr: TArrayLiteralNode;
  DtJ: Integer;
  RestPath, RestPrefix, RestLeaf, DtRestSib: string;
  DtRestTarget: TNode;
begin
  B := TBlockNode.Create(False); 
  try
    while FCurrToken.Typ in [ttVar, ttConst, ttEnum, ttClass, ttRecord, ttFunction] do
    begin
      StartLine := FCurrToken.Line;

      if FCurrToken.Typ = ttEnum then
      begin
        // v1.1.0 Phase 2: enum Color { Red, Green, Blue }
        // Desugars to: const Color = {Red:0, Green:1, Blue:2}
        Eat(ttEnum);
        EnumName := FCurrToken.Str;
        Eat(ttId);
        Eat(ttLBrace);
        EnumDict := TDictLiteralNode.Create;
        EnumIdx := 0;
        repeat
          EnumDict.FKeys.Add(FCurrToken.Str);
          EnumDict.FValues.Add(TLiteralNode.Create(TValue.CreateNum(EnumIdx)));
          Eat(ttId);
          Inc(EnumIdx);
          if FCurrToken.Typ = ttComma then Eat(ttComma) else Break;
        until False;
        Eat(ttRBrace);
        if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
        DeclNode := TVarDeclNode.Create(EnumName, EnumDict, True);
        DeclNode.Line := StartLine;
        B.Statements.Add(DeclNode);
      end else

      if (FCurrToken.Typ = ttVar) or (FCurrToken.Typ = ttConst) then
      begin
        IsConst := (FCurrToken.Typ = ttConst);
        Eat(FCurrToken.Typ);
        
        // ── v1.1.0 Phase 3: destructuring ──
        // var {a,b} = obj  →  var __pascak_dt_N = obj; var a = __.a; var b = __.b
        // var [x,y] = arr  →  var __pascak_dt_N = arr; var x = __[0]; var y = __[1]
        if FCurrToken.Typ in [ttLBrace, ttLBracket] then
        begin
          IsObjDestr := (FCurrToken.Typ = ttLBrace);
          Eat(FCurrToken.Typ);
          DtNames := TStringList.Create;
          DtDefaults := TList.Create;
          DtRestFlags := TStringList.Create;
          DtLeafNames := TStringList.Create;
          ParsePattern('', IsObjDestr, DtNames, DtLeafNames, DtRestFlags, DtDefaults);
          if IsObjDestr then Eat(ttRBrace) else Eat(ttRBracket);
          if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
            Eat(FCurrToken.Typ)
          else
            errMSG.callerror(25,
              'destructuring: butuh = / := setelah pattern',
              FCurrToken.Line, FCurrToken.Col);
          DtRhs := ParseExpression;
          DtTempName := '__pascak_dt_' + IntToStr(StartLine);
          DeclNode := TVarDeclNode.Create(DtTempName, DtRhs, False);
          DeclNode.Line := StartLine;
          B.Statements.Add(DeclNode);
          for DtIdx := 0 to DtNames.Count - 1 do
          begin
            if DtRestFlags[DtIdx] = 'R' then
            begin
              // v1.2.6: unified rest — path-aware (root + nested, obj + array)
              RestPath := DtNames[DtIdx];
              DotPos := 0;
              for DtJ := Length(RestPath) downto 1 do
                if RestPath[DtJ] = '.' then begin DotPos := DtJ; Break; end;
              if DotPos > 0 then
              begin
                RestPrefix := Copy(RestPath, 1, DotPos - 1);
                RestLeaf := Copy(RestPath, DotPos + 1, Length(RestPath) - DotPos);
              end else
              begin
                RestPrefix := '';
                RestLeaf := RestPath;
              end;

              DtRestTarget := TVariableNode.Create(DtTempName);
              if RestPrefix <> '' then
              begin
                SubName := RestPrefix;
                while SubName <> '' do
                begin
                  DotPos := Pos('.', SubName);
                  if DotPos > 0 then
                  begin
                    DtName := Copy(SubName, 1, DotPos - 1);
                    SubName := Copy(SubName, DotPos + 1, Length(SubName));
                  end else
                  begin
                    DtName := SubName;
                    SubName := '';
                  end;
                  if (DtName <> '') and (DtName[1] in ['0'..'9']) then
                    DtRestTarget := TArrayAccessNode.Create(DtRestTarget,
                      TLiteralNode.Create(TValue.CreateNum(StrToInt(DtName))))
                  else
                    DtRestTarget := TMemberAccessNode.Create(DtRestTarget, DtName);
                end;
              end;

              if (RestLeaf <> '') and (RestLeaf[1] in ['0'..'9']) then
                DtAccess := TArraySliceNode.Create(DtRestTarget,
                  TLiteralNode.Create(TValue.CreateNum(StrToInt(RestLeaf))),
                  nil, nil)
              else
              begin
                DtKeysArr := TArrayLiteralNode.Create;
                for DtJ := 0 to DtIdx - 1 do
                  if DtRestFlags[DtJ] <> 'R' then
                  begin
                    SubName := DtNames[DtJ];
                    if RestPrefix = '' then
                    begin
                      DotPos := Pos('.', SubName);
                      if DotPos > 0 then
                        SubName := Copy(SubName, 1, DotPos - 1);
                      DtKeysArr.AddElement(TLiteralNode.Create(TValue.CreateStr(SubName)));
                    end
                    else if Copy(SubName, 1, Length(RestPrefix) + 1) = RestPrefix + '.' then
                    begin
                      DtRestSib := Copy(SubName, Length(RestPrefix) + 2, Length(SubName));
                      if (DtRestSib <> '') and (Pos('.', DtRestSib) = 0) then
                        DtKeysArr.AddElement(TLiteralNode.Create(TValue.CreateStr(DtRestSib)));
                    end;
                  end;
                DtOmitCall := TMethodCallNode.Create(DtRestTarget, 'omit');
                DtOmitCall.Args.Add(DtKeysArr);
                DtAccess := DtOmitCall;
              end;
            end
            else
            begin
              // v1.2.4: iterate all '.' in path (obj and array unified)
              DtAccess := TVariableNode.Create(DtTempName);
              SubName := DtNames[DtIdx];
              while SubName <> '' do
              begin
                DotPos := Pos('.', SubName);
                if DotPos > 0 then
                begin
                  DtName := Copy(SubName, 1, DotPos - 1);
                  SubName := Copy(SubName, DotPos + 1, Length(SubName));
                end else
                begin
                  DtName := SubName;
                  SubName := '';
                end;
                if (DtName <> '') and (DtName[1] in ['0'..'9']) then
                  DtAccess := TArrayAccessNode.Create(DtAccess,
                    TLiteralNode.Create(TValue.CreateNum(StrToInt(DtName))))
                else
                  DtAccess := TMemberAccessNode.Create(DtAccess, DtName);
              end;
            end;
            if DtDefaults[DtIdx] <> nil then
              DtAccess := TBinaryOpNode.Create(DtAccess, opNullCoalesce, TNode(DtDefaults[DtIdx]));
            DeclNode := TVarDeclNode.Create(DtLeafNames[DtIdx], DtAccess, IsConst);
            DeclNode.Line := StartLine;
            B.Statements.Add(DeclNode);
          end;
          DtNames.Free;
          DtDefaults.Free;
          DtRestFlags.Free;
          DtLeafNames.Free;
        end else
        // : Jangan gunakan while ttId, gunakan deteksi koma agar fungsi tidak tertelan
        repeat
          ObjName := FCurrToken.Str;
          Eat(ttId);
          
          if (FCurrToken.Typ = ttAssign) or (FCurrToken.Typ = ttEqual) then
          begin
            Eat(FCurrToken.Typ);
            DeclNode := TVarDeclNode.Create(ObjName, ParseExpression, IsConst);
            DeclNode.Line := StartLine;
          end else
          begin
            if IsConst then 
              errMSG.callerror(26, 'TParser.ParseMainProgram', FCurrToken.Line, FCurrToken.Col); 
            DeclNode := TVarDeclNode.Create(ObjName, TLiteralNode.Create(TValue.CreateNull), IsConst);
            DeclNode.Line := StartLine;
          end;
          
          B.Statements.Add(DeclNode);
          
          if FCurrToken.Typ = ttComma then Eat(ttComma) else Break;
        until False;
        
        Eat(ttSemiColon);
      end else

      if FCurrToken.Typ = ttFunction then
      begin
        Eat(ttFunction);
        DeclNode := ParseFunctionDecl;
        DeclNode.Line := StartLine;
        B.Statements.Add(DeclNode);
        if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
      end else
      
      if (FCurrToken.Typ = ttClass) or (FCurrToken.Typ = ttRecord) then
      begin
        DeclNode := ParseStructDecl(FCurrToken.Typ = ttRecord);
        DeclNode.Line := StartLine;
        B.Statements.Add(DeclNode);
      end;
    end;

    Eat(ttBegin);
    
    while (FCurrToken.Typ <> ttEnd) and (FCurrToken.Typ <> ttEOF) do 
    begin
      S := ParseStatement; 
      if Assigned(S) then B.Statements.Add(S);
    end;
    
    Eat(ttEnd);
    if FCurrToken.Typ = ttDot then Eat(ttDot); 
    
    Result := B;
  except
    B.Free;
    raise;
  end;
end;

function TParser.ParseTernary: TNode;
var
  ConditionNode, TrueBranch, FalseBranch: TNode;
  CondVal: TValue;
begin
  ConditionNode := ParseLogicalOr; 

  if FCurrToken.Typ = ttQuestion then
  begin
    Eat(ttQuestion); 
    TrueBranch := nil; FalseBranch := nil; // Mencegah pembebasan pointer acak
    
    try 
      TrueBranch := ParseExpression; 
      Eat(ttColon); 
      FalseBranch := ParseExpression;
    except
      ConditionNode.Free;
      if Assigned(TrueBranch) then TrueBranch.Free;
      if Assigned(FalseBranch) then FalseBranch.Free;
      raise;
    end;
    
    // --- DEAD CODE ELIMINATION ---
    if ConditionNode is TLiteralNode then
    begin
      CondVal := TLiteralNode(ConditionNode).Val;
      if CondVal.DataType = dtBoolean then
      begin
        if CondVal.BoolVal then
        begin
          ConditionNode.Free;
          FalseBranch.Free;
          Result := TrueBranch;
        end else
        begin
          ConditionNode.Free;
          TrueBranch.Free;
          Result := FalseBranch;
        end;
        Exit; // KELUAR AMAN
      end;
    end;
    
    Result := TTernaryNode.Create(ConditionNode, TrueBranch, FalseBranch);
  end else
  begin
    Result := ConditionNode; // Pass-through secara utuh
  end;
end;

function TParser.ParseStructDecl(IsRecord: Boolean): TClassDeclNode;
var 
  CNode: TClassDeclNode; 
  Func: TFunctionNode;
begin
  if IsRecord then Eat(ttRecord) else Eat(ttClass);
  CNode := TClassDeclNode.Create(FCurrToken.Str, IsRecord); 
  
  try // <-- TAMBAHAN PROTEKSI
    Eat(ttId);
    
    if (not IsRecord) and (FCurrToken.Typ = ttLParen) then 
    begin
      Eat(ttLParen);
      if FCurrToken.Typ <> ttRParen then 
      begin
        CNode.Parents.Add(FCurrToken.Str);
        Eat(ttId);
        while FCurrToken.Typ = ttComma do 
        begin
          Eat(ttComma);
          CNode.Parents.Add(FCurrToken.Str);
          Eat(ttId);
        end;
      end;
      Eat(ttRParen);
    end;

    while (FCurrToken.Typ <> ttEnd) and (FCurrToken.Typ <> ttEOF) do 
    begin
      if (FCurrToken.Typ = ttVar) or (IsRecord and (FCurrToken.Typ = ttId)) then 
      begin
        if FCurrToken.Typ = ttVar then Eat(ttVar);
        
        while FCurrToken.Typ = ttId do
        begin
          repeat
            CNode.Fields.Add(FCurrToken.Str);
            Eat(ttId);
            if FCurrToken.Typ = ttComma then Eat(ttComma) else Break;
          until False;
          Eat(ttSemiColon);
        end;
      end else 
      if FCurrToken.Typ = ttFunction then 
      begin
        if IsRecord then 
          errMSG.callerror(43, 'TParser.ParseStructDecl',FCurrToken.Line, FCurrToken.Col);
          
        Eat(ttFunction);
        Func := ParseFunctionDecl(True); 
        CNode.Methods.Add(Func);
        if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
      end else 
      begin
        errMSG.callerror(25, 'TParser.ParseStructDecl',FCurrToken.Line, FCurrToken.Col); 
        Break;
      end;
    end;

    Eat(ttEnd); 
    if FCurrToken.Typ = ttSemiColon then Eat(ttSemiColon);
    Result := CNode;
  except
    CNode.Free; // <-- PEMBERSIHAN NODE JIKA TERJADI SYNTAX ERROR
    raise;
  end;
end;

function TParser.ParseFStringContent(const AStr: string): TNode;
var
  i: Integer;
  TextPart, ExprPart: string;
  BaseNode, ExprNode: TNode;
  SubLex: TLexer;
  SubPars: TParser;
  BraceCount: Integer; 
  InString: Boolean; 
  QuoteChar: Char;   
   
  procedure AppendNode(ANode: TNode);
  begin
    if BaseNode = nil then BaseNode := ANode
    else BaseNode := TBinaryOpNode.Create(BaseNode,opAdd, ANode);
  end;
  
begin
  BaseNode := nil;
  TextPart := '';
  i := 1;

  try
      while i <= Length(AStr) do
      begin
        if AStr[i] = '{' then
        begin
          if (i < Length(AStr)) and (AStr[i+1] = '{') then
          begin
            TextPart := TextPart + '{';
            Inc(i, 2); 
            Continue;
          end;

          if TextPart <> '' then
          begin
            AppendNode(TLiteralNode.Create(TValue.CreateStr(TextPart)));
            TextPart := '';
          end;
          
          Inc(i);
          ExprPart := ''; 
          BraceCount := 1; 
          InString := False;
          QuoteChar := #0;
           
          while (i <= Length(AStr)) and (BraceCount > 0) do
          begin
            if not InString and ((AStr[i] = '''') or (AStr[i] = '"')) then
            begin
              InString := True;
              QuoteChar := AStr[i];
            end else 
            if InString and (AStr[i] = QuoteChar) and (AStr[i-1] <> '\') then
            begin
              InString := False;
            end;

            if not InString then
            begin
              if AStr[i] = '{' then Inc(BraceCount)
              else if AStr[i] = '}' then Dec(BraceCount);
            end;

            if BraceCount > 0 then
            begin
              ExprPart := ExprPart + AStr[i];
            end;
            
            Inc(i); 
          end;
    
          // PERBAIKAN: Validasi kebocoran penutupan F-String
          if BraceCount > 0 then
          begin
             errMSG.callerror(28, 'ParseFString: Kehilangan penutup kurung kurawal "}"', 0, 0);
             Break;
          end;
    
          if ExprPart <> '' then
          begin
            SubLex := TLexer.Create(ExprPart);
            try
              SubPars := TParser.Create(SubLex);
              try
                ExprNode := SubPars.ParseExpression;
                try 
                  if SubPars.FCurrToken.Typ <> ttEOF then
                  begin
                    errMSG.callerror(25, 'Syntax Error: Ekspresi di dalam F-String mengandung karakter tidak valid', SubPars.FCurrToken.Line, SubPars.FCurrToken.Col);
                    // FIX: Jangan merangkai node cacat ke dalam BaseNode. Buang ekspresi.
                    if Assigned(ExprNode) then ExprNode.Free;
                    Continue; 
                  end;
                  
                  if Assigned(ExprNode) then AppendNode(ExprNode);
                except
                  if Assigned(ExprNode) then ExprNode.Free; 
                  raise;
                end;
              finally
                SubPars.Free;
              end;
            finally
              SubLex.Free;
            end;
          end;

          // ---  KRUSIAL: Lanjutkan iterasi loop utama tanpa mengeksekusi Inc(i)
          // yang ada di bawah blok else, karena nilai 'i' saat ini sudah
          // berada tepat pada karakter SETELAH kurung tutup '}'.
          Continue; 
          // --------------------------------------------------------------------------
        end else
        begin
          TextPart := TextPart + AStr[i];
        end;
        Inc(i);
      end;
    
      if TextPart <> '' then AppendNode(TLiteralNode.Create(TValue.CreateStr(TextPart)));
      if BaseNode = nil then BaseNode := TLiteralNode.Create(TValue.CreateStr(''));
    
      Result := BaseNode;
  except
    on E: Exception do 
    begin
      if Assigned(BaseNode) then BaseNode.Free; 
      raise; 
    end;
  end;  
end;

///////VIRTUAL MECHINE/////
//=======================//
constructor TChunk.Create;
begin
  CodeCount := 0;
  SetLength(Code, 0);
  SetLength(Lines, 0); 
  SetLength(Cols, 0);  
  SetLength(FInlineCaches, 0); // <-- PERBAIKAN: Mutlak diperlukan untuk mencegah AV
  CurrentLine := 1; 
  CurrentCol := 1;
  Constants := TValueListBase.Create(True); 
  VarNames := TStringList.Create;
  LocalNames := TStringList.Create; 

  FConstLookup := TConstLookupMap.Create;
  FConstLookup.Sorted := True;
 end;

destructor TChunk.Destroy;
begin
  // ✅ FIX P1.8: Tunggu hingga tidak ada user aktif (dengan timeout)
  if InterlockedCompareExchange(FActiveUses, 0, 0) > 0 then
  begin
    // Chunk masih di-share — tunggu atau tandai untuk GC
    // (dalam produksi, ini seharusnya tidak terjadi)
  end;
  
  Constants.Free;
  VarNames.Free;
  LocalNames.Free;
  FConstLookup.Free;
  inherited;
end;

function TChunk.AddInstruction(Op: TVMOpCode; Operand: Integer = 0; Operand2: Integer = 0): Integer;
var
  CurrentLen, NewCapacity: Integer;
begin
  CurrentLen := Length(Code);
  if CodeCount >= CurrentLen then 
  begin
    if CurrentLen = 0 then NewCapacity := 64
    else NewCapacity := CurrentLen * 2;
      
    SetLength(Code, NewCapacity);
    SetLength(Lines, NewCapacity); 
    SetLength(Cols, NewCapacity); 
    SetLength(FInlineCaches, NewCapacity); // <-- PERBAIKAN: Sinkronisasi ukuran memori IC
  end;
  
  Code[CodeCount].OpCode      := Op;
  Code[CodeCount].Operand     := Operand;
  Code[CodeCount].Operand2    := Operand2; 
  Code[CodeCount].Operand3    := 0;      // ✨ PATCH D: reset Operand
  Code[CodeCount].CacheIdx    := -1; 
  Code[CodeCount].CacheTypeDef:= nil;
  Code[CodeCount].GlobalCache := nil;   // ✨ PHASE 2
  Code[CodeCount].TypeFeedback:= 0;   // ✨ PHASE 5
  Code[CodeCount].HitCount    := 0;        // ✨ PHASE 5  
  Lines[CodeCount] := CurrentLine; 
  Cols[CodeCount]  := CurrentCol;  

  Result := CodeCount; 
  Inc(CodeCount);
end;

function TChunk.GetIC(IP: Integer): PInlineCache;
begin
  if (IP < 0) or (IP >= Length(FInlineCaches)) then
    Exit(nil);
  Result := @FInlineCaches[IP];
end;

function TChunk.AddConstant(Val: TValue): Integer;
var 
  LookupKey: string;
  FoundIndex: Integer;
begin
  // ✅ FIX P0.5: Type-safe lookup — tidak pakai TObject(PtrInt) trick
  if Val.DataType in [dtString, dtNumeric, dtBoolean] then
  begin
    case Val.DataType of
      dtString:  LookupKey := 'S:' + Val.StrVal;
      dtNumeric: LookupKey := 'N:' + FloatToStr(Val.NumVal);
      dtBoolean: if Val.BoolVal then LookupKey := 'B:T' else LookupKey := 'B:F';
    end;

    // TFPGMap.IndexOf via binary search — returns -1 jika tidak ada
    FoundIndex := FConstLookup.IndexOf(LookupKey);
    if FoundIndex >= 0 then
    begin
      Val.Free;
      Exit(FConstLookup.Data[FoundIndex]);   // ← Return Integer langsung
    end;

    Result := Constants.Add(Val);
    FConstLookup.Add(LookupKey, Result);
    Exit;
  end;
  
  Result := Constants.Add(Val); 
end;

function TChunk.AddVarName(const Name: string): Integer;
begin
  // Hindari duplikasi nama variabel di memori (Optimasi ukuran Chunk)
  Result := VarNames.IndexOf(Name);
  if Result = -1 then
    Result := VarNames.Add(Name);
end;

procedure TChunk.MarkConstants;
var
  i: Integer;
begin
  if Assigned(Constants) then
    for i := 0 to Constants.Count - 1 do
      if Assigned(Constants[i]) then
        Constants[i].Mark;
end;

procedure TChunk.SaveToStream(S: TStream; Obfuscate: Boolean = False);
var 
  i, j, m: Integer; 
  Val: TValue; 
  B: Byte; 
  Func: TVMFunction;
  CleanInstr: TInstruction;
  EncStr: string;   // ✨ PHASE 5: untuk string encryption
begin
  S.WriteBuffer(CodeCount, SizeOf(Integer));
  if CodeCount > 0 then
  begin
    for i := 0 to CodeCount - 1 do
    begin
      CleanInstr := Code[i];
      CleanInstr.CacheIdx     := -1;
      CleanInstr.CacheTypeDef := nil; 
      CleanInstr.GlobalCache  := nil;
      // ✨ PHASE 5: reset JIT feedback saat save
      CleanInstr.TypeFeedback := 0;
      CleanInstr.HitCount     := 0;
      S.WriteBuffer(CleanInstr, SizeOf(TInstruction));
    end;
    
    S.WriteBuffer(Lines[0], CodeCount * SizeOf(Integer)); 
    S.WriteBuffer(Cols[0], CodeCount * SizeOf(Integer)); 
  end;

  i := VarNames.Count;
  S.WriteBuffer(i, SizeOf(Integer));
  for i := 0 to VarNames.Count - 1 do WriteBinaryString(S, VarNames[i]);

  i := LocalNames.Count;
  S.WriteBuffer(i, SizeOf(Integer));
  for i := 0 to LocalNames.Count - 1 do WriteBinaryString(S, LocalNames[i]);

  i := Constants.Count;
  S.WriteBuffer(i, SizeOf(Integer));
  
  for i := 0 to Constants.Count - 1 do
  begin
    Val := Constants[i];
    
    if not (Val.DataType in [dtNumeric, dtString, dtBoolean, dtNull, dtFunction, dtClassDef]) then
       raise Exception.Create('Fatal: Terdapat konstanta objek dinamis yang tak dapat diserialisasi ke Bytecode!');

    B := Byte(Val.DataType);
    S.WriteBuffer(B, SizeOf(Byte)); 

    case Val.DataType of
      dtNumeric: S.WriteBuffer(Val.NumVal, SizeOf(Double));
      dtString:
        begin
          if Obfuscate then
          begin
            // ✅ FASE 0.4: rename dari AES_EncryptString
            EncStr := ObfuscateString(Val.StrVal, BytecodeObfuscationKey);          
            WriteBinaryString(S, EncStr);
          end
          else
            WriteBinaryString(S, Val.StrVal);
        end;
      dtBoolean: S.WriteBuffer(Val.BoolVal, SizeOf(Boolean));
      dtNull:    ; 
      dtFunction:
        begin
          Func := Val.FuncVal;
          WriteBinaryString(S, Func.Name);
          j := Length(Func.Params);
          S.WriteBuffer(j, SizeOf(Integer));
          for j := 0 to High(Func.Params) do 
          begin
            WriteBinaryString(S, Func.Params[j].Name);
            B := Byte(Assigned(Func.Params[j].DefaultChunk));
            S.WriteBuffer(B, SizeOf(Byte));
            if B = 1 then Func.Params[j].DefaultChunk.SaveToStream(S, Obfuscate);
          end;
          Func.Chunk.SaveToStream(S, Obfuscate); 
        end;
      dtClassDef:
        begin
          WriteBinaryString(S, Val.ClassDefVal.Name);
          B := Byte(Val.ClassDefVal.Kind);
          S.WriteBuffer(B, SizeOf(Byte));
          j := Val.ClassDefVal.Fields.Count;
          S.WriteBuffer(j, SizeOf(Integer));
          for j := 0 to Val.ClassDefVal.Fields.Count - 1 do WriteBinaryString(S, Val.ClassDefVal.Fields[j]);
          
          j := Val.ClassDefVal.Methods.Count;
          S.WriteBuffer(j, SizeOf(Integer));
          for j := 0 to Val.ClassDefVal.Methods.Count - 1 do
          begin
            WriteBinaryString(S, Val.ClassDefVal.Methods.Keys[j]);
            Func := Val.ClassDefVal.Methods.Data[j];
            WriteBinaryString(S, Func.Name);
            m := Length(Func.Params);
            S.WriteBuffer(m, SizeOf(Integer));
            for m := 0 to High(Func.Params) do 
            begin
              WriteBinaryString(S, Func.Params[m].Name);
              B := Byte(Assigned(Func.Params[m].DefaultChunk));
              S.WriteBuffer(B, SizeOf(Byte));
              if B = 1 then Func.Params[m].DefaultChunk.SaveToStream(S, Obfuscate);
            end;
            Func.Chunk.SaveToStream(S, Obfuscate); 
          end;
        end;
    end;
  end;
end;

procedure TChunk.LoadFromStream(S: TStream; IsObfuscated: Boolean = False);
var
  i, j, m, Count: Integer;
  B: Byte; Val: TValue; 
  Num: Double; Str, MethName: string; 
  Bool: Boolean;
  Func: TVMFunction; 
  Def: TTypeDefinition;
  EncStr: string;   // ✨ PHASE 5: untuk decrypt
  
  procedure LoadFunctionParams(AFunc: TVMFunction);
  var 
    PIdx, PCount: Integer; 
    B: Byte;
  begin
    S.ReadBuffer(PCount, SizeOf(Integer));
    
    if (PCount < 0) or (PCount > 100000) then 
    begin
      errMSG.callerror(72, 'LoadFromStream (Korupsi Jumlah Parameter)', errMSG.xrow, errMSG.xcol); 
      raise Exception.Create('Fatal: Stream Corrupted');
    end;

    if Int64(PCount) > (S.Size - S.Position) then
    begin
      errMSG.callerror(119, 'LoadFromStream (Bytecode EOF prematur)', errMSG.xrow, errMSG.xcol);
      raise Exception.Create('Fatal: Stream EOF');
    end;
 
    SetLength(AFunc.Params, PCount);
    for PIdx := 0 to PCount - 1 do 
    begin
      AFunc.Params[PIdx].Name := ReadBinaryString(S);
      S.ReadBuffer(B, SizeOf(Byte));
      
      if B = 1 then
      begin
        AFunc.Params[PIdx].DefaultChunk := TChunk.Create;
        AFunc.Params[PIdx].DefaultChunk.LoadFromStream(S, IsObfuscated);   // ✨ propagate
      end else 
        AFunc.Params[PIdx].DefaultChunk := nil;
    end;
  end;
    
begin
  CodeCount := 0; 
  SetLength(Code, 0); 
  SetLength(Lines, 0);
  SetLength(Cols, 0);
  SetLength(FInlineCaches, 0); 

  Constants.Clear; VarNames.Clear; LocalNames.Clear; 
  
  S.ReadBuffer(CodeCount, SizeOf(Integer));
  if (CodeCount < 0) or (CodeCount > 10000000) then 
  begin
    errMSG.callerror(69,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
    raise Exception.Create('Fatal: Stream Corrupted');
  end;
 
  if Int64(CodeCount) * SizeOf(TInstruction) > (S.Size - S.Position) then
  begin
    errMSG.callerror(119,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
    raise Exception.Create('Fatal: Stream EOF');
  end;

  if CodeCount > 0 then
  begin
    SetLength(Code, CodeCount);
    SetLength(Lines, CodeCount); 
    SetLength(Cols, CodeCount); 
    SetLength(FInlineCaches, CodeCount); 
    
    S.ReadBuffer(Code[0], CodeCount * SizeOf(TInstruction));
    S.ReadBuffer(Lines[0], CodeCount * SizeOf(Integer)); 
    S.ReadBuffer(Cols[0], CodeCount * SizeOf(Integer));

    for i := 0 to CodeCount - 1 do
    begin
      Code[i].CacheIdx     := -1;
      Code[i].CacheTypeDef := nil;
      Code[i].GlobalCache  := nil;   // ✨ PHASE 2
      Code[i].TypeFeedback := 0;     // ✨ PHASE 5
      Code[i].HitCount     := 0;     // ✨ PHASE 5
    end;
  end;

  S.ReadBuffer(Count, SizeOf(Integer)); 
  if (Count < 0) or (Count > 5000000) then 
  begin
    errMSG.callerror(70, 'TChunk.LoadFromStream (Korupsi Jumlah Variabel)', errMSG.xrow, errMSG.xcol); 
    raise Exception.Create('Fatal: Stream Corrupted');
  end;

  if Count > 0 then
    for i := 0 to Count - 1 do VarNames.Add(ReadBinaryString(S)); 

  S.ReadBuffer(Count, SizeOf(Integer));
  if (Count < 0) or (Count > 5000000) then
  begin
    errMSG.callerror(71, 'TChunk.LoadFromStream (Korupsi Jumlah LocalNames)', errMSG.xrow, errMSG.xcol);
    raise Exception.Create('Fatal: Stream Corrupted');
  end;

  if Count > 0 then
    for i := 0 to Count - 1 do LocalNames.Add(ReadBinaryString(S));

  S.ReadBuffer(Count, SizeOf(Integer));
  if (Count < 0) or (Count > 5000000) then 
  begin
    errMSG.callerror(70,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
    raise Exception.Create('Fatal: Stream Corrupted');
  end;
    
  if Int64(Count) > (S.Size - S.Position) then
  begin
    errMSG.callerror(119,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
    raise Exception.Create('Fatal: Stream Corrupted');
  end;

  for i := 0 to Count - 1 do
  begin
    S.ReadBuffer(B, SizeOf(Byte));
    case TDataType(B) of
      dtNumeric: begin S.ReadBuffer(Num, SizeOf(Double)); Val := TValue.CreateNum(Num); end;
      dtString:
        begin
          if IsObfuscated then
          begin
            EncStr := ReadBinaryString(S);
            // ✅ FASE 0.4: rename dari AES_DecryptString
            Val := TValue.CreateStr(DeobfuscateString(EncStr, BytecodeObfuscationKey));          
          end
          else
          begin
            Str := ReadBinaryString(S);
            Val := TValue.CreateStr(Str);
          end;
        end;
      dtBoolean: begin S.ReadBuffer(Bool, SizeOf(Boolean)); Val := TValue.CreateBool(Bool); end;
      dtNull:    Val := TValue.CreateNull;
      dtFunction:
        begin
          Func := TVMFunction.Create; 
          try
            Func.Name := ReadBinaryString(S);
            LoadFunctionParams(Func);
            Func.Chunk := TChunk.Create; 
            Func.Chunk.LoadFromStream(S, IsObfuscated);   // ✨ propagate
            Val := TValue.CreateFunc(Func);
          finally
            Func.Release; 
          end;
        end;
      dtClassDef:
        begin
          Str := ReadBinaryString(S);
          S.ReadBuffer(B, SizeOf(Byte));
          Def := TTypeDefinition.Create(Str, TTypeKind(B));

          try
            S.ReadBuffer(j, SizeOf(Integer));
            if (j < 0) or (j > 100000) then 
            begin 
              errMSG.callerror(73,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
              raise Exception.Create('Fatal: Stream Corrupted');
            end;
            if Int64(j) * 4 > (S.Size - S.Position) then 
            begin 
              errMSG.callerror(119,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol);
              raise Exception.Create('Fatal: Stream Corrupted');
            end;
               
            for m := 0 to j - 1 do Def.Fields.Add(ReadBinaryString(S));

            S.ReadBuffer(j, SizeOf(Integer));
            if (j < 0) or (j > 100000) then 
            begin
              errMSG.callerror(74,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
              raise Exception.Create('Fatal: Stream Corrupted');
            end;
            
            for m := 0 to j - 1 do
            begin
              MethName := ReadBinaryString(S);
              Func := TVMFunction.Create; 
              try
                Func.Name := ReadBinaryString(S);
                LoadFunctionParams(Func);
                Func.Chunk := TChunk.Create; 
                Func.Chunk.LoadFromStream(S, IsObfuscated);   // ✨ propagate
                
                Def.Methods.Add(MethName, Func);
                Func.Retain; 
              finally
                Func.Release; 
              end;
            end;
            Val := TValue.CreateClassDef(Def);
          finally
            Def.Release; 
          end;
        end;
      else
      begin
        errMSG.callerror(76,'TChunk.LoadFromStream',errMSG.xrow,errMSG.xcol); 
        raise Exception.Create('Fatal: Stream Corrupted');
      end;
    end;
    Constants.Add(Val);
  end;
end;

procedure TChunk.SaveToFile(const FileName: string; Obfuscate: Boolean = False);
var 
  FS: TFileStream;
  Header: record
    Magic: array[0..3] of AnsiChar;
    Version: Integer;
    Flags: Cardinal;
    Timestamp: QWord;
    SourceHash: Cardinal;
  end;
  SourceHashVal: Cardinal;
  i: Integer;
begin
  SourceHashVal := 2166136261;
  if SourceFile <> '' then
    for i := 1 to Length(SourceFile) do
      SourceHashVal := (SourceHashVal xor Cardinal(Ord(SourceFile[i]))) * Cardinal(16777619);
  
  FS := TFileStream.Create(FileName, fmCreate);
  try
    Move(PSCK_MAGIC, Header.Magic, SizeOf(PSCK_MAGIC));
    Header.Version := PSCK_VERSION_CURRENT;
    
    // ✨ PHASE 5: set flag obfuscate
    if Obfuscate then
      Header.Flags := PSCK_FLAG_OBFUSCATED
    else
      Header.Flags := 0;
      
    Header.Timestamp := GetTickCount64;
    Header.SourceHash := SourceHashVal;
    
    FS.WriteBuffer(Header, SizeOf(Header));
    SaveToStream(FS, Obfuscate);   // ✨ pass parameter
  finally 
    FS.Free; 
  end;
end;

procedure TChunk.LoadFromFile(const FileName: string);
var
  FS: TFileStream; 
  First4: array[0..3] of AnsiChar;
  Vers: Integer;
  Flags: Cardinal;
  Timestamp: QWord;
  SourceHash: Cardinal;
  OldMagicLen, OldVers: Integer;
  IsLegacy: Boolean;
  IsObfuscated: Boolean;   // ✨ PHASE 5
begin
  FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    FS.ReadBuffer(First4, 4);
    
    IsLegacy := False;
    IsObfuscated := False;
    OldMagicLen := PLongInt(@First4)^;
    
    if OldMagicLen = 4 then
    begin
      // Legacy v1: length-prefixed "PSCK"
      FS.Position := 0;
      if ReadBinaryString(FS) = 'PSCK' then
      begin
        FS.ReadBuffer(OldVers, SizeOf(Integer));
        if OldVers = 1 then
          IsLegacy := True
        else
          raise EScriptFatalError.CreateFmt('Bytecode version %d tidak didukung', [OldVers]);
      end;
    end;
    
    if not IsLegacy then
    begin
      // v2/v3: raw magic
      FS.Position := 0;
      FS.ReadBuffer(First4, 4);
      if string(First4) <> 'PSCK' then
        raise EScriptFatalError.Create('Fatal: Invalid Magic Header (bukan file PSCK)');
      
      FS.ReadBuffer(Vers, SizeOf(Integer));
      if (Vers < PSCK_VERSION_MIN_SUPPORTED) or (Vers > PSCK_VERSION_CURRENT) then
        raise EScriptFatalError.CreateFmt(
          'Bytecode version %d tidak didukung (support: %d..%d)',
          [Vers, PSCK_VERSION_MIN_SUPPORTED, PSCK_VERSION_CURRENT]);
      
      FS.ReadBuffer(Flags, SizeOf(Cardinal));
      FS.ReadBuffer(Timestamp, SizeOf(QWord));
      FS.ReadBuffer(SourceHash, SizeOf(Cardinal));
      
      // ✨ PHASE 5: baca flag obfuscate
      IsObfuscated := (Flags and PSCK_FLAG_OBFUSCATED) <> 0;
    end
    else
    begin
      // Legacy: skip header (length + "PSCK" + version)
      FS.Position := 4 + 4 + SizeOf(Integer);
    end;
    
    LoadFromStream(FS, IsObfuscated);   // ✨ pass parameter
  finally 
    FS.Free; 
  end;
end;

procedure TChunk.OptimizeBytecode;
var
  i, TargetIP, NextIP, JumpDepth, WriteIdx: Integer;
  OldToNew: array of Integer;
  NewCode: array of TInstruction;
  NewLines, NewCols: array of Integer;
  NewCaches: array of TInlineCache;
  IsDead, IsJumpTarget: array of Boolean;
  ValA, ValB, ResVal: TValue;
  MathOp, RelOp, Changed: Boolean;
  j: Integer;
begin
  if CodeCount = 0 then Exit;

  SetLength(OldToNew, CodeCount + 1);
  SetLength(IsDead, CodeCount);
  SetLength(IsJumpTarget, CodeCount);
  
  try
    repeat
      Changed := False;
      
      // ==========================================
      // 1: Operasi Memori Super-Cepat (Pembersihan Menganggur)
      // ==========================================
      if CodeCount > 0 then
      begin
        FillChar(IsDead[0], CodeCount * SizeOf(Boolean), 0);
        FillChar(IsJumpTarget[0], CodeCount * SizeOf(Boolean), 0);
      end;

      // 2. Pre-calculate Jump Targets (PERBAIKAN: Abaikan instruksi yang sudah dead)
      for i := 0 to CodeCount - 1 do
      begin
        if not IsDead[i] then
        begin
          if Code[i].OpCode in [opcJump, opcJumpIfFalse, opcTryBegin,
                             opcJumpIfNull, opcJumpIfNotNull] then
          begin
            TargetIP := i + 1 + Code[i].Operand;
            if (TargetIP >= 0) and (TargetIP <= CodeCount) then
            begin
              if TargetIP < CodeCount then
                IsJumpTarget[TargetIP] := True;
            end;
          end
          else if (Code[i].OpCode = opcForLoopCond) or 
                  (Code[i].OpCode = opcForLoopCondDown) then
          begin
            // ✅ FIX BUG-A + TAHAP C: keduanya pakai Operand3 sebagai jump offset
            TargetIP := i + 1 + Code[i].Operand3;
            if (TargetIP >= 0) and (TargetIP <= CodeCount) then
            begin
              if TargetIP < CodeCount then
                IsJumpTarget[TargetIP] := True;
            end;
          end;
        end;
      end;

      // ==========================================
      // 3: Batas Iterasi Mencakup Seluruh Baris Bytecode
      // ==========================================
      i := 0;
      while i < CodeCount do 
      begin
        if IsDead[i] then 
        begin
          Inc(i); Continue;
        end;

        // Trik 1: Useless Jump
        if (Code[i].OpCode = opcJump) and (Code[i].Operand = 0) then
        begin
           IsDead[i] := True;
           Changed := True;
           Inc(i); Continue;
        end;

        // Trik 2: Jump to Return/Halt 
        if Code[i].OpCode = opcJump then
        begin
           TargetIP := i + 1 + Code[i].Operand;
           if (TargetIP >= 0) and (TargetIP < CodeCount) and not IsDead[TargetIP] then
           begin
             if Code[TargetIP].OpCode = opcReturn then
             begin
               Code[i].OpCode := opcReturn;
               Code[i].Operand := 0;
               Changed := True;
             end else 
             if Code[TargetIP].OpCode = opcHalt then
             begin
               Code[i].OpCode := opcHalt;
               Code[i].Operand := 0;
               Changed := True;
             end;
           end;
        end;

        // Trik 3: Load -> Pop
        if ((Code[i].OpCode = opcGetLocal)  or (Code[i].OpCode = opcGetGlobal) or
            (Code[i].OpCode = opcConstant) or (Code[i].OpCode = opcNull) or
            (Code[i].OpCode = opcTrue)     or (Code[i].OpCode = opcFalse)) and
           (i + 1 < CodeCount) and (Code[i+1].OpCode = opcPop) then
        begin
          if not IsJumpTarget[i+1] then
          begin
            IsDead[i] := True;
            IsDead[i+1] := True;
            Changed := True;
            Inc(i, 2); Continue;
          end;
        end;

        // Trik 4: Unary Constant Folding
        if (Code[i].OpCode = opcConstant) and (i + 1 < CodeCount) and 
           (Code[i+1].OpCode in [opcNot, opcNegate]) then
        begin
           if not IsJumpTarget[i+1] then
           begin
              ValA := Constants[Code[i].Operand];
              ResVal := nil;
              try
                if (Code[i+1].OpCode = opcNot) then
                  ResVal := TValue.CreateBool(not ValA.IsTrue)
                else if (Code[i+1].OpCode = opcNegate) and (ValA.DataType = dtNumeric) then
                  ResVal := TValue.CreateNum(-ValA.NumVal);
                  
                if Assigned(ResVal) then
                begin
                   IsDead[i] := True;
                   Code[i+1].OpCode := opcConstant;
                   Code[i+1].Operand := AddConstant(ResVal);
                   Changed := True;
                   Inc(i, 2); Continue;
                end;
              except
              end;
           end;
        end;

        // Trik 5: Dup -> Set -> Pop
        if (Code[i].OpCode = opcDup) and (i + 2 < CodeCount) and
           ((Code[i+1].OpCode = opcSetLocal) or (Code[i+1].OpCode = opcSetGlobal)) and
           (Code[i+2].OpCode = opcPop) then
        begin
          if not IsJumpTarget[i+1] and not IsJumpTarget[i+2] then 
          begin
            IsDead[i] := True;   
            IsDead[i+2] := True; 
            Changed := True;
            Inc(i, 3); Continue;
          end;
        end;

        if (Code[i].OpCode = opcGetLocal) and (i + 3 < CodeCount) then
        begin
          if not IsJumpTarget[i+1] and not IsJumpTarget[i+2] and not IsJumpTarget[i+3] then
          begin
            // Pastikan GetLocal/SetLocal sama index
            if (Code[i+1].OpCode = opcConstant) and 
               (Code[i+2].OpCode in [opcAdd, opcSub]) and
               (Code[i+3].OpCode = opcSetLocal) and
               (Code[i+3].Operand = Code[i].Operand) then
            begin
              // Cek constant == 1
              ValA := Constants[Code[i+1].Operand];
              if (ValA.DataType = dtNumeric) and 
                 (Abs(ValA.NumVal - 1.0) < 1E-12) then
              begin
                // Kolaps 4 instruksi → 1
                IsDead[i]   := True;
                IsDead[i+1] := True;
                IsDead[i+2] := True;
                
                if Code[i+2].OpCode = opcAdd then
                  Code[i+3].OpCode := opcIncrLocal
                else
                  Code[i+3].OpCode := opcDecrLocal;
                
                Code[i+3].Operand  := Code[i].Operand;
                Code[i+3].Operand2 := 0;
                
                Changed := True;
                Inc(i, 4);
                Continue;
              end;
            end;
          end;
        end;
        
        // Trik 6: Binary Constant Folding
        if (Code[i].OpCode = opcConstant) and (i + 2 < CodeCount) and 
           (Code[i+1].OpCode = opcConstant) then
        begin
          if not IsJumpTarget[i+1] and not IsJumpTarget[i+2] then 
          begin
            MathOp := Code[i+2].OpCode in [opcAdd, opcSub, opcMul, opcDiv, opcMod];
            RelOp  := Code[i+2].OpCode in [opcEqual, opcNotEqual, opcLess, opcGreater, opcLessEq, opcGreaterEq];
            
            if MathOp or RelOp then
            begin
              ValA := Constants[Code[i].Operand];
              ValB := Constants[Code[i+1].Operand];
              ResVal := nil;
              
              try
                if MathOp and (ValA.DataType = dtNumeric) and (ValB.DataType = dtNumeric) then
                begin
                  case Code[i+2].OpCode of
                    opcAdd: ResVal := TValue.CreateNum(ValA.NumVal + ValB.NumVal);
                    opcSub: ResVal := TValue.CreateNum(ValA.NumVal - ValB.NumVal);
                    opcMul: ResVal := TValue.CreateNum(ValA.NumVal * ValB.NumVal);
                    opcDiv: if ValB.NumVal <> 0 then ResVal := TValue.CreateNum(ValA.NumVal / ValB.NumVal);
                    opcMod: if ValB.NumVal <> 0 then ResVal := TValue.CreateNum(ValA.NumVal - (ValB.NumVal * math.Floor(ValA.NumVal / ValB.NumVal)));
                  end;
                end else 
                if (Code[i+2].OpCode = opcAdd) and (ValA.DataType = dtString) and (ValB.DataType = dtString) then
                  ResVal := TValue.CreateStr(ValA.StrVal + ValB.StrVal)
                else if RelOp then
                begin
                  if (ValA.DataType = dtNumeric) and (ValB.DataType = dtNumeric) then
                  begin
                    case Code[i+2].OpCode of
                      opcEqual:     ResVal := TValue.CreateBool(ValA.NumVal = ValB.NumVal);
                      opcNotEqual:  ResVal := TValue.CreateBool(ValA.NumVal <> ValB.NumVal);
                      opcLess:      ResVal := TValue.CreateBool(ValA.NumVal < ValB.NumVal);
                      opcGreater:   ResVal := TValue.CreateBool(ValA.NumVal > ValB.NumVal);
                      opcLessEq:    ResVal := TValue.CreateBool(ValA.NumVal <= ValB.NumVal);
                      opcGreaterEq: ResVal := TValue.CreateBool(ValA.NumVal >= ValB.NumVal);
                    end;
                  end else 
                  if (ValA.DataType = dtString) and (ValB.DataType = dtString) then
                  begin
                    case Code[i+2].OpCode of
                      opcEqual:     ResVal := TValue.CreateBool(ValA.StrVal = ValB.StrVal);
                      opcNotEqual:  ResVal := TValue.CreateBool(ValA.StrVal <> ValB.StrVal);
                      opcLess:      ResVal := TValue.CreateBool(ValA.StrVal < ValB.StrVal);
                      opcGreater:   ResVal := TValue.CreateBool(ValA.StrVal > ValB.StrVal);
                      opcLessEq:    ResVal := TValue.CreateBool(ValA.StrVal <= ValB.StrVal);
                      opcGreaterEq: ResVal := TValue.CreateBool(ValA.StrVal >= ValB.StrVal);
                    end;
                  end;
                end;
                
                if Assigned(ResVal) then
                begin
                  IsDead[i] := True;
                  IsDead[i+1] := True;
                  Code[i+2].OpCode := opcConstant;
                  Code[i+2].Operand := AddConstant(ResVal); 
                  Changed := True;
                  Inc(i, 3); Continue;
                end;
              except
              end;
            end;
          end;
        end;
        Inc(i);
      end;
      
      // 4. Unreachable Code Elimination
      for i := 0 to CodeCount - 2 do
      begin
        if (not IsDead[i]) and ((Code[i].OpCode = opcReturn) or (Code[i].OpCode = opcHalt) or (Code[i].OpCode = opcJump)) then
        begin
          j := i + 1;
          while (j < CodeCount) and (not IsJumpTarget[j]) do 
          begin
            if not IsDead[j] then Changed := True;
            IsDead[j] := True;
            Inc(j);
          end;
        end;
      end;

      if Changed then
      begin
        // PERBAIKAN: Alokasikan array penampung hanya jika ada perubahan
        SetLength(OldToNew, CodeCount + 1);  // ✅ Alokasi hanya saat perlu
        
        SetLength(NewCode, CodeCount);
        SetLength(NewLines, CodeCount);
        SetLength(NewCols, CodeCount);
        SetLength(NewCaches, CodeCount); // <-- PERBAIKAN: Alokasi memori sinkron dengan instruksi

        WriteIdx := 0;
        for i := 0 to CodeCount - 1 do
        begin
          OldToNew[i] := WriteIdx; 
          if not IsDead[i] then
          begin
            NewCode[WriteIdx] := Code[i];
            NewLines[WriteIdx] := Lines[i];
            NewCols[WriteIdx] := Cols[i]; 
            NewCaches[WriteIdx] := FInlineCaches[i]; // <-- PERBAIKAN: Sinkronisasi pemindahan data cache
            Inc(WriteIdx);
          end;
        end;
        OldToNew[CodeCount] := WriteIdx;

        // 5. JUMP THREADING DENGAN OFFSET BARU
        for i := 0 to CodeCount - 1 do
        begin
          if not IsDead[i] then
          begin
            if Code[i].OpCode in [opcJump, opcJumpIfFalse, opcTryBegin,
                             opcJumpIfNull, opcJumpIfNotNull] then
            begin
              // ... (biarkan logika lama, tetap remap Operand) ...
              TargetIP := i + 1 + Code[i].Operand;
              JumpDepth := 0;
        
              while (TargetIP >= 0) and (TargetIP < CodeCount) and
                    (Code[TargetIP].OpCode = opcJump) and (not IsDead[TargetIP]) do
              begin
                if TargetIP = i then Break;
                Inc(JumpDepth);
                if JumpDepth > 10 then Break;
                NextIP := TargetIP + 1 + Code[TargetIP].Operand;
                if NextIP = TargetIP then Break;
                TargetIP := NextIP;
              end;
        
              if TargetIP > CodeCount then TargetIP := CodeCount;
              if TargetIP < 0 then TargetIP := 0;
        
              NewCode[OldToNew[i]].Operand := OldToNew[TargetIP] - OldToNew[i] - 1;
            end
            else if (Code[i].OpCode = opcForLoopCond) or
                    (Code[i].OpCode = opcForLoopCondDown) then
            begin
              // ✅ TAHAP C: remap Operand3 (offset exit loop)
              TargetIP := i + 1 + Code[i].Operand3;
            
              if TargetIP > CodeCount then TargetIP := CodeCount;
              if TargetIP < 0 then TargetIP := 0;
            
              NewCode[OldToNew[i]].Operand3 := OldToNew[TargetIP] - OldToNew[i] - 1;
            end;
          end;
        end;

        // ==========================================
        // 6. Lanjutan: Bulk-Memory Salin Array (0-Overhead)
        // PERBAIKAN: Proteksi batas WriteIdx > 0
        // ==========================================
        CodeCount := WriteIdx;
        if CodeCount > 0 then
        begin
          Move(NewCode[0], Code[0], CodeCount * SizeOf(TInstruction));
          Move(NewLines[0], Lines[0], CodeCount * SizeOf(Integer));
          Move(NewCols[0], Cols[0], CodeCount * SizeOf(Integer));
          Move(NewCaches[0], FInlineCaches[0], CodeCount * SizeOf(TInlineCache)); // <-- PERBAIKAN: Timpa data fisik memori cache
        end;      
      end;
      
    until not Changed; 

  finally
  end;
end;

procedure TChunk.AcquireUse;
begin
  InterlockedIncrement(FActiveUses);
end;

procedure TChunk.ReleaseUse;
begin
  InterlockedDecrement(FActiveUses);
end;

function TChunk.IsInUse: Boolean;
begin
  Result := InterlockedCompareExchange(FActiveUses, 0, 0) > 0;
end;

constructor TCompiler.Create;
begin
  FChunk := TChunk.Create;
  FBreakJumps := TObjectList.Create(True); 
  FContinueJumps := TObjectList.Create(True);
  FLoopLocalCounts := TIntList.Create; 
  
  FLocalCount := 0;
  FScopeDepth := 0;
  
  FLoopLockDepths := TIntList.Create;
  FCompLockDepth := 0;
  
  FLoopTryDepths := TIntList.Create; 
  FTryDepth := 0;
  FCompileDepth := 0;
  
  FDeferredNodes := TObjectList.Create(True);
  FLoopScopeDepths := TIntList.Create;
  
  // LOGIKA DIPERBAIKI: Back-up compiler aktif sebelumnya agar tidak korup oleh sub-kompilasi
  FPrevCompiler := ActiveCompiler; 
  ActiveCompiler := Self; 
  
  FPrevCompileTraceCallback := GenerateCompileTraceCallback;
  GenerateCompileTraceCallback := @Self.GenerateCompileTrace;

end;

destructor TCompiler.Destroy; 
begin
  if Assigned(GenerateCompileTraceCallback) and
     (TMethod(GenerateCompileTraceCallback).Data = Pointer(Self)) then
    GenerateCompileTraceCallback := FPrevCompileTraceCallback;
  
  // LOGIKA DIPERBAIKI: Pulihkan state ke compiler induk (bukan di-set ke nil secara membabi buta)
  if ActiveCompiler = Self then ActiveCompiler := FPrevCompiler;

  FLoopLocalCounts.Free; 
  FBreakJumps.Free;     
  FContinueJumps.Free;  
  if Assigned(FChunk) then FChunk.Free; 
  
  FLoopTryDepths.Free;
  FLoopLockDepths.Free;
  
  FDeferredNodes.Free;
  FLoopScopeDepths.Free;
  
  inherited;
end;

procedure TCompiler.CompileError(Code: Integer; const Msg: string; Node: TNode; IsStatement: Boolean);
begin
  errMSG.callerror(Code, Msg, Node.Line, Node.Col);
  
  // Penyeimbang Stack VM Otomatis saat Error
  if not IsStatement then
    FChunk.AddInstruction(opcNull); // Beri nilai ke parent expression agar tidak underflow
    
  raise ECompilerAbort.Create('Compile aborted'); // Keluar paksa dari seluruh rekursi kompilasi
end;

procedure TCompiler.BeginLoopTracking;
begin
  FLoopLocalCounts.Add(FLocalCount); 
  FLoopTryDepths.Add(FTryDepth);
  FLoopLockDepths.Add(FCompLockDepth); 
  FLoopScopeDepths.Add(FScopeDepth);
end;

procedure TCompiler.EndLoopTracking;
begin
  FLoopLocalCounts.Delete(FLoopLocalCounts.Count - 1); 
  FLoopTryDepths.Delete(FLoopTryDepths.Count - 1);
  FLoopLockDepths.Delete(FLoopLockDepths.Count - 1); 
  FLoopScopeDepths.Delete(FLoopScopeDepths.Count - 1);
end;

procedure TCompiler.BeginScope;
begin
  Inc(FScopeDepth);
  // Tambahkan layer stack untuk menampung statemen defer pada scope kedalaman ini (Tidak otomatis free Node AST)
  FDeferredNodes.Add(TObjectList.Create(False)); 
end;

procedure TCompiler.EndScope(KeepResult: Boolean = False);
var 
  PopCount, j: Integer;
  DefList: TObjectList;
begin
  // --- 1. EKSEKUSI DEFER (LIFO) SEBELUM SCOPE DIHANCURKAN ---
  if FDeferredNodes.Count > 0 then
  begin
    DefList := TObjectList(FDeferredNodes.Last);
    // Eksekusi dari yang terakhir dimasukkan (Last In First Out)
    for j := DefList.Count - 1 downto 0 do
    begin
      Compile(TNode(DefList[j]), True);
    end;
    FDeferredNodes.Delete(FDeferredNodes.Count - 1);
  end;

  // --- 2. PEMBERSIHAN LOKAL STACK (Kode Asli VM Anda) ---
  PopCount := 0;
  while (FLocalCount > 0) and (FLocals[FLocalCount - 1].Depth = FScopeDepth) do
  begin
    Dec(FLocalCount);
    Inc(PopCount);
  end;
  
  Dec(FScopeDepth);

  if PopCount > 0 then
  begin
    if KeepResult then
      FChunk.AddInstruction(opcPopLocalsKeepTop, PopCount)
    else
      FChunk.AddInstruction(opcPopLocals, PopCount); 
  end;
end;

procedure TCompiler.AddLocal(const Name: string; AIsConst: Boolean = False);
var
  i: Integer;
  Line, Col: Integer;
begin
  // PERBAIKAN: Gunakan posisi dari FChunk yang sudah di-set sebelum kompilasi
  Line := FChunk.CurrentLine;
  Col := FChunk.CurrentCol;
  
  // Cek double declaration di scope yang sama
  for i := FLocalCount - 1 downto 0 do
  begin
    if (FLocals[i].Name = Name) and (FLocals[i].Depth = FScopeDepth) then
    begin
      // Gunakan posisi yang sudah di-capture
      errMSG.callerror(9, 'Identifier "' + Name + '" sudah dideklarasikan sebelumnya', Line, Col);
      Exit;
    end;
  end;
  
  if FLocalCount >= STACK_MAX then
  begin
    errMSG.callerror(79,'TCompiler.AddLocal',FChunk.CurrentLine, FChunk.CurrentCol);
    Exit;
  end;
    
  FLocals[FLocalCount].Name := Name;
  FLocals[FLocalCount].Depth := FScopeDepth;
  FLocals[FLocalCount].IsConst := AIsConst;
  
  while FChunk.LocalNames.Count <= FLocalCount do
    FChunk.LocalNames.Add('');
    
  FChunk.LocalNames[FLocalCount] := Name;
  
  Inc(FLocalCount);
end;

function TCompiler.ResolveLocal(const Name: string): Integer;
var 
  i: Integer;
begin
  // Cari dari yang paling baru dimasukkan (Shadowing support)
  for i := FLocalCount - 1 downto 0 do
  begin
    if FLocals[i].Name = Name then Exit(i); // Kembalikan indeks array-nya
  end;
  Result := -1; // -1 Berarti ini bukan lokal, melainkan Variabel Global
end;

procedure TCompiler.PatchLoopJumps(ContinueTarget: Integer);
var
  i, idx: Integer;
  CurrentBreaks, CurrentContinues: TIntList;
begin
  CurrentBreaks := TIntList(FBreakJumps.Last);
  for i := 0 to CurrentBreaks.Count - 1 do
  begin
    idx := CurrentBreaks[i];
    FChunk.Code[idx].Operand := FChunk.CodeCount - idx - 1;
  end;

  CurrentContinues := TIntList(FContinueJumps.Last);
  for i := 0 to CurrentContinues.Count - 1 do
  begin
    idx := CurrentContinues[i];
    FChunk.Code[idx].Operand := ContinueTarget - idx - 1;
  end;

  FBreakJumps.Delete(FBreakJumps.Count - 1);
  FContinueJumps.Delete(FContinueJumps.Count - 1);
end;

function TCompiler.HasActiveDefers: Boolean;
var i: Integer;
begin
  Result := False;
  for i := 0 to FDeferredNodes.Count - 1 do
    if TObjectList(FDeferredNodes[i]).Count > 0 then Exit(True);
end;

function TCompiler.GenerateCompileTrace: string;
var
  i, StartIdx: Integer;
  N: TNode;
  Desc: string;
begin
  Result := '=== Compile-Time Stack Trace ===' + #10;
  if FCompileDepth <= 0 then Exit(Result + '  (Trace Kosong)' + #10);

  StartIdx := 0;
  // Proteksi Memori: Batasi maksimal 15 frame terakhir jika rekursi terlalu dalam
  if FCompileDepth > 15 then 
  begin
    StartIdx := FCompileDepth - 15;
    Result := Result + '  ... (' + IntToStr(StartIdx) + ' frame AST sebelumnya disembunyikan)' + #10;
  end;

  for i := FCompileDepth - 1 downto StartIdx do
  begin
    N := FNodeStack[i];
    Desc := 'Ekspresi / Node Umum';
    
    if N is TFunctionNode then Desc := 'Deklarasi Fungsi "' + TFunctionNode(N).Name + '"'
    else if N is TClassDeclNode then Desc := 'Deklarasi Class/Record "' + TClassDeclNode(N).sClassName + '"'
    else if N is TWhileNode then Desc := 'Blok While Loop'
    else if N is TForNode then Desc := 'Blok For Loop'
    else if N is TForEachNode then Desc := 'Blok For-In Loop'
    else if N is TIfNode then Desc := 'Blok If-Then-Else'
    else if N is TFunctionCallNode then Desc := 'Pemanggilan Fungsi'
    else if N is TMethodCallNode then Desc := 'Pemanggilan Method "' + TMethodCallNode(N).sMethodName + '"'
    else if N is TAssignmentNode then Desc := 'Assignment Variabel "' + TAssignmentNode(N).TargetName + '"'
    else if N is TBinaryOpNode then Desc := 'Operasi Matematika/Logika'
    else if N is TBlockNode then Desc := 'Blok Scope (Begin..End)'
    else if N is TReturnNode then Desc := 'Statement Return'
    else if N is TTryCatchNode then Desc := 'Blok Try-Catch-Finally'
    else if N is TDeferNode then Desc := 'Statement Defer'
    else if N is TYieldNode then Desc := 'Coroutine Yield'
    else if N is TLockNode then Desc := 'Blok Sinkronisasi (Lock)'
    else if N is TImportExprNode then Desc := 'Fase Impor Modul'
    else if N is TListComprehensionNode then Desc := 'Evaluasi List Comprehension';
    
    Result := Result + ' -> Memproses ' + Desc + ' (Baris ' + IntToStr(N.Line) + ')' + #10;
  end;
end;

function TCompiler.TryEmitSumArrayIndex(AssignNode: TAssignmentNode; 
  SumLocalIdx: Integer; out Emitted: Boolean): Boolean;
var
  BinOp: TBinaryOpNode;
  ArrAccess: TArrayAccessNode;
  LeftVar, ArrVar, IVar: TVariableNode;
  IdxArr, IdxI, InstIdx: Integer;
begin
  Emitted := False;
  Result := False;
  
  if SumLocalIdx = -1 then Exit;
  if not (AssignNode.Expr is TBinaryOpNode) then Exit;
  
  BinOp := TBinaryOpNode(AssignNode.Expr);
  if BinOp.Op <> opAdd then Exit;
  if not (BinOp.Left is TVariableNode) then Exit;
  
  LeftVar := TVariableNode(BinOp.Left);
  if LeftVar.VarName <> AssignNode.TargetName then Exit;
  if not (BinOp.Right is TArrayAccessNode) then Exit;
  
  ArrAccess := TArrayAccessNode(BinOp.Right);
  if not (ArrAccess.FTarget is TVariableNode) then Exit;
  if not (ArrAccess.FIndexExpr is TVariableNode) then Exit;
  
  ArrVar := TVariableNode(ArrAccess.FTarget);
  IVar := TVariableNode(ArrAccess.FIndexExpr);
  
  IdxArr := ResolveLocal(ArrVar.VarName);
  IdxI := ResolveLocal(IVar.VarName);
  
  if (IdxArr = -1) or (IdxI = -1) then Exit;
  
  // ✅ Emit superinstruction
  InstIdx := FChunk.AddInstruction(opcSumArrayIndex, SumLocalIdx, IdxArr);
  FChunk.Code[InstIdx].Operand3 := IdxI;
  
  Emitted := True;
  Result := True;
end;

function TCompiler.TryEmitAddLocalLocal(AssignNode: TAssignmentNode;
    TargetLocalIdx: Integer;out Emitted: Boolean): Boolean;
var
  BinOp: TBinaryOpNode;
  LeftVar, RightVar: TVariableNode;
  SrcLocalIdx, InstIdx, SubOp: Integer;
  OpMatch: Boolean;
  RightVarName: string;
begin
  Emitted := False;
  Result := False;
  
  if TargetLocalIdx = -1 then Exit;
  
  // ✅ Dua pattern yang didukung:
  //   Pattern 1: `x := x + y`  → Expr = TBinaryOpNode(x, opAdd, y)
  //   Pattern 2: `x += y`      → Expr = TVariableNode(y), OpAssign = '+'
  
  if AssignNode.Expr is TBinaryOpNode then
  begin
    BinOp := TBinaryOpNode(AssignNode.Expr);
    
    OpMatch := True;
    case BinOp.Op of
      opAdd: SubOp := 0;
      opSub: SubOp := 1;
      opMul: SubOp := 2;
      opDiv: SubOp := 3;
      opMod: SubOp := 4;
    else
      OpMatch := False;
      SubOp := 0;
    end;
    if not OpMatch then Exit;
    
    if not (BinOp.Left is TVariableNode) then Exit;
    LeftVar := TVariableNode(BinOp.Left);
    if LeftVar.VarName <> AssignNode.TargetName then Exit;
    
    if not (BinOp.Right is TVariableNode) then Exit;
    RightVar := TVariableNode(BinOp.Right);
    RightVarName := RightVar.VarName;
  end
  else if AssignNode.Expr is TVariableNode then
  begin
    // ✅ Pattern 2 (BARU): compound assignment `x += y` dengan y = variabel
    case AssignNode.OpAssign of
      '+': SubOp := 0;
      '-': SubOp := 1;
      '*': SubOp := 2;
      '/': SubOp := 3;
      '%': SubOp := 4;
    else
      Exit;
    end;
    
    RightVar := TVariableNode(AssignNode.Expr);
    RightVarName := RightVar.VarName;
  end
  else
    Exit;
  
  SrcLocalIdx := ResolveLocal(RightVarName);
  if SrcLocalIdx = -1 then Exit;
  
  InstIdx := FChunk.AddInstruction(opcAddLocalLocal, TargetLocalIdx, SrcLocalIdx);
  FChunk.Code[InstIdx].Operand3 := SubOp;
  
  Emitted := True;
  Result := True;
end;

function TCompiler.TryEmitIncrGlobal(AssignNode: TAssignmentNode;
    TargetLocalIdx: Integer; out Emitted: Boolean): Boolean;
var
  Lit: TLiteralNode;
  NegVal: TValue;
  ConstIdx: Integer;
begin
  Emitted := False;
  Result := False;
  
  // Hanya global — local sudah punya opcIncrLocal
  if TargetLocalIdx <> -1 then Exit;
  
  // OpAssign harus '+' atau '-'
  if (AssignNode.OpAssign <> '+') and (AssignNode.OpAssign <> '-') then Exit;
  
  // RHS harus literal numeric
  if not (AssignNode.Expr is TLiteralNode) then Exit;
  Lit := TLiteralNode(AssignNode.Expr);
  if Lit.Val.DataType <> dtNumeric then Exit;
  
  // Special case: +1 / -1
  if SameValue(Lit.Val.NumVal, 1.0, 1E-15) then
  begin
    if AssignNode.OpAssign = '+' then
      FChunk.AddInstruction(opcIncrGlobal, 
        FChunk.AddVarName(AssignNode.TargetName))
    else
      FChunk.AddInstruction(opcDecrGlobal, 
        FChunk.AddVarName(AssignNode.TargetName));
    Emitted := True;
    Result := True;
    Exit;
  end;
  
  // General case: += N / -= N
  if AssignNode.OpAssign = '+' then
  begin
    ConstIdx := FChunk.AddConstant(Lit.Val.Clone);
    FChunk.AddInstruction(opcAddGlobalConst,
      FChunk.AddVarName(AssignNode.TargetName), ConstIdx);
    Emitted := True;
    Result := True;
  end
  else if AssignNode.OpAssign = '-' then
  begin
    NegVal := TValue.CreateNum(-Lit.Val.NumVal);
    try
      ConstIdx := FChunk.AddConstant(NegVal);   // takes ownership
    except
      NegVal.Free;
      raise;
    end;
    FChunk.AddInstruction(opcAddGlobalConst,
      FChunk.AddVarName(AssignNode.TargetName), ConstIdx);
    Emitted := True;
    Result := True;
  end;
end;

// Satu instruksi menggantikan 4 (GetLocal + Constant + Add + SetLocal).
function TCompiler.TryEmitAddLocalConst(AssignNode: TAssignmentNode;
    TargetLocalIdx: Integer; out Emitted: Boolean): Boolean;
var
  Lit: TLiteralNode;
  Delta: Integer;//ConstIdx
begin
  Emitted := False;
  Result := False;
  
  // Hanya local
  if TargetLocalIdx = -1 then Exit;
  
  // OpAssign harus '+' atau '-'
  if (AssignNode.OpAssign <> '+') and (AssignNode.OpAssign <> '-') then Exit;
  
  // RHS harus literal numeric
  if not (AssignNode.Expr is TLiteralNode) then Exit;
  Lit := TLiteralNode(AssignNode.Expr);
  if Lit.Val.DataType <> dtNumeric then Exit;
  
  // Delta: +N untuk '+', -N untuk '-'
  if AssignNode.OpAssign = '+' then
    Delta := FChunk.AddConstant(TValue.CreateNum(Lit.Val.NumVal))
  else
    Delta := FChunk.AddConstant(TValue.CreateNum(-Lit.Val.NumVal));
  
  FChunk.AddInstruction(opcAddLocalConst, TargetLocalIdx, Delta);
  Emitted := True;
  Result := True;
end;

procedure TCompiler.Compile(Node: TNode; IsStatement: Boolean = False);
var 
  JumpIfFalseIdx, JumpEndIdx, LoopStartIdx, OptCallJumpIdx, i: Integer;
  ContinueTarget, idx, JumpToNext: Integer; 
  JumpCatchIdx : integer;
  WasEmitted: Boolean; 
  Def: TTypeDefinition;         
  PushedValue: Boolean;
  CaseEndJumps: TIntList; 
  UniqueStr: string;
  SubComp: TCompiler;  
  VMFunc: TVMFunction; 
  ASTMethod: TFunctionNode; 
  HasSpread: Boolean;
  k: Integer; 
  HasStep: Boolean;
  StepInstIdx: Integer;
  ForIsDownto: Boolean;
  BodyHasTrailingReturn: Boolean;
  BodyBlock: TBlockNode;
  LastStmt: TNode;
  TypeConstIdx : integer;
  ExistingLoopVarIdx: Integer;
  LoopVarGlobalIdx: Integer;     // ← baru
  EndValueSlot: Integer;         // ← baru
  TopCheckIdx: Integer;     // v1.11.48
  IncLoopIdx: Integer;      // v1.11.48

  function CheckSpreadOperator(List: TObjectList): Boolean;
  var k: Integer;
  begin
    Result := False;
    if not Assigned(List) then Exit;
    for k := 0 to List.Count - 1 do
    begin
      if (TNode(List[k]) is TUnaryOpNode) and (TUnaryOpNode(List[k]).Op = '...') then
        Exit(True);
    end;
  end;
  
  procedure CompileSpreadElements(List: TObjectList);
  var k: Integer;
  begin
    FChunk.AddInstruction(opcBuildArray, 0); // Buat array akumulator argumen
    for k := 0 to List.Count - 1 do
    begin
      if (TNode(List[k]) is TUnaryOpNode) and (TUnaryOpNode(List[k]).Op = '...') then
      begin
        Compile(TUnaryOpNode(List[k]).Expr, False);
        FChunk.AddInstruction(opcAdd); // Gabungkan array spread ke akumulator
      end else
      begin
        Compile(TNode(List[k]), False);
        FChunk.AddInstruction(opcBuildArray, 1);
        FChunk.AddInstruction(opcAdd); // Push sebagai elemen tunggal
      end;
    end;
  end;

  procedure EmitLoopUnwind;
  var idxUnwind, iUnwind: Integer;
  begin
    // 1. UNWIND DEFER
    if FLoopScopeDepths.Count > 0 then
    begin
      for iUnwind := FDeferredNodes.Count - 1 downto FLoopScopeDepths.Last do
      begin
        for idxUnwind := TObjectList(FDeferredNodes[iUnwind]).Count - 1 downto 0 do
          Compile(TNode(TObjectList(FDeferredNodes[iUnwind])[idxUnwind]), True);
      end;
    end;
    // 2. UNWIND LOCALS
    if FLoopLocalCounts.Count > 0 then idxUnwind := FLocalCount - FLoopLocalCounts.Last else idxUnwind := 0;
    if idxUnwind > 0 then FChunk.AddInstruction(opcPopLocals, idxUnwind);
    // 3. UNWIND EXCEPTIONS
    if FLoopTryDepths.Count > 0 then
      for iUnwind := 1 to (FTryDepth - FLoopTryDepths.Last) do FChunk.AddInstruction(opcTryEnd);
    // 4. UNWIND LOCKS
    if FLoopLockDepths.Count > 0 then
      for iUnwind := 1 to (FCompLockDepth - FLoopLockDepths.Last) do FChunk.AddInstruction(opcUnlock);
  end;

  procedure CompileDefaultParams(FuncNode: TFunctionNode; VMFunc: TVMFunction);
  var
    idx: Integer;
    SubComp: TCompiler;
  begin
    for idx := 0 to High(FuncNode.Params) do
    begin
      if Assigned(FuncNode.Params[idx].DefaultExpr) then
      begin
        SubComp := TCompiler.Create;
        try
          SubComp.Compile(FuncNode.Params[idx].DefaultExpr, False);
          SubComp.Chunk.AddInstruction(opcReturn);
          VMFunc.Params[idx].DefaultChunk := SubComp.Chunk;
          SubComp.FChunk := nil;
        finally
          SubComp.Free;
        end;
      end else
        VMFunc.Params[idx].DefaultChunk := nil;
    end;
  end;

begin
  if Node = nil then Exit;
  if FCompileDepth >= MAX_CALL_STACK then
  begin
    CompileError(80, 'Max call stack exceeded', Node, IsStatement);
  end;
  
  FNodeStack[FCompileDepth] := Node; // Tulis ke array hanya setelah divalidasi aman
  Inc(FCompileDepth);
  
  try
      if Node.Line > 0 then
      begin
        FChunk.CurrentLine := Node.Line;
        FChunk.CurrentCol  := Node.Col; 
      end;
      
      PushedValue := True; 
    
      // --- COMPILASI LITERAL ---
      if Node is TLiteralNode then
        FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TLiteralNode(Node).Val.Clone))
      
      // --- COMPILASI VARIABEL (READ) ---
      else if Node is TVariableNode then
      begin
        idx := ResolveLocal(TVariableNode(Node).VarName);
        if idx <> -1 then
          FChunk.AddInstruction(opcGetLocal, idx) // Super cepat!
        else
          FChunk.AddInstruction(opcGetGlobal, FChunk.AddVarName(TVariableNode(Node).VarName));
      end
      
      // --- COMPILASI DEKLARASI VARIABEL (VAR/CONST) ---
      else if Node is TVarDeclNode then
      begin
        // PERBAIKAN: Cek double declaration di scope yang sama SEBELUM kompilasi
        if FScopeDepth > 0 then
        begin
          for i := FLocalCount - 1 downto 0 do
          begin
            if (FLocals[i].Name = TVarDeclNode(Node).VarName) and (FLocals[i].Depth = FScopeDepth) then
            begin
              // Gunakan posisi dari Node
              CompileError(9, 'Identifier "' + TVarDeclNode(Node).VarName + '" sudah dideklarasikan sebelumnya', Node, IsStatement);
            end;
          end;
        end;
        
        if not TVarDeclNode(Node).IsReferenced then 
        begin
          if TVarDeclNode(Node).Expr <> nil then 
            Compile(TVarDeclNode(Node).Expr, True);
          PushedValue := False;   // ✅
          Exit;
        end;
      
        if TVarDeclNode(Node).Expr <> nil then Compile(TVarDeclNode(Node).Expr, False)
        else FChunk.AddInstruction(opcNull);

        if FScopeDepth > 0 then
        begin
          if TVarDeclNode(Node).IsCaptured then
          begin
            // ✅ S-6: gunakan DefineOrReplace — captured var di loop body
            // harus fresh setiap iterasi, bukan error duplicate.
            if TVarDeclNode(Node).IsConst then
              FChunk.AddInstruction(
                opcDefineOrReplaceGlobal,
                FChunk.AddVarName(TVarDeclNode(Node).VarName), 1)
            else
              FChunk.AddInstruction(
                opcDefineOrReplaceGlobal,
                FChunk.AddVarName(TVarDeclNode(Node).VarName), 0);
          end else
          begin
            AddLocal(
              TVarDeclNode(Node).VarName,
              TVarDeclNode(Node).IsConst
            );
          end;
        
          PushedValue := False;
        end else
        begin
          // Top-level: tetap pakai DefineGlobal (executed once)
          if TVarDeclNode(Node).IsConst then
            FChunk.AddInstruction(
              opcDefineConstGlobal,
              FChunk.AddVarName(TVarDeclNode(Node).VarName)
            )
          else
            FChunk.AddInstruction(
              opcDefineGlobal,
              FChunk.AddVarName(TVarDeclNode(Node).VarName)
            );
        
          PushedValue := False;
        end;
      end
    
      // --- COMPILASI ASSIGNMENT ---
      else if Node is TAssignmentNode then
      begin
        idx := ResolveLocal(TAssignmentNode(Node).TargetName);
        
        if (idx <> -1) and FLocals[idx].IsConst then
        begin
          CompileError(10, 'Compile Error: Tidak dapat mengubah nilai konstanta lokal "' + TAssignmentNode(Node).TargetName + '"', Node, IsStatement);
        end;
      
        // ✨ PATCH D: Coba superinstruction dulu
        WasEmitted := False;
        if TryEmitSumArrayIndex(TAssignmentNode(Node), idx, WasEmitted) then
        begin
          PushedValue := False;
        end else 
        if TryEmitAddLocalLocal(TAssignmentNode(Node), idx, WasEmitted) then
        begin
          PushedValue := False;
        end else
        if TryEmitIncrGlobal(TAssignmentNode(Node), idx, WasEmitted) then
        begin
          PushedValue := False;
        end else
        if TryEmitAddLocalConst(TAssignmentNode(Node), idx, WasEmitted) then
        begin
          PushedValue := False;
        end else      
        
        begin
          // Fallback: kompilasi normal (logika asli)
          if (TAssignmentNode(Node).OpAssign <> '') and (TAssignmentNode(Node).OpAssign <> '=') then
          begin
            if idx <> -1 then
              FChunk.AddInstruction(opcGetLocal, idx)
            else
              FChunk.AddInstruction(opcGetGlobal, FChunk.AddVarName(TAssignmentNode(Node).TargetName));
      
            Compile(TAssignmentNode(Node).Expr, False); 
      
            case TAssignmentNode(Node).OpAssign of
              '+': FChunk.AddInstruction(opcAdd);
              '-': FChunk.AddInstruction(opcSub);
              '*': FChunk.AddInstruction(opcMul);
              '/': FChunk.AddInstruction(opcDiv);
              '%': FChunk.AddInstruction(opcMod);
            end;
          end else
          begin
            Compile(TAssignmentNode(Node).Expr, False); 
          end;
          
          FChunk.AddInstruction(opcDup); 
          
          if idx <> -1 then
            FChunk.AddInstruction(opcSetLocal, idx) 
          else
            FChunk.AddInstruction(opcSetGlobal, FChunk.AddVarName(TAssignmentNode(Node).TargetName)); 
            
          PushedValue := True;
        end;
      end
    
      // --- COMPILASI UNPACKING MULTI-ASSIGNMENT (a, b = [1, 2]) ---
      else if Node is TMultiAssignNode then
      begin
        Compile(TMultiAssignNode(Node).Expr, False); // Push RHS ke puncak stack
        
        FChunk.AddInstruction(opcToIterArray); 
        for i := 0 to TMultiAssignNode(Node).Targets.Count - 1 do
        begin
          FChunk.AddInstruction(opcDup); // Duplikasi Array Iterasi RHS
          FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateNum(i))); // Push index
          FChunk.AddInstruction(opcGetIndex); // Ambil elemen ke-i 
    
          idx := ResolveLocal(TMultiAssignNode(Node).Targets[i]);
          if idx <> -1 then
            FChunk.AddInstruction(opcSetLocal, idx) 
          else
            FChunk.AddInstruction(opcSetGlobal, FChunk.AddVarName(TMultiAssignNode(Node).Targets[i]));
        end;
        
        FChunk.AddInstruction(opcPop); // Buang Array Iterator Utama yang tersisa di stack
        PushedValue := False;
      end
    
      // --- COMPILASI TERNARY OPERATOR ( ? : ) ---
      else if Node is TTernaryNode then
      begin
        Compile(TTernaryNode(Node).Condition, False);
        JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0);
        
        Compile(TTernaryNode(Node).TrueBranch, False);
        JumpEndIdx := FChunk.AddInstruction(opcJump, 0);
        
        FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
        
        Compile(TTernaryNode(Node).FalseBranch, False);
        FChunk.Code[JumpEndIdx].Operand := FChunk.CodeCount - JumpEndIdx - 1;
      end
    
      // --- COMPILASI OPERATOR UNARY (-x, not x) ---
      else if Node is TUnaryOpNode then
      begin
        if TUnaryOpNode(Node).Op = '...' then
        begin
          CompileError(144, 'Spread operator (...) hanya dapat digunakan di dalam Array Literal atau Argumen Fungsi!', Node, IsStatement);
          FChunk.AddInstruction(opcNull); // <-- Cegah Stack Underflow karena kompilasi di-skip
        end else
        begin
          Compile(TUnaryOpNode(Node).Expr, False); 
          
          if (TUnaryOpNode(Node).Op = 'not') or (TUnaryOpNode(Node).Op = '!') then
            FChunk.AddInstruction(opcNot)
          else if TUnaryOpNode(Node).Op = '-' then
            FChunk.AddInstruction(opcNegate)
          else if TUnaryOpNode(Node).Op = '+' then
            ; 
        end;
      end
    
      // --- COMPILASI BINARY OPERATION & SHORT-CIRCUIT ---
      else if Node is TBinaryOpNode then
      begin
        if TBinaryOpNode(Node).Op = opNullCoalesce then
        begin
          Compile(TBinaryOpNode(Node).Left, False);
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfNotNull, 0);
          FChunk.AddInstruction(opcPop);
          Compile(TBinaryOpNode(Node).Right, False);
          FChunk.Code[JumpIfFalseIdx].Operand :=
            FChunk.CodeCount - JumpIfFalseIdx - 1;
        end else
        if TBinaryOpNode(Node).Op = opAnd then
        begin
          Compile(TBinaryOpNode(Node).Left, False);
          FChunk.AddInstruction(opcDup); 
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0);
          
          FChunk.AddInstruction(opcPop); 
          Compile(TBinaryOpNode(Node).Right, False); 
          
          FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
        end else 
        if TBinaryOpNode(Node).Op = opOr then
        begin
          Compile(TBinaryOpNode(Node).Left, False);
          FChunk.AddInstruction(opcDup); 
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0);
          
          JumpEndIdx := FChunk.AddInstruction(opcJump, 0); 
          
          FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
          FChunk.AddInstruction(opcPop); 
          Compile(TBinaryOpNode(Node).Right, False);
          
          FChunk.Code[JumpEndIdx].Operand := FChunk.CodeCount - JumpEndIdx - 1;
        end else
        begin
          Compile(TBinaryOpNode(Node).Left, False);  
          Compile(TBinaryOpNode(Node).Right, False); 
          
          case TBinaryOpNode(Node).Op of
            opAdd: FChunk.AddInstruction(opcAdd);
            opSub: FChunk.AddInstruction(opcSub);
            opMul: FChunk.AddInstruction(opcMul);
            opDiv: FChunk.AddInstruction(opcDiv);
            opMod: FChunk.AddInstruction(opcMod);
            opEq:  FChunk.AddInstruction(opcEqual);
            opNotEq: FChunk.AddInstruction(opcNotEqual);
            opLess: FChunk.AddInstruction(opcLess);
            opGreater: FChunk.AddInstruction(opcGreater);
            opLessEq: FChunk.AddInstruction(opcLessEq);
            opGreaterEq: FChunk.AddInstruction(opcGreaterEq);
            opIn: FChunk.AddInstruction(opcIn);
          end;
        end;
      end
    
      // --- COMPILASI DEKLARASI FUNGSI ---
      else if Node is TFunctionNode then
      begin
        if (TFunctionNode(Node).Name <> '') and (not TFunctionNode(Node).IsReferenced) then Exit; 
      
        VMFunc := TVMFunction.Create;
        try
          VMFunc.Name := TFunctionNode(Node).Name;
          SetLength(VMFunc.Params, Length(TFunctionNode(Node).Params));
    
          SubComp := TCompiler.Create;
          try
            for i := 0 to High(TFunctionNode(Node).Params) do
            begin
              VMFunc.Params[i].Name := TFunctionNode(Node).Params[i].Name;
              SubComp.AddLocal(VMFunc.Params[i].Name);
            end;
            // FIX (closure param capture): copy each param from stack slot
            // to env. Nested lambdas reference captured vars via
            // opcGetGlobal (walks env chain), so param must exist in env
            // to survive outer frame teardown.
            for i := 0 to High(TFunctionNode(Node).Params) do
            begin
              SubComp.FChunk.AddInstruction(opcGetLocal, i);
              SubComp.FChunk.AddInstruction(opcDefineOrReplaceGlobal,
                SubComp.FChunk.AddVarName(TFunctionNode(Node).Params[i].Name), 0);
            end;
          
            SubComp.Compile(TFunctionNode(Node).Body, True);
            
            // ✅ TAHAP C — C-2: skip fallback jika body diakhiri `return`
            // (fallback akan jadi dead-code setelah explicit return)
            BodyHasTrailingReturn := False;
            if TFunctionNode(Node).Body is TBlockNode then
            begin
              BodyBlock := TBlockNode(TFunctionNode(Node).Body);
              if BodyBlock.Statements.Count > 0 then
              begin
                LastStmt := TNode(BodyBlock.Statements[BodyBlock.Statements.Count - 1]);
                if LastStmt is TReturnNode then
                  BodyHasTrailingReturn := True;
              end;
            end;
            
            if not BodyHasTrailingReturn then
              SubComp.Chunk.AddInstruction(opcReturnNull);
          
            VMFunc.Chunk := SubComp.Chunk;
            SubComp.FChunk := nil; 
          finally
            SubComp.Free;
          end;
        
          CompileDefaultParams(TFunctionNode(Node), VMFunc);

          FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateFunc(VMFunc)));
          FChunk.AddInstruction(opcBindClosure, 0);
          
          if VMFunc.Name <> '' then
          begin
            if FScopeDepth > 0 then
            begin
              AddLocal(VMFunc.Name);
              PushedValue := False; 
            end else
            begin
              FChunk.AddInstruction(opcDefineGlobal, FChunk.AddVarName(VMFunc.Name));
              PushedValue := False; 
            end;
          end;
        finally
          VMFunc.Release; 
        end;
      end

      // --- COMPILASI PEMANGGILAN FUNGSI ---
      else if Node is TFunctionCallNode then
      begin
        // D.1 — coSleep special-case: emit dict + yield
        if (TFunctionCallNode(Node).FuncExpr is TVariableNode) and
           (TVariableNode(TFunctionCallNode(Node).FuncExpr).VarName = 'coSleep') and
           (TFunctionCallNode(Node).Args.Count = 1) then
        begin
          FChunk.AddInstruction(opcConstant,
            FChunk.AddConstant(TValue.CreateStr('__co_sleep')));
          Compile(TNode(TFunctionCallNode(Node).Args[0]), False);
          FChunk.AddInstruction(opcBuildDict, 1);
          FChunk.AddInstruction(opcYield);
        end
        else
        begin
          Compile(TFunctionCallNode(Node).FuncExpr, False); 
      
          if CheckSpreadOperator(TFunctionCallNode(Node).Args) then
          begin
            CompileSpreadElements(TFunctionCallNode(Node).Args);
            FChunk.AddInstruction(opcCallSpread); 
          end else
          begin
            for i := 0 to TFunctionCallNode(Node).Args.Count - 1 do
              Compile(TNode(TFunctionCallNode(Node).Args[i]), False); 
            FChunk.AddInstruction(opcCall, TFunctionCallNode(Node).Args.Count); 
          end;
        end;
      end
    
      // --- COMPILASI METHOD CALL ---
      else if Node is TMethodCallNode then
      begin
        Compile(TMethodCallNode(Node).Target, False);

        // v1.2.7: obj?.method(args) - short-circuit on null target
        if TMethodCallNode(Node).IsOptional then
          OptCallJumpIdx := FChunk.AddInstruction(opcJumpIfNull, 0)
        else
          OptCallJumpIdx := -1;

        if CheckSpreadOperator(TMethodCallNode(Node).Args) then
        begin
          CompileSpreadElements(TMethodCallNode(Node).Args);
          FChunk.AddInstruction(opcMethodCallSpread, FChunk.AddConstant(TValue.CreateStr(TMethodCallNode(Node).sMethodName)));
        end else
        begin
          for i := 0 to TMethodCallNode(Node).Args.Count - 1 do
            Compile(TNode(TMethodCallNode(Node).Args[i]), False);
          FChunk.AddInstruction(opcMethodCall, FChunk.AddConstant(TValue.CreateStr(TMethodCallNode(Node).sMethodName)), TMethodCallNode(Node).Args.Count);
        end;

        if OptCallJumpIdx >= 0 then
          FChunk.Code[OptCallJumpIdx].Operand :=
            FChunk.CodeCount - OptCallJumpIdx - 1;
      end
      
      // --- COMPILASI STATEMENT RETURN ---
      else if Node is TReturnNode then
      begin
        HasSpread := False;
        if (TReturnNode(Node).Expr <> nil) and (TReturnNode(Node).Expr is TFunctionCallNode) then
        begin
          for i := 0 to TFunctionCallNode(TReturnNode(Node).Expr).Args.Count - 1 do
            if (TNode(TFunctionCallNode(TReturnNode(Node).Expr).Args[i]) is TUnaryOpNode) and 
               (TUnaryOpNode(TFunctionCallNode(TReturnNode(Node).Expr).Args[i]).Op = '...') then
              HasSpread := True;
        end;
        
        if (TReturnNode(Node).Expr <> nil) and (TReturnNode(Node).Expr is TFunctionCallNode) and
           (FTryDepth = 0) and (FCompLockDepth = 0) and not HasActiveDefers() and not HasSpread then
        begin
          Compile(TFunctionCallNode(TReturnNode(Node).Expr).FuncExpr, False); 
          for i := 0 to TFunctionCallNode(TReturnNode(Node).Expr).Args.Count - 1 do
            Compile(TNode(TFunctionCallNode(TReturnNode(Node).Expr).Args[i]), False); 
            
          FChunk.AddInstruction(opcTailCall, TFunctionCallNode(TReturnNode(Node).Expr).Args.Count); 
        end else
        begin
          if TReturnNode(Node).Expr <> nil then
            Compile(TReturnNode(Node).Expr, False)
          else
            FChunk.AddInstruction(opcNull); 

          for i := FDeferredNodes.Count - 1 downto 0 do
          begin
            for idx := TObjectList(FDeferredNodes[i]).Count - 1 downto 0 do
               Compile(TNode(TObjectList(FDeferredNodes[i])[idx]), True);
          end;
          
          for i := 1 to FTryDepth do 
            FChunk.AddInstruction(opcTryEnd);
            
          for i := 1 to FCompLockDepth do 
            FChunk.AddInstruction(opcUnlock);
            
          FChunk.AddInstruction(opcReturn);
        end;
        PushedValue := False; 
      end

      // ✅ TAHAP C-4: throw statement
      else if Node is TThrowNode then
      begin
        Compile(TThrowNode(Node).Expr, False);
        FChunk.AddInstruction(opcThrow);
        PushedValue := False;
      end
      
      // --- COMPILASI IF-THEN-ELSE ---
      else if Node is TIfNode then
      begin
        Compile(TIfNode(Node).Condition, False);
        JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0); 
        
        BeginScope; 
        Compile(TIfNode(Node).ThenBranch, True); 
        EndScope;   
        
        if TIfNode(Node).ElseBranch <> nil then
        begin
          JumpEndIdx := FChunk.AddInstruction(opcJump, 0);
          FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
          
          BeginScope; 
          Compile(TIfNode(Node).ElseBranch, True);
          EndScope;   
          
          FChunk.Code[JumpEndIdx].Operand := FChunk.CodeCount - JumpEndIdx - 1;
        end
        else
          FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
          
        PushedValue := False; 
      end
    
      // --- COMPILASI CASE .. OF ---
      else if Node is TCaseNode then
      begin
        Compile(TCaseNode(Node).TargetExpr, False); 
        CaseEndJumps := TIntList.Create; 
    
        try
          for i := 0 to High(TCaseNode(Node).Branches) do
          begin
            FChunk.AddInstruction(opcDup); 
            Compile(TCaseNode(Node).Branches[i].MatchExpr, False); 
            FChunk.AddInstruction(opcEqual);                       
            JumpToNext := FChunk.AddInstruction(opcJumpIfFalse, 0);
      
            FChunk.AddInstruction(opcPop); 
            
            if TCaseNode(Node).Branches[i].Body <> nil then
            begin
              BeginScope; 
              Compile(TCaseNode(Node).Branches[i].Body, True); 
              EndScope;   
            end;
      
            idx := FChunk.AddInstruction(opcJump, 0);
            CaseEndJumps.Add(idx);
            FChunk.Code[JumpToNext].Operand := FChunk.CodeCount - JumpToNext - 1;
          end;
      
          FChunk.AddInstruction(opcPop);
      
          if TCaseNode(Node).ElseBranch <> nil then
          begin
            BeginScope; 
            Compile(TCaseNode(Node).ElseBranch, True);
            EndScope;   
          end;
      
          for i := 0 to CaseEndJumps.Count - 1 do
          begin
            idx := CaseEndJumps[i];
            FChunk.Code[idx].Operand := FChunk.CodeCount - idx - 1;
          end;
        finally
          CaseEndJumps.Free; 
        end;
        
        PushedValue := False;
      end
    
      // --- COMPILASI WHILE LOOP ---
      else if Node is TWhileNode then
      begin
        FBreakJumps.Add(TIntList.Create);
        FContinueJumps.Add(TIntList.Create);
    
        BeginScope;
        BeginLoopTracking; 

        try
          LoopStartIdx := FChunk.CodeCount;
          ContinueTarget := LoopStartIdx; 
        
          Compile(TWhileNode(Node).Condition, False);
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0);
        
          BeginScope; 
          Compile(TWhileNode(Node).Body, True);
          EndScope;   
        
          FChunk.AddInstruction(opcJump, LoopStartIdx - FChunk.CodeCount - 1);
          
          FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
          PatchLoopJumps(ContinueTarget);    
        finally
          EndLoopTracking; 
        end;
    
        EndScope;
        PushedValue := False;
      end
    
      // --- COMPILASI REPEAT .. UNTIL ---
      else if Node is TRepeatNode then
      begin
        FBreakJumps.Add(TIntList.Create);
        FContinueJumps.Add(TIntList.Create);
    
        BeginScope;
        BeginLoopTracking;         
        try
          LoopStartIdx := FChunk.CodeCount; 
        
          BeginScope; 
          Compile(TRepeatNode(Node).Body, True);
          EndScope;   
        
          ContinueTarget := FChunk.CodeCount; 
          Compile(TRepeatNode(Node).Condition, False);
          FChunk.AddInstruction(opcJumpIfFalse, LoopStartIdx - FChunk.CodeCount - 1);
        finally
          EndLoopTracking;        
        end;
        
        PatchLoopJumps(ContinueTarget);    
        EndScope;
        PushedValue := False;
      end
   
      // --- COMPILASI FOR LOOP ---
      else if Node is TForNode then
      begin
        FBreakJumps.Add(TIntList.Create);
        FContinueJumps.Add(TIntList.Create);
      
        // ✅ FIX: deteksi jenis loop variable
        ExistingLoopVarIdx := ResolveLocal(TForNode(Node).VarName);
        LoopVarGlobalIdx := -1;
        if ExistingLoopVarIdx = -1 then
          LoopVarGlobalIdx := FChunk.VarNames.IndexOf(TForNode(Node).VarName);
      
        if LoopVarGlobalIdx <> -1 then
        begin
          // ═══════════════════════════════════════════════════════════════
          // FOR LOOP — GLOBAL VARIABLE PATH
          // Pakai generic instructions (opcGetGlobal, opcSetGlobal,
          // opcIncrGlobal). Tidak bikin local shadow.
          // ═══════════════════════════════════════════════════════════════
          BeginScope;
      
          Compile(TForNode(Node).StartExpr, False);
          FChunk.AddInstruction(opcSetGlobal, LoopVarGlobalIdx);
      
          Compile(TForNode(Node).EndExpr, False);
          AddLocal('#end_' + TForNode(Node).VarName);
          EndValueSlot := ResolveLocal('#end_' + TForNode(Node).VarName);
      
          HasStep := TForNode(Node).StepExpr <> nil;
          if HasStep then
          begin
            Compile(TForNode(Node).StepExpr, False);
            AddLocal('#step_' + TForNode(Node).VarName);
          end;
      
          ForIsDownto := TForNode(Node).IsDownto;
      
          BeginLoopTracking;
          try
            LoopStartIdx := FChunk.CodeCount;
      
            { v1.11.48: fused top check }
            TopCheckIdx := FChunk.AddInstruction(
              opcForLoopCheckGlobal, LoopVarGlobalIdx, EndValueSlot);
            if ForIsDownto then
              FChunk.Code[TopCheckIdx].Operand3 := $40000000;
      
            BeginScope;
            Compile(TForNode(Node).Body, True);
            EndScope;
     
            ContinueTarget := FChunk.CodeCount;
          
            { v1.11.48: fused bottom increment + jump-back (no-step only) }
            if not HasStep then
            begin
              IncLoopIdx := FChunk.AddInstruction(
                opcForLoopIncGlobal, LoopVarGlobalIdx, EndValueSlot);
              FChunk.Code[IncLoopIdx].Operand3 := (IncLoopIdx + 1) - LoopStartIdx;
              if ForIsDownto then
                FChunk.Code[IncLoopIdx].Operand3 := FChunk.Code[IncLoopIdx].Operand3 or $40000000;
            end
            else
            begin
              FChunk.AddInstruction(opcGetGlobal, LoopVarGlobalIdx);
              FChunk.AddInstruction(opcGetLocal,
                ResolveLocal('#step_' + TForNode(Node).VarName));
              if ForIsDownto then
                FChunk.AddInstruction(opcSub)
              else
                FChunk.AddInstruction(opcAdd);
              FChunk.AddInstruction(opcSetGlobal, LoopVarGlobalIdx);
              FChunk.AddInstruction(opcJump, LoopStartIdx - FChunk.CodeCount - 1);
            end;
          finally
            EndLoopTracking;
          end;
          
          { v1.11.48: patch TopCheckIdx exit offset }
          FChunk.Code[TopCheckIdx].Operand3 :=
            FChunk.Code[TopCheckIdx].Operand3 or
            ((FChunk.CodeCount - TopCheckIdx - 1) and $3FFFFFFF);
          PatchLoopJumps(ContinueTarget);
          EndScope;
          PushedValue := False;          
        end
        else
        begin
          // ═══════════════════════════════════════════════════════════════
          // FOR LOOP — LOCAL VARIABLE PATH (existing + reuse)
          // ═══════════════════════════════════════════════════════════════
          BeginScope;
          Compile(TForNode(Node).StartExpr, False);
      
          if ExistingLoopVarIdx <> -1 then
            FChunk.AddInstruction(opcSetLocal, ExistingLoopVarIdx)
          else
            AddLocal(TForNode(Node).VarName);
      
          Compile(TForNode(Node).EndExpr, False);
          AddLocal('#end_' + TForNode(Node).VarName);
      
          HasStep := TForNode(Node).StepExpr <> nil;
          if HasStep then
          begin
            Compile(TForNode(Node).StepExpr, False);
            AddLocal('#step_' + TForNode(Node).VarName);
          end;
      
          ForIsDownto := TForNode(Node).IsDownto;
      
          if (ResolveLocal(TForNode(Node).VarName) < 0) or
             (ResolveLocal('#end_' + TForNode(Node).VarName) < 0) or
             (HasStep and (ResolveLocal('#step_' + TForNode(Node).VarName) < 0)) then
            CompileError(105,
              'TCompiler.Compile: variabel loop "' + TForNode(Node).VarName +
              '" gagal di-resolve sebagai lokal', Node, IsStatement);
      
          BeginLoopTracking;
          try
            LoopStartIdx := FChunk.CodeCount;
      
            if ForIsDownto then
              JumpIfFalseIdx := FChunk.AddInstruction(
                opcForLoopCondDown,
                ResolveLocal(TForNode(Node).VarName),
                ResolveLocal('#end_' + TForNode(Node).VarName))
            else
              JumpIfFalseIdx := FChunk.AddInstruction(
                opcForLoopCond,
                ResolveLocal(TForNode(Node).VarName),
                ResolveLocal('#end_' + TForNode(Node).VarName));
      
            BeginScope;
            Compile(TForNode(Node).Body, True);
            EndScope;
    
            ContinueTarget := FChunk.CodeCount;
            
            { v1.11.47: removed redundant bottom check }
            
            if HasStep then
            begin
              StepInstIdx := FChunk.AddInstruction(
                opcAddLocalLocal,
                ResolveLocal(TForNode(Node).VarName),
                ResolveLocal('#step_' + TForNode(Node).VarName));
              if ForIsDownto then
                FChunk.Code[StepInstIdx].Operand3 := 1
              else
                FChunk.Code[StepInstIdx].Operand3 := 0;
            end
            else
            begin
              if ForIsDownto then
                FChunk.AddInstruction(opcDecrLocal, ResolveLocal(TForNode(Node).VarName))
              else
                FChunk.AddInstruction(opcIncrLocal, ResolveLocal(TForNode(Node).VarName));
            end;
            
            FChunk.AddInstruction(opcJump, LoopStartIdx - FChunk.CodeCount - 1);
            
        
          finally
            EndLoopTracking;
          end;
      
          FChunk.Code[JumpIfFalseIdx].Operand3 := FChunk.CodeCount - JumpIfFalseIdx - 1;
          if FChunk.Code[JumpIfFalseIdx].Operand3 < 0 then
            CompileError(105,
              'TCompiler.Compile: kondisi for-loop menghasilkan offset negatif',
              Node, IsStatement);
      
          PatchLoopJumps(ContinueTarget);
          EndScope;
          PushedValue := False;
        end;
      end
    
      // --- COMPILASI FOR..IN LOOP ---
      else if Node is TForEachNode then
      begin 
        FBreakJumps.Add(TIntList.Create);
        FContinueJumps.Add(TIntList.Create);
    
        BeginScope;
        UniqueStr := IntToStr(FChunk.CodeCount); 
        Compile(TForEachNode(Node).CollectionExpr, False);
        FChunk.AddInstruction(opcToIterArray);
        AddLocal('#iter_' + UniqueStr);
        FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateNum(0)));
        AddLocal('#i_' + UniqueStr);
        FChunk.AddInstruction(opcNull);
        AddLocal(TForEachNode(Node).VarName);
    
        BeginLoopTracking; 
        
        try
          LoopStartIdx := FChunk.CodeCount;
          FChunk.AddInstruction(opcGetLocal, ResolveLocal('#i_' + UniqueStr));
          FChunk.AddInstruction(opcGetLocal, ResolveLocal('#iter_' + UniqueStr));
          FChunk.AddInstruction(opcGetProp, FChunk.AddConstant(TValue.CreateStr('length')));
          FChunk.AddInstruction(opcLess);
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0);
        
          FChunk.AddInstruction(opcGetLocal, ResolveLocal('#iter_' + UniqueStr));
          FChunk.AddInstruction(opcGetLocal, ResolveLocal('#i_' + UniqueStr));
          FChunk.AddInstruction(opcGetIndex); 
          FChunk.AddInstruction(opcSetLocal, ResolveLocal(TForEachNode(Node).VarName));
        
          BeginScope; 
          Compile(TForEachNode(Node).Body, True);
          EndScope;   
        
          ContinueTarget := FChunk.CodeCount; 
          FChunk.AddInstruction(opcGetLocal, ResolveLocal('#i_' + UniqueStr));
          FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateNum(1)));
          FChunk.AddInstruction(opcAdd);
          FChunk.AddInstruction(opcSetLocal, ResolveLocal('#i_' + UniqueStr));
          FChunk.AddInstruction(opcJump, LoopStartIdx - FChunk.CodeCount - 1);
        finally
          EndLoopTracking; 
        end;
        
        FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
        PatchLoopJumps(ContinueTarget);    
        EndScope;
        PushedValue := False;
      end
    
      // --- COMPILASI BLOCK/MULTIPLE STATEMENTS ---
      else if Node is TBlockNode then
      begin
        if TBlockNode(Node).IsScope then 
          BeginScope; 
          
        try  
          for i := 0 to TBlockNode(Node).Statements.Count - 1 do
            Compile(TNode(TBlockNode(Node).Statements[i]), True);
        finally  
          if TBlockNode(Node).IsScope then 
            EndScope;   
        end;
        PushedValue := False;
      end
    
      // --- COMPILASI DICT LITERAL ---
      else if Node is TDictLiteralNode then
      begin
        for i := 0 to TDictLiteralNode(Node).FKeys.Count - 1 do
        begin
          FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateStr(TDictLiteralNode(Node).FKeys[i])));
          Compile(TNode(TDictLiteralNode(Node).FValues[i]), False);
        end;
        FChunk.AddInstruction(opcBuildDict, TDictLiteralNode(Node).FKeys.Count);
      end
      
      // --- COMPILASI ARRAY LITERAL ---
      else if Node is TArrayLiteralNode then
      begin
        HasSpread := False;
        for i := 0 to TArrayLiteralNode(Node).FElements.Count - 1 do
        begin
          if (TArrayLiteralNode(Node).FElements[i] is TUnaryOpNode) and 
             (TUnaryOpNode(TArrayLiteralNode(Node).FElements[i]).Op = '...') then
            HasSpread := True;
        end;

        if HasSpread then
        begin
          FChunk.AddInstruction(opcBuildArray, 0); 
          for i := 0 to TArrayLiteralNode(Node).FElements.Count - 1 do
          begin
            if (TArrayLiteralNode(Node).FElements[i] is TUnaryOpNode) and 
               (TUnaryOpNode(TArrayLiteralNode(Node).FElements[i]).Op = '...') then
            begin
              Compile(TUnaryOpNode(TArrayLiteralNode(Node).FElements[i]).Expr, False);
              FChunk.AddInstruction(opcAdd);
            end else
            begin
              Compile(TNode(TArrayLiteralNode(Node).FElements[i]), False);
              FChunk.AddInstruction(opcBuildArray, 1);
              FChunk.AddInstruction(opcAdd);
            end;
          end;
        end else
        begin
          for i := 0 to TArrayLiteralNode(Node).FElements.Count - 1 do
            Compile(TNode(TArrayLiteralNode(Node).FElements[i]), False);
            
          FChunk.AddInstruction(opcBuildArray, TArrayLiteralNode(Node).FElements.Count);
        end;
      end
    
      // --- COMPILASI ARRAY INDEX ---
      else if Node is TArrayAccessNode then
      begin
        if TArrayAccessNode(Node).IsOptional then
        begin
          { v1.10.2: obj?.[idx] null-safe read }
          Compile(TArrayAccessNode(Node).FTarget, False);
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfNull, 0);
          Compile(TArrayAccessNode(Node).FIndexExpr, False);
          FChunk.AddInstruction(opcGetIndex);
          JumpEndIdx := FChunk.AddInstruction(opcJump, 0);
          FChunk.Code[JumpIfFalseIdx].Operand :=
            FChunk.CodeCount - JumpIfFalseIdx - 1;
          FChunk.AddInstruction(opcPop);
          FChunk.AddInstruction(opcNull);
          FChunk.Code[JumpEndIdx].Operand :=
            FChunk.CodeCount - JumpEndIdx - 1;
        end else
        begin
          Compile(TArrayAccessNode(Node).FTarget, False);
          Compile(TArrayAccessNode(Node).FIndexExpr, False);
          FChunk.AddInstruction(opcGetIndex);
        end;
      end
    
      // --- COMPILASI ARRAY ASSIGNMENT ---
      else if Node is TArrayAssignNode then
      begin
        if TArrayAssignNode(Node).IsOptional then
        begin
          { v1.10.2: obj?.[idx] := val null-safe assign }
          Compile(TArrayAssignNode(Node).FTarget, False);
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfNull, 0);
          Compile(TArrayAssignNode(Node).FIndexExpr, False);
          Compile(TArrayAssignNode(Node).FValueExpr, False);
          FChunk.AddInstruction(opcSetIndex, FChunk.AddConstant(TValue.CreateStr(TArrayAssignNode(Node).FAssignOp)));
          JumpEndIdx := FChunk.AddInstruction(opcJump, 0);
          FChunk.Code[JumpIfFalseIdx].Operand :=
            FChunk.CodeCount - JumpIfFalseIdx - 1;
          FChunk.AddInstruction(opcPop);
          FChunk.AddInstruction(opcNull);
          FChunk.Code[JumpEndIdx].Operand :=
            FChunk.CodeCount - JumpEndIdx - 1;
        end else
        begin
          Compile(TArrayAssignNode(Node).FTarget, False);
          Compile(TArrayAssignNode(Node).FIndexExpr, False);
          Compile(TArrayAssignNode(Node).FValueExpr, False);

          FChunk.AddInstruction(opcSetIndex, FChunk.AddConstant(TValue.CreateStr(TArrayAssignNode(Node).FAssignOp)));
        end;
        PushedValue := True;
      end
    
      // --- COMPILASI ARRAY SLICING ---
      else if Node is TArraySliceNode then
      begin
        Compile(TArraySliceNode(Node).Target, False);
        
        if TArraySliceNode(Node).StartExpr <> nil then Compile(TArraySliceNode(Node).StartExpr, False)
        else FChunk.AddInstruction(opcNull);
        
        if TArraySliceNode(Node).EndExpr <> nil then Compile(TArraySliceNode(Node).EndExpr, False)
        else FChunk.AddInstruction(opcNull);
        
        if TArraySliceNode(Node).StepExpr <> nil then Compile(TArraySliceNode(Node).StepExpr, False)
        else FChunk.AddInstruction(opcNull);
        
        FChunk.AddInstruction(opcSlice);
      end
    
      // --- COMPILASI LIST COMPREHENSION ---
      else if Node is TListComprehensionNode then
      begin
        UniqueStr := IntToStr(FChunk.CodeCount); 
        BeginScope; 
    
        FChunk.AddInstruction(opcBuildArray, 0); 
        AddLocal('#res_' + UniqueStr);           
    
        Compile(TListComprehensionNode(Node).CollectionExpr, False);
        FChunk.AddInstruction(opcToIterArray);   
        AddLocal('#iter_' + UniqueStr);          
    
        FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateNum(0)));
        AddLocal('#i_' + UniqueStr);
    
        FChunk.AddInstruction(opcNull); 
        AddLocal(TListComprehensionNode(Node).VarName);
    
        LoopStartIdx := FChunk.CodeCount; 
    
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#i_' + UniqueStr));
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#iter_' + UniqueStr));
        FChunk.AddInstruction(opcGetProp, FChunk.AddConstant(TValue.CreateStr('length')));
        FChunk.AddInstruction(opcLess);
        JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfFalse, 0);
    
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#iter_' + UniqueStr));
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#i_' + UniqueStr));
        FChunk.AddInstruction(opcGetIndex); 
        
        FChunk.AddInstruction(opcSetLocal, ResolveLocal(TListComprehensionNode(Node).VarName)); 
    
        JumpEndIdx := -1;
        if TListComprehensionNode(Node).ConditionExpr <> nil then
        begin
          Compile(TListComprehensionNode(Node).ConditionExpr, False);
          JumpEndIdx := FChunk.AddInstruction(opcJumpIfFalse, 0); 
        end;
    
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#res_' + UniqueStr));
        Compile(TListComprehensionNode(Node).OutputExpr, False); 
        FChunk.AddInstruction(opcMethodCall, FChunk.AddConstant(TValue.CreateStr('push')), 1);
        FChunk.AddInstruction(opcPop); 
    
        if JumpEndIdx <> -1 then
          FChunk.Code[JumpEndIdx].Operand := FChunk.CodeCount - JumpEndIdx - 1;
    
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#i_' + UniqueStr));
        FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateNum(1)));
        FChunk.AddInstruction(opcAdd);
        FChunk.AddInstruction(opcSetLocal, ResolveLocal('#i_' + UniqueStr));
    
        FChunk.AddInstruction(opcJump, LoopStartIdx - FChunk.CodeCount - 1);
    
        FChunk.Code[JumpIfFalseIdx].Operand := FChunk.CodeCount - JumpIfFalseIdx - 1;
    
        FChunk.AddInstruction(opcGetLocal, ResolveLocal('#res_' + UniqueStr));
    
        EndScope(True); 
        
        PushedValue := True; 
      end
    
      // --- COMPILASI PROPERTY ACCESS (with optional chaining) ---
      else if Node is TMemberAccessNode then
      begin
        Compile(TMemberAccessNode(Node).Target, False);
        if TMemberAccessNode(Node).IsOptional then
        begin
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfNull, 0);
          FChunk.AddInstruction(opcGetProp,
            FChunk.AddConstant(TValue.CreateStr(TMemberAccessNode(Node).MemberName)));
          FChunk.Code[JumpIfFalseIdx].Operand :=
            FChunk.CodeCount - JumpIfFalseIdx - 1;
        end
        else
          FChunk.AddInstruction(opcGetProp,
            FChunk.AddConstant(TValue.CreateStr(TMemberAccessNode(Node).MemberName)));
      end
    
      // --- COMPILASI PROPERTY ASSIGNMENT ---
      else if Node is TMemberAssignNode then
      begin
        if TMemberAssignNode(Node).IsOptional then
        begin
          { v1.6.2: null-safe assignment obj?.prop := val }
          Compile(TMemberAssignNode(Node).Target, False);
          JumpIfFalseIdx := FChunk.AddInstruction(opcJumpIfNull, 0);
          Compile(TMemberAssignNode(Node).Expr, False);
          FChunk.AddInstruction(opcSetProp,
            FChunk.AddConstant(TValue.CreateStr(TMemberAssignNode(Node).MemberName)),
            FChunk.AddConstant(TValue.CreateStr(TMemberAssignNode(Node).OpAssign)));
          JumpEndIdx := FChunk.AddInstruction(opcJump, 0);
          FChunk.Code[JumpIfFalseIdx].Operand :=
            FChunk.CodeCount - JumpIfFalseIdx - 1;
          FChunk.AddInstruction(opcPop);
          FChunk.AddInstruction(opcNull);
          FChunk.Code[JumpEndIdx].Operand :=
            FChunk.CodeCount - JumpEndIdx - 1;
        end else
        begin
          Compile(TMemberAssignNode(Node).Target, False);
          Compile(TMemberAssignNode(Node).Expr, False);

          FChunk.AddInstruction(opcSetProp,
            FChunk.AddConstant(TValue.CreateStr(TMemberAssignNode(Node).MemberName)),
            FChunk.AddConstant(TValue.CreateStr(TMemberAssignNode(Node).OpAssign)));
        end;

        PushedValue := True;
      end
      
      // --- COMPILASI DEKLARASI CLASS ---
      else if Node is TClassDeclNode then
      begin
        if not TClassDeclNode(Node).IsReferenced then Exit; 
      
        if TClassDeclNode(Node).IsRecordType then
          Def := TTypeDefinition.Create(TClassDeclNode(Node).sClassName, tkRecord)
        else
          Def := TTypeDefinition.Create(TClassDeclNode(Node).sClassName, tkClass);
    
        try
            for i := 0 to TClassDeclNode(Node).Fields.Count - 1 do
              Def.Fields.Add(TClassDeclNode(Node).Fields[i]);
    
            for i := 0 to TClassDeclNode(Node).Methods.Count - 1 do
            begin
              ASTMethod := TFunctionNode(TClassDeclNode(Node).Methods[i]);
              
              VMFunc := TVMFunction.Create; 
              try
                VMFunc.Name := ASTMethod.Name;
                SetLength(VMFunc.Params, Length(ASTMethod.Params));
      
                SubComp := TCompiler.Create;
                try
                  for k := 0 to High(ASTMethod.Params) do
                  begin
                    VMFunc.Params[k].Name := ASTMethod.Params[k].Name;
                    SubComp.AddLocal(VMFunc.Params[k].Name);
                  end;
          
                  SubComp.Compile(ASTMethod.Body, True);
          
                  if ASTMethod.Name = 'create' then
                  begin
                    SubComp.Chunk.AddInstruction(opcGetVar, SubComp.Chunk.AddVarName('self'));
                    SubComp.Chunk.AddInstruction(opcReturn);
                  end
                  else
                    SubComp.Chunk.AddInstruction(opcReturnNull);  
                    
                  VMFunc.Chunk := SubComp.Chunk;
                  SubComp.FChunk := nil; 
                finally
                  SubComp.Free;
                end;
                
                CompileDefaultParams(ASTMethod, VMFunc);

                Def.Methods.Add(VMFunc.Name, VMFunc);
                VMFunc.Retain; 
              finally
                VMFunc.Release;
              end;
            end;
    
            FChunk.AddInstruction(opcConstant, FChunk.AddConstant(TValue.CreateClassDef(Def)));
        except
          Def.Release; 
          raise;
        end;
          
        if TClassDeclNode(Node).IsRecordType then
        begin
          FChunk.AddInstruction(opcBuildRecord);
        end else
        begin
          for i := 0 to TClassDeclNode(Node).Parents.Count - 1 do
          begin
            FChunk.AddInstruction(opcGetVar, FChunk.AddVarName(TClassDeclNode(Node).Parents[i]));
            FChunk.AddInstruction(opcInheritClass);
          end;    
        end;
          
        FChunk.AddInstruction(opcDefineVar, FChunk.AddVarName(TClassDeclNode(Node).sClassName));
        PushedValue := False;       
      end    
      
      // --- COMPILASI INSTANSIASI OBJEK ---
      else if Node is TNewNode then
      begin
        if CheckSpreadOperator(TNewNode(Node).Args) then
        begin
          CompileSpreadElements(TNewNode(Node).Args);
          FChunk.AddInstruction(opcNewObjectSpread, FChunk.AddConstant(TValue.CreateStr(TNewNode(Node).sClassName)));
        end else 
        begin
          for i := 0 to TNewNode(Node).Args.Count - 1 do
            Compile(TNode(TNewNode(Node).Args[i]), False);
          FChunk.AddInstruction(opcNewObject, FChunk.AddConstant(TValue.CreateStr(TNewNode(Node).sClassName)), TNewNode(Node).Args.Count);
        end;
      end
      
      // --- COMPILASI BREAK ---
      else if Node is TBreakNode then 
      begin
        if FBreakJumps.Count = 0 then 
        begin
          CompileError(81,'TCompiler.Compile',Node, IsStatement);
          Exit; // <-- PERBAIKAN LOGIKA: Wajib dihentikan agar tidak memanggil .Last pada List kosong
        end;
           
        EmitLoopUnwind; 
           
        idx := FChunk.AddInstruction(opcJump, 0);
        TIntList(FBreakJumps.Last).Add(idx); 
        PushedValue := False;
      end
    
      // --- COMPILASI CONTINUE ---
      else if Node is TContinueNode then
      begin
        if FContinueJumps.Count = 0 then 
        begin
          CompileError(82,'TCompiler.Compile',Node, IsStatement);
          Exit; // <-- PERBAIKAN LOGIKA: Wajib dihentikan agar tidak memanggil .Last pada List kosong
        end;
          
        EmitLoopUnwind; 
           
        idx := FChunk.AddInstruction(opcJump, 0);
        TIntList(FContinueJumps.Last).Add(idx);
        PushedValue := False;
      end 
      
      // --- COMPILASI NODE LAINNYA ---
      else if Node is TNoOpNode then
      begin
        PushedValue := False; 
      end
      
      else if Node is TLockNode then
      begin
        Inc(FCompLockDepth); 
        FChunk.AddInstruction(opcLock);
        
        Compile(TLockNode(Node).Body, True);
        
        FChunk.AddInstruction(opcUnlock);
        Dec(FCompLockDepth); 
        PushedValue := False;
      end
      
      else if Node is TTryCatchNode then
      begin
        Inc(FTryDepth); 
        
        // ✅ C-4: emit type filter untuk opcTryBegin (Operand2)
        if TTryCatchNode(Node).CatchTypeName <> '' then
          TypeConstIdx := FChunk.AddConstant(
            TValue.CreateStr(TTryCatchNode(Node).CatchTypeName))
        else
          TypeConstIdx := -1;   // wildcard
        
        JumpCatchIdx := FChunk.AddInstruction(opcTryBegin, 0, TypeConstIdx);
      
        BeginScope; 
        
        if TTryCatchNode(Node).FinallyBlock <> nil then
          TObjectList(FDeferredNodes.Last).Add(TTryCatchNode(Node).FinallyBlock);
      
        Compile(TTryCatchNode(Node).TryBlock, True);
      
        if TTryCatchNode(Node).FinallyBlock <> nil then
          TObjectList(FDeferredNodes.Last).Remove(TTryCatchNode(Node).FinallyBlock);
          
        EndScope;   
      
        FChunk.AddInstruction(opcTryEnd);
        Dec(FTryDepth); 
      
        JumpEndIdx := FChunk.AddInstruction(opcJump, 0);
        FChunk.Code[JumpCatchIdx].Operand := FChunk.CodeCount - JumpCatchIdx - 1;
      
        BeginScope;
        AddLocal(TTryCatchNode(Node).CatchVar); 
     
        PushedValue := False; 
        
        if TTryCatchNode(Node).FinallyBlock <> nil then
          TObjectList(FDeferredNodes.Last).Add(TTryCatchNode(Node).FinallyBlock);

        Compile(TTryCatchNode(Node).CatchBlock, True);

        if TTryCatchNode(Node).FinallyBlock <> nil then
          TObjectList(FDeferredNodes.Last).Remove(TTryCatchNode(Node).FinallyBlock);

        EndScope;
    
        FChunk.Code[JumpEndIdx].Operand := FChunk.CodeCount - JumpEndIdx - 1;
        
        if TTryCatchNode(Node).FinallyBlock <> nil then
        begin
          Compile(TTryCatchNode(Node).FinallyBlock, True);
        end;
        
        PushedValue := False; 
      end

      // --- COMPILASI IMPORT ---
      else if Node is TImportExprNode then
      begin
        Compile(TImportExprNode(Node).PathExpr, False); 
        FChunk.AddInstruction(opcImport);
        PushedValue := True; 
      end

      else if Node is TYieldNode then
      begin
        if FCompLockDepth > 0 then
        begin
          CompileError(134, 'Compile Error: Tidak dapat menggunakan "yield" di dalam blok "lock" (Beresiko Deadlock OS)!', Node, IsStatement);
          FChunk.AddInstruction(opcNull); // Keseimbangan Stack VM
          FChunk.AddInstruction(opcYield); 
          PushedValue := True;
          Exit; // <-- PERBAIKAN LOGIKA: Cegah kompilasi Expr di bawahnya agar tidak terjadi double-push di Stack
        end;
            
        if TYieldNode(Node).Expr <> nil then 
          Compile(TYieldNode(Node).Expr, False)
        else 
          FChunk.AddInstruction(opcNull); 
          
        FChunk.AddInstruction(opcYield);
        PushedValue := True; 
      end
     
      else if Node is TDeferNode then
      begin
        if FDeferredNodes.Count > 0 then
          TObjectList(FDeferredNodes.Last).Add(TDeferNode(Node).Body);
        PushedValue := False; 
      end;
      
      // --- AUTO STACK CLEANUP ---
      if IsStatement and PushedValue then
        FChunk.AddInstruction(opcPop);
  finally
    Dec(FCompileDepth); 
  end;
end;

constructor TVM.Create(Env: TSymbolTable);
begin
  FEnv := Env;
  if Assigned(FEnv) then 
  begin
    FEnv.Retain;
    FContext := GetContextFromEnv(Env);
  end;
    
  FTop := 0; 
  FLockDepth := 0; 
  FStackLock := TCriticalSection.Create; 
  { v1.10.4: default True. Env PASCAK_VM_FAST_STACK=1 disables.
    Safe only when single-threaded (main VM). Worker VMs should re-enable. }
  FStackLockEnabled := GetEnvironmentVariable('PASCAK_VM_FAST_STACK') <> '1';
  
  // ✅ TAHAP A: eksplisit init field baru
  FActiveChunks := nil;
  FHasResult    := False;
  
  GCRootLock.Acquire;
  try
    if ActiveVMs = nil then ActiveVMs := TList.Create;
    ActiveVMs.Add(Self);
  finally
    GCRootLock.Release;
  end;
end;

destructor TVM.Destroy;
var
  i: Integer;
begin
  if IsShuttingDown = 0 then
  begin
    if Assigned(GCRootLock) then
    begin
      GCRootLock.Acquire;
      try
        if Assigned(ActiveVMs) then
        begin
          ActiveVMs.Remove(Self);
          if ActiveVMs.Count = 0 then
          begin
            ActiveVMs.Free;
            ActiveVMs := nil;
          end;
        end;
      finally
        GCRootLock.Release;
      end;
    end;
  end;

  // Lepas semua lock yang masih dipegang
  while FLockDepth > 0 do
  begin
    if Assigned(ScriptLock) then ScriptLock.Release;
    Dec(FLockDepth);
  end;

  // Bersihkan stack (jangan Free — TValue dipinjam)
  for i := 0 to FTop - 1 do
    FStack[i] := nil;
  FTop := 0;

  // Lepas frame env
  for i := 0 to FFrameCount - 1 do
  begin
    if Assigned(FFrames[i].Env) then
    begin
      FFrames[i].Env.Release;
      FFrames[i].Env := nil;
    end;
    FFrames[i].FuncValue := nil;   // pinjam, jangan free
  end;
  FFrameCount := 0;

  // ✅ PENTING: flush thread-local TValue freelist ke global
  FlushThreadTLAB;
  
  // ✅ TAHAP A — BUG-1: Lepaskan semua chunk yang masih di-AcquireUse.
  //    Ini mengembalikan FActiveUses ke nilai semula, sehingga
  //    JIT-lite feedback bekerja benar untuk eksekusi berikutnya.
  if Assigned(FActiveChunks) then
  begin
    for i := 0 to FActiveChunks.Count - 1 do
    begin
      if Assigned(FActiveChunks[i]) then
        TChunk(FActiveChunks[i]).ReleaseUse;
    end;
    FActiveChunks.Free;
    FActiveChunks := nil;
  end;

  ClearInlineCache;
  SetLength(FGlobalCache, 0);

  if Assigned(FEnv) then FEnv.Release;
  FStackLock.Free;
  inherited;
end;

procedure TVM.Push(Val: TValue);
begin
  if FStackLockEnabled then FStackLock.Acquire;
  try
    if FTop >= STACK_MAX then
      raise EScriptFatalError.CreateFmt('VM PANIC (Error 83): Stack Overflow pada Baris %d, Kolom %d', [errMSG.xrow, errMSG.xcol]); 
    FStack[FTop] := Val;
    Inc(FTop);
  finally
    if FStackLockEnabled then FStackLock.Release;
  end;
end;

function TVM.Pop: TValue;
begin
  if FStackLockEnabled then FStackLock.Acquire;
  try
    if FTop <= 0 then
      raise EScriptFatalError.CreateFmt(
        'VM PANIC (Error 84): Stack Underflow pada Baris %d, Kolom %d',
        [errMSG.xrow, errMSG.xcol]);
    Dec(FTop);
    Result := FStack[FTop];
    FStack[FTop] := nil;
  finally
    if FStackLockEnabled then FStackLock.Release;
  end;
end;

function TVM.GenerateStackTrace: string;
var
  i, j, TargetIP, LineNo: Integer;
  FuncName, SourceFile: string;
  Frame: PCallFrame;
  TraceLimit, StartFrame: Integer;
  LocalVars: string;
  VarCount: Integer;
  Item: PHashItem;
begin
  Result := '=== VM Stack Trace ===' + #10;
  
  TraceLimit := 15;
  if FFrameCount > TraceLimit then
  begin
    StartFrame := FFrameCount - TraceLimit;
    Result := Result + '  ... (' + IntToStr(FFrameCount - TraceLimit) + 
              ' frame sebelumnya disembunyikan)' + #10;
  end else
    StartFrame := 0;

  for i := FFrameCount - 1 downto StartFrame do
  begin
    Frame := @FFrames[i];
    TargetIP := Frame^.IP - 1; 
    if TargetIP < 0 then TargetIP := 0;

    LineNo := 0;
    SourceFile := '<unknown>';
    if Assigned(Frame^.Chunk) then
    begin
      if TargetIP < Length(Frame^.Chunk.Lines) then
        LineNo := Frame^.Chunk.Lines[TargetIP];
      if Frame^.Chunk.SourceFile <> '' then
        SourceFile := Frame^.Chunk.SourceFile;
    end;

    if Assigned(Frame^.FuncValue) and (Frame^.FuncValue.DataType = dtFunction) then
      FuncName := Frame^.FuncValue.FuncVal.Name
    else
      FuncName := '<Program Utama / Global>';

    if FuncName = '' then FuncName := '<Fungsi Lambda>';

    Result := Result + Format('  #%d  %s  at %s:%d', 
      [FFrameCount - 1 - i, FuncName, SourceFile, LineNo]) + #10;
    
    // ✨ PHASE 4: Local variables snapshot (jika frame bukan root)
    if (i > 0) and Assigned(Frame^.Env) and (Frame^.Env.FCount > 0) then
    begin
      LocalVars := '';
      VarCount := 0;
      Frame^.Env.FLock.Acquire;
      try
        for j := 0 to High(Frame^.Env.FBuckets) do
        begin
          Item := Frame^.Env.FBuckets[j];
          while Item <> nil do
          begin
            if (Item^.Key <> 'self') and (Pos('#', Item^.Key) <> 1) and 
               (VarCount < 5) then
            begin
              if LocalVars <> '' then LocalVars := LocalVars + ', ';
              if Assigned(Item^.Value) then
                LocalVars := LocalVars + Item^.Key + '=' + TValueToString(Item^.Value, False)
              else
                LocalVars := LocalVars + Item^.Key + '=nil';
              Inc(VarCount);
            end;
            Item := Item^.Next;
          end;
        end;
      finally
        Frame^.Env.FLock.Release;
      end;
      
      if LocalVars <> '' then
        Result := Result + '       locals: ' + LocalVars + #10;
    end;
  end;
end;

function TVM.CallMagicMethod(TargetObj: TValue; const zMethodName: string; Args: array of TValue): TValue;
var
  MethodFunc, RawResult: TValue;
  MiniVM: TVM;
  TempScope: TSymbolTable;
  TempChunk: TChunk;
  i, Idx: Integer;
  IsTempFunc: Boolean; // <-- PERBAIKAN: Penanda memori sementara
begin
  Result := nil; 
  IsTempFunc := False;

  if TargetObj.ObjVal.Members.HasVar(zMethodName) then
    MethodFunc := TargetObj.ObjVal.Members.GetVar(zMethodName) // Ini hanya referensi, DILARANG di-free
  else 
  begin
    Idx := TargetObj.ObjVal.Definition.Methods.IndexOf(zMethodName);
    if Idx <> -1 then
    begin
      MethodFunc := TValue.CreateFunc(TargetObj.ObjVal.Definition.Methods.Data[Idx], nil, TargetObj.Clone);
      IsTempFunc := True; // <-- PERBAIKAN: Tandai sebagai instansi baru yang butuh di-free
    end else
    begin
      Exit(TValue.CreateNull); 
    end;
  end;

  try
    if MethodFunc.DataType = dtFunction then
    begin
      if Assigned(MethodFunc.ClosureEnv) then 
        TempScope := TSymbolTable.Create(MethodFunc.ClosureEnv)
      else 
        TempScope := TSymbolTable.Create(FEnv.GetGlobal);

      if Assigned(MethodFunc.BoundSelf) then 
        TempScope.DefineVar('self', MethodFunc.BoundSelf.Clone)
      else 
        TempScope.DefineVar('self', TargetObj.Clone);

      MiniVM := TVM.Create(TempScope);
      TempChunk := TChunk.Create;
      try
        TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(MethodFunc.Clone));
        for i := 0 to High(Args) do
          TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(Args[i].Clone));

        TempChunk.AddInstruction(opcCall, Length(Args));
        TempChunk.AddInstruction(opcReturn);

        RawResult := MiniVM.Run(TempChunk);
        Result := RawResult.Clone;
        RawResult.Free; 
      finally
        TempChunk.Free;
        MiniVM.Free;
        TempScope.Release;
      end;
    end;
  finally
    // <-- PERBAIKAN LOGIKA: Hanya bebaskan jika method ini adalah instansi sementara (IsTempFunc = True)
    if IsTempFunc and Assigned(MethodFunc) then 
      MethodFunc.Free;
  end;
  
  if Result = nil then
    Result := TValue.CreateNull;
end;

procedure TVM.MarkStack;
var 
  i, SafeTop, SafeFrameTop: Integer;
begin
  FStackLock.Acquire; 
  try
    SafeTop := FTop; 
    for i := 0 to SafeTop - 1 do
      if Assigned(FStack[i]) then FStack[i].Mark;

    SafeFrameTop := FFrameCount;
    for i := 0 to SafeFrameTop - 1 do
    begin
      if Assigned(FFrames[i].Env) then FFrames[i].Env.Mark;
      if Assigned(FFrames[i].FuncValue) then FFrames[i].FuncValue.Mark;
    end;
  finally
    FStackLock.Release; 
  end;
  // C23: mark chunk constants - prevents GC from sweeping constant children
  if Assigned(FActiveChunks) then
    for i := 0 to FActiveChunks.Count - 1 do
      if Assigned(FActiveChunks[i]) then
        TChunk(FActiveChunks[i]).MarkConstants;
end;

procedure TVM.EnsureInlineCache(MinSize: Integer);
var
  OldLen, NewLen, i: Integer;
begin
  if MinSize <= 0 then Exit;
  
  OldLen := Length(FGlobalCache);
  if OldLen >= MinSize then Exit;
  
  // Grow dengan pola doubling untuk mengurangi jumlah realokasi
  NewLen := OldLen;
  if NewLen < 64 then NewLen := 64;
  while NewLen < MinSize do
    NewLen := NewLen * 2;
  
  SetLength(FGlobalCache, NewLen);
  
  for i := OldLen to NewLen - 1 do
  begin
    FGlobalCache[i].VarName := '';
    FGlobalCache[i].CachedItem := nil;
    FGlobalCache[i].TypeDef := nil;
    FGlobalCache[i].PropIndex := -1;
    FGlobalCache[i].Valid := False;
    
    // ✅ C-3
    FGlobalCache[i].GVarName := '';
    FGlobalCache[i].GItem := nil;
    FGlobalCache[i].GRoot := nil;
    FGlobalCache[i].GGen := 0;
    FGlobalCache[i].GValid := False;
  end;
end;

procedure TVM.InitInlineCache(CodeCount: Integer);
var
  i: Integer;
begin
  EnsureInlineCache(CodeCount);
  
  for i := 0 to CodeCount - 1 do
  begin
    // Field method-call cache
    FGlobalCache[i].VarName := '';
    FGlobalCache[i].CachedItem := nil;
    FGlobalCache[i].TypeDef := nil;
    FGlobalCache[i].PropIndex := -1;
    FGlobalCache[i].Valid := False;
    
    // ✅ C-3: field global cache
    FGlobalCache[i].GVarName := '';
    FGlobalCache[i].GItem := nil;
    FGlobalCache[i].GRoot := nil;
    FGlobalCache[i].GGen := 0;
    FGlobalCache[i].GValid := False;
  end;
end;

procedure TVM.ClearInlineCache;
var
  i: Integer;
begin
  for i := 0 to High(FGlobalCache) do
  begin
    FGlobalCache[i].VarName := '';
    FGlobalCache[i].CachedItem := nil;
    FGlobalCache[i].TypeDef := nil;
    FGlobalCache[i].PropIndex := -1;
    FGlobalCache[i].Valid := False;
    
    // ✅ C-3
    FGlobalCache[i].GVarName := '';
    FGlobalCache[i].GItem := nil;
    FGlobalCache[i].GRoot := nil;
    FGlobalCache[i].GGen := 0;
    FGlobalCache[i].GValid := False;
  end;
end;

function TVM.Run(Chunk: TChunk; IsResume: Boolean = False): TValue;
var
  CurrentFrame: PCallFrame; 
  ResultVal: TValue;
  TempScope: TSymbolTable;
  Inst: TInstruction;
  a, b, c, TmpC, TempVal, TargetObj: TValue;
  VarName, StrKey: string;
  EvalArgs: TObjectList;
  ArgArr: array of TValue;
  i, idx,ArgCount, MethodIdx: Integer;
  FoundItem: Boolean;
  STrace: string;
  TempKeys: TStringArray;
  ParamVM: TVM; 
  TempChunk: TChunk;
  ErrDict: TDictValue;
  
  VStart, VEnd, VStep: TValue;
  IterArr: TValueList;  
  
  CurrentTime: QWord;
  CurrentLine, CurrentCol: Integer;
  NewDef: TTypeDefinition;
  PInst: PInstruction;
  LoopActive: Boolean;
  scan : integer;
  
  CacheSlot: PPerThreadCacheSlot;
  LookupRoot: TSymbolTable;
  LookupItem: PHashItem;

  ThrownVal : TValue; Handled : Boolean;
  ReRaiseErr : EScriptRuntimeError;
  ReRaiseBanner : string;
  
  function VM_SafeDivide(A, B: Double): Double; inline;
  begin
    if IsZero(B) or SameValue(B, 0.0, 1E-15) then 
      errMSG.callerror(12, 'Division by zero', errMSG.xrow, errMSG.xcol); 
    Result := A / B;
  end;
  
  function VM_SafeMod(A, B: Double): Double; inline;
  begin
    if IsZero(B) or SameValue(B, 0.0, 1E-15) then 
      errMSG.callerror(12, 'Modulo by zero', errMSG.xrow, errMSG.xcol); 
    Result := A - (B * math.Floor(A / B));
  end;

  function ExceptionMatchesType(Thrown: TValue; const TypeName: string): Boolean;
  var
    ClassVal: TValue;
  begin
    Result := False;
    if TypeName = '' then Exit(True);   // wildcard
    if not Assigned(Thrown) then Exit(False);
    
    case Thrown.DataType of
      dtObject:
        begin
          if Assigned(Thrown.ObjVal) and Assigned(Thrown.ObjVal.Definition) then
            Result := Thrown.ObjVal.Definition.Name = TypeName;
        end;
      dtDict:
        begin
          ClassVal := Thrown.DictVal.GetValueClone('__class');
          if Assigned(ClassVal) then
          begin
            try
              Result := (ClassVal.DataType = dtString) and (ClassVal.StrVal = TypeName);
            finally
              ClassVal.Free;   // ✅ aman — ini clone milik kita
            end;
          end;
        end;
      dtString:
        Result := Thrown.StrVal = TypeName;
    end;
  end;
  
  procedure PushSpreadArray(TargetArray: TValue); inline;
  var
    SpreadIdx, SpreadCount: Integer;
  begin
    if TargetArray.DataType <> dtArray then
      errMSG.callerror(109, 'TVM.Run (Spread Argument harus berupa Array)', errMSG.xrow, errMSG.xcol);

    SpreadCount := TargetArray.ArrayVal.Count;
    TargetArray.ArrayVal.FLock.Acquire;
    try
      for SpreadIdx := 0 to SpreadCount - 1 do
        Push(TargetArray.ArrayVal[SpreadIdx].Clone); 
    finally
      TargetArray.ArrayVal.FLock.Release;
    end;
  end;
  
  procedure CleanStackTo(TargetIndex: Integer); inline;
  begin
    if TargetIndex < 0 then TargetIndex := 0;
    
    FStackLock.Acquire; 
    try
      while FTop > TargetIndex do 
      begin
        Dec(FTop);
        if Assigned(FStack[FTop]) then 
        begin
          FStack[FTop].Free;
          FStack[FTop] := nil; 
        end;
      end;
    finally
      FStackLock.Release;
    end;
  end;
  
  procedure SetupFrame(FuncTarget: TValue; AArgCount, BaseSlotIndex: Integer);
  var
    NewFrame: PCallFrame;
    Idx: Integer;
    ParamVM: TVM;
    EnvCreated: Boolean;  // ← new
  begin
    if FFrameCount >= MAX_CALL_STACK then
      errMSG.callerror(88, 'SetupFrame', errMSG.xrow, errMSG.xcol);
  
    NewFrame := @FFrames[FFrameCount];
    NewFrame^.FuncValue := FuncTarget;
    NewFrame^.Chunk := FuncTarget.FuncVal.Chunk;
    NewFrame^.IP := 0;
    NewFrame^.BaseSlot := BaseSlotIndex;
    NewFrame^.BaseLockDepth := FLockDepth;
    NewFrame^.Env := nil;
  
    if Assigned(NewFrame^.Chunk) then
    begin
      NewFrame^.Chunk.AcquireUse;
      if not Assigned(FActiveChunks) then
        FActiveChunks := TList.Create;
      FActiveChunks.Add(NewFrame^.Chunk);
      EnsureInlineCache(NewFrame^.Chunk.CodeCount);
    end;
    
    EnvCreated := False;
    try
      if Assigned(FuncTarget.ClosureEnv) then
        NewFrame^.Env := TSymbolTable.Create(FuncTarget.ClosureEnv)
      else if Assigned(FEnv) then
        NewFrame^.Env := TSymbolTable.Create(FEnv.GetGlobal)
      else
        NewFrame^.Env := TSymbolTable.Create(nil);
      EnvCreated := True;
  
      if Assigned(FuncTarget.BoundSelf) then
        NewFrame^.Env.DefineVar('self', FuncTarget.BoundSelf.Clone);
  
      for Idx := AArgCount to Length(FuncTarget.FuncVal.Params) - 1 do
      begin
        if Assigned(FuncTarget.FuncVal.Params[Idx].DefaultChunk) then
        begin
          ParamVM := TVM.Create(NewFrame^.Env);
          try
            Push(ParamVM.Run(FuncTarget.FuncVal.Params[Idx].DefaultChunk));
          finally
            ParamVM.Free;
          end;
        end
        else
          Push(TValue.CreateNull);
      end;
  
      Inc(FFrameCount);
      CurrentFrame := @FFrames[FFrameCount - 1];
  
      if Assigned(FContext) and Assigned(FContext.Profiler)
         and FContext.Profiler.Enabled then
        FContext.Profiler.EnterFunction(FuncTarget.FuncVal.Name);
    except
      if EnvCreated and Assigned(NewFrame^.Env) then
      begin
        NewFrame^.Env.Release;
        NewFrame^.Env := nil;
      end;
      if Assigned(NewFrame^.Chunk) then
      begin
        if Assigned(FActiveChunks) then
          FActiveChunks.Remove(NewFrame^.Chunk);
        NewFrame^.Chunk.ReleaseUse;
        NewFrame^.Chunk := nil;
      end;
      raise;
    end;
  end;

  function FetchLocal(IndexOffset: Integer): TValue; inline;
  var 
    AbsIdx: Integer;
  begin
    AbsIdx := CurrentFrame^.BaseSlot + IndexOffset;
    if (AbsIdx < 0) or (AbsIdx >= STACK_MAX) then
      errMSG.callerror(105,'TVM.Run',CurrentLine, CurrentCol);
    
    if Assigned(FStack[AbsIdx]) then Result := FStack[AbsIdx].Clone
    else Result := TValue.CreateNull;
  end;

  procedure StoreLocal(IndexOffset: Integer; ValToStore: TValue); inline;
  var
    AbsIdx: Integer;
    OldVal: TValue;
  begin
    AbsIdx := CurrentFrame^.BaseSlot + IndexOffset;
    if (AbsIdx < 0) or (AbsIdx >= STACK_MAX) then
      errMSG.callerror(106,'TVM.Run',CurrentLine, CurrentCol);
      
    OldVal := FStack[AbsIdx];
    FStack[AbsIdx] := ValToStore;
    
    if Assigned(OldVal) and (Pointer(OldVal) <> Pointer(ValToStore)) then 
      OldVal.Free;
  end;

  procedure TeardownCurrentFrame;
  var
    SavedEnv: TSymbolTable;
    Scan: Integer;
  begin
    // 1. Unlock semua lock yang di-hold di frame ini
    while FLockDepth > CurrentFrame^.BaseLockDepth do
    begin
      ScriptLock.Release;
      Dec(FLockDepth);
    end;
  
    // 2. Drop exception handlers
    while (FExceptionCount > 0) and 
          (FExceptions[FExceptionCount - 1].FrameIdx = FFrameCount - 1) do
      Dec(FExceptionCount);
  
    // 3. Bersihkan stack slot frame ini
    CleanStackTo(CurrentFrame^.BaseSlot);
  
    // 4. Buang slot return-address
    if CurrentFrame^.BaseSlot > 0 then 
    begin
      FStackLock.Acquire;
      try
        if FTop > 0 then
        begin
          Dec(FTop);
          if Assigned(FStack[FTop]) then 
          begin
             FStack[FTop].Free;
             FStack[FTop] := nil; 
          end;
        end;
      finally
        FStackLock.Release;
      end;
    end;
  
    // 5. Release Env
    SavedEnv := CurrentFrame^.Env;
    CurrentFrame^.Env := nil;
    if Assigned(SavedEnv) then 
      SavedEnv.Release;
  
    // ✅ TAHAP A FIX: ReleaseUse chunk frame ini jika bukan root.
    //    Root chunk sudah di-track di TVM.Run dan di-release di Destroy.
    //    Nested chunks di-track saat SetupFrame.
    if (FFrameCount > 1) and Assigned(CurrentFrame^.Chunk) then
    begin
      // Hapus dari FActiveChunks (cari dari belakang).
      if Assigned(FActiveChunks) then
      begin
        for Scan := FActiveChunks.Count - 1 downto 0 do
        begin
          if Pointer(FActiveChunks[Scan]) = Pointer(CurrentFrame^.Chunk) then
          begin
            FActiveChunks.Delete(Scan);
            CurrentFrame^.Chunk.ReleaseUse;
            Break;
          end;
        end;
      end;
    end;
  
    // profiler exit
    if Assigned(FContext) and Assigned(FContext.Profiler) 
       and FContext.Profiler.Enabled then
      FContext.Profiler.ExitFunction;
  
    Dec(FFrameCount);
  end;

  procedure HandleMethodCall(IsSpread: Boolean; ArgCountFromInst: Integer; const MethodName: string); inline;
  var
    CallTarget, FuncRef: TValue;
    TargetBaseIdx, IdxMethod: Integer;
    //LocalCacheDef: Pointer;
    //LocalCacheIdx: Integer;
    CallCacheSlot: PPerThreadCacheSlot;
  begin
    TargetBaseIdx := FTop - ArgCountFromInst - 1;
    CallTarget := FStack[TargetBaseIdx];
  
    if CallTarget.DataType in [dtArray, dtString, dtDict, dtDLLHandle] then
    begin
      SetLength(ArgArr, ArgCountFromInst);
      for IdxMethod := 0 to ArgCountFromInst - 1 do
        ArgArr[IdxMethod] := FStack[TargetBaseIdx + 1 + IdxMethod];
        
      try 
        ResultVal := ExecuteNativeTypeMethod(CallTarget, MethodName, ArgArr);
      finally 
        CleanStackTo(TargetBaseIdx); 
      end;
      Push(ResultVal);
    end else 
    if CallTarget.DataType = dtObject then
    begin
      if CallTarget.ObjVal.Members.HasVar(MethodName) then
      begin
        FuncRef := CallTarget.ObjVal.Members.GetVar(MethodName);
        if FuncRef.DataType = dtNative then
        begin
          EvalArgs := TObjectList.Create(False); 
          try
            for IdxMethod := TargetBaseIdx + 1 to FTop - 1 do 
                EvalArgs.Add(FStack[IdxMethod]); 
            ResultVal := FuncRef.NativeFunc(EvalArgs, CurrentFrame^.Env); 
          finally 
            EvalArgs.Free; 
          end;
          CleanStackTo(TargetBaseIdx);
          Push(ResultVal); 
        end
        else if FuncRef.DataType = dtFunction then SetupFrame(FuncRef, ArgCountFromInst, TargetBaseIdx + 1)
        else errMSG.callerror(126,'TVM.Run',CurrentLine, CurrentCol); 
        // PERBAIKAN: Jangan memanggil FuncRef.Free karena FuncRef adalah referensi dari TSymbolTable/Members
      end else
      begin
        PInst := @CurrentFrame^.Chunk.Code[CurrentFrame^.IP - 1];
        //LocalCacheDef := PInst^.CacheTypeDef;
        //LocalCacheIdx := PInst^.CacheIdx;
  
        CallCacheSlot := @FGlobalCache[CurrentFrame^.IP - 1];
        
        if CallCacheSlot^.Valid and 
           (CallCacheSlot^.VarName = MethodName) and
           (CallCacheSlot^.TypeDef = Pointer(CallTarget.ObjVal.Definition)) and
           (CallCacheSlot^.PropIndex >= 0) and
           (CallCacheSlot^.PropIndex < CallTarget.ObjVal.Definition.Methods.Count) and
           (CallTarget.ObjVal.Definition.Methods.Keys[CallCacheSlot^.PropIndex] = MethodName) then
        begin
          MethodIdx := CallCacheSlot^.PropIndex; 
        end else
        begin
          MethodIdx := CallTarget.ObjVal.Definition.Methods.IndexOf(MethodName);
          if MethodIdx = -1 then 
            errMSG.callerror(17, 'TVM.Run (Method tidak ditemukan)', CurrentLine, CurrentCol); 
      
          // Update per-thread cache
          CallCacheSlot^.VarName := MethodName;
          CallCacheSlot^.TypeDef := Pointer(CallTarget.ObjVal.Definition);
          CallCacheSlot^.PropIndex := MethodIdx;
          CallCacheSlot^.Valid := True;
        end;
        
        a := TValue.CreateFunc(CallTarget.ObjVal.Definition.Methods.Data[MethodIdx], nil, CallTarget.Clone);
        try SetupFrame(a, ArgCountFromInst, TargetBaseIdx + 1); finally a.Free; end;
      end;
    end
    else errMSG.callerror(127, 'TVM.Run', CurrentLine, CurrentCol);
  end;

  
begin
  if not IsResume then
  begin
    // ✅ TAHAP A — BUG-1: Acquire chunk use dan catat untuk release nanti.
    Chunk.AcquireUse;
    if not Assigned(FActiveChunks) then
      FActiveChunks := TList.Create;
    FActiveChunks.Add(Chunk);
  
    // ✅ TAHAP A — BUG-5: Reset flag HasResult untuk eksekusi baru
    FHasResult := False;
  
    FState := vmRunning;
    FStartTime := GetTickCount64; 
    FInstructionCount := 0;

    FTop := 0;
    FExceptionCount := 0; 

    FFrameCount := 1;
    FFrames[0].FuncValue := nil;
    FFrames[0].Chunk := Chunk;
    FFrames[0].IP := 0;
    FFrames[0].BaseSlot := 0;
    FFrames[0].Env := FEnv;
    FEnv.Retain;
    CurrentFrame := @FFrames[0];
    
    // ✅ FIX P1.8: Init per-thread inline cache (root chunk).
    //    Nested chunks akan di-grow on demand via EnsureInlineCache di SetupFrame.
    InitInlineCache(Chunk.CodeCount);
  end else
  begin
    CurrentFrame := @FFrames[FFrameCount - 1];
    FState := vmRunning;
  end;
  
  LoopActive := True;
  while LoopActive do
  begin
    try
      while CurrentFrame^.IP < CurrentFrame^.Chunk.CodeCount do
      begin
        CurrentLine := CurrentFrame^.Chunk.Lines[CurrentFrame^.IP];
        CurrentCol := CurrentFrame^.Chunk.Cols[CurrentFrame^.IP];
    
        errMSG.xrow := CurrentLine;
        errMSG.xcol := CurrentCol;
      
        Inst := CurrentFrame^.Chunk.Code[CurrentFrame^.IP];
      
        Inc(CurrentFrame^.IP);
      
        if GDebugEnabled then
          Inc(GDebugOpcodeCounts[Inst.OpCode]);

        Inc(FInstructionCount);
        if (FInstructionCount and (WATCHDOG_CHECK_INTERVAL - 1)) = 0 then
        begin
          if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then
            errMSG.callerror(91, 'TVM.Run (Dihentikan Paksa oleh Sistem)', CurrentLine, CurrentCol);
        
          if (FMaxInstructions > 0) and (FInstructionCount > FMaxInstructions) then errMSG.callerror(89,'TVM.Run',CurrentLine, CurrentCol); 
          if (FMaxExecTimeMs > 0) then begin
            CurrentTime := GetTickCount64;
            if (CurrentTime - FStartTime) > FMaxExecTimeMs then errMSG.callerror(90,'TVM.Run',CurrentLine, CurrentCol); 
          end;
          if Assigned(FOnExecutionHook) then begin
            if not FOnExecutionHook(Self, FInstructionCount, GetTickCount64 - FStartTime) then errMSG.callerror(91,'TVM.Run',CurrentLine, CurrentCol); 
          end;
        
          idx := 0; 
          if Assigned(FContext) then
          begin
            // Per-engine GC trigger
            // Major GC jika memori > 70% quota ATAU Gen0 sangat besar
            if (GlobalMemQuota > 0) and 
               (GlobalMemUsage > (GlobalMemQuota * 7) div 10) then
              idx := 2
            else if Assigned(FContext.MemLock) and 
                    Assigned(FContext.Gen0Objects) then
            begin
              FContext.MemLock.Acquire;
              try
                // ✨ PATCH C: Threshold dinaikkan dari 4096 → 65536
                if FContext.Gen0Objects.Count > 65536 then idx := 1;
              finally 
                FContext.MemLock.Release; 
              end;
            end;
          end
          else
          begin
            // Fallback: single-instance mode (logika lama dengan threshold baru)
            if (InterlockedIncrement(TotalAllocations) and $FFFF) = 0 then 
              idx := 2
            else 
            begin
              if Assigned(MemLock) then 
              begin
                MemLock.Acquire;
                try
                  // ✨ PATCH C: Threshold dinaikkan 4096 → 65536
                  if Assigned(Gen0Objects) and (Gen0Objects.Count > 65536) then idx := 1; 
                finally 
                  MemLock.Release; 
                end;
              end;
            end;
          end;
          
          if idx > 0 then
            RunGarbageCollection(FEnv, idx = 2);        
        end;
 
        // debugger hook via context
        if Assigned(FContext) and Assigned(FContext.DebugServer) 
           and FContext.DebugServer.Enabled then
          FContext.DebugServer.PollDebugger(Self, CurrentLine);
          
        { v1.11.46: Phase 0 profiling counter }
        if GProfileEnabled then
          Inc(GProfileCounts[Inst.OpCode]);

        case Inst.OpCode of
          opcTryBegin:
            begin
                if FExceptionCount >= 32 then 
                  raise EScriptFatalError.CreateFmt(
                    'VM PANIC (Error 92): Max Try-Catch Depth Exceeded di Baris %d', 
                    [CurrentLine]); 
                
                FExceptions[FExceptionCount].CatchIP := CurrentFrame^.IP + Inst.Operand;
                FExceptions[FExceptionCount].FrameIdx := FFrameCount - 1;
                FExceptions[FExceptionCount].BaseTop := FTop;
                FExceptions[FExceptionCount].BaseLockDepth := FLockDepth;
                
                // ✅ C-4: simpan type filter ('' = wildcard)
                if Inst.Operand2 < 0 then
                  FExceptions[FExceptionCount].TypeName := ''
                else if (Inst.Operand2 < CurrentFrame^.Chunk.Constants.Count) 
                        and (CurrentFrame^.Chunk.Constants[Inst.Operand2].DataType = dtString) then
                  FExceptions[FExceptionCount].TypeName := 
                    CurrentFrame^.Chunk.Constants[Inst.Operand2].StrVal
                else
                  FExceptions[FExceptionCount].TypeName := '';
                
                Inc(FExceptionCount);
            end;
          opcTryEnd:
            begin
                if FExceptionCount > 0 then Dec(FExceptionCount);
            end;

          opcLock: 
            begin
                ScriptLock.Acquire;
                Inc(FLockDepth);
            end;
            
          opcUnlock: 
            begin 
                if FLockDepth > 0 then 
                begin
                  Dec(FLockDepth);
                  ScriptLock.Release; 
                end;
            end;
            
          opcConstant: 
            begin
                if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.Constants.Count) then
                  errMSG.callerror(93,'TVM.Run',CurrentLine, CurrentCol); 
                Push(CurrentFrame^.Chunk.Constants[Inst.Operand].Clone);
            end;
            
          opcNull:     Push(TValue.CreateNull);
          opcTrue:     Push(TValue.CreateBool(True));
          opcFalse:    Push(TValue.CreateBool(False));
          
          opcPop:        Pop.Free;
          opcDup:
            begin
                if FTop < 1 then 
                  errMSG.callerror(94,'TVM.Run',CurrentLine, CurrentCol); 
                Push(FStack[FTop - 1].Clone);
            end;
            
          opcAdd: 
            begin 
                if (FTop >= 2) and (FStack[FTop-2].DataType = dtNumeric) and (FStack[FTop-1].DataType = dtNumeric) then
                begin
                  if FStackLockEnabled then FStackLock.Acquire;
                  try
                    TmpC := FStack[FTop-2];
                    a := FStack[FTop-1];
                    FStack[FTop-2] := TValue.CreateNum(TmpC.FNumVal + a.FNumVal);
                    Dec(FTop);
                    FStack[FTop] := nil;
                  finally
                    if FStackLockEnabled then FStackLock.Release;
                  end;
                  
                  if Assigned(TmpC) then TmpC.Free; 
                  if Assigned(a) then a.Free; 
                end else 
                begin
                  b := Pop; 
                  try
                    a := Pop; 
                    try 
                        if (a.DataType = dtString) or (b.DataType = dtString) then
                          Push(Helper_MergeStrings(a, b)) 
                        else if (a.DataType = dtArray) and (b.DataType = dtArray) then
                          Push(Helper_MergeArrays(a, b))
                        else if (a.DataType = dtObject) then
                        begin
                          if a.ObjVal.Members.HasVar('__add__') or (a.ObjVal.Definition.Methods.IndexOf('__add__') <> -1) then
                            Push(CallMagicMethod(a, '__add__', [b]))
                          else
                            errMSG.callerror(95,'TVM.Run',CurrentLine, CurrentCol); 
                        end
                        else
                          errMSG.callerror(96,'TVM.Run',CurrentLine, CurrentCol); 
                    finally a.Free; end; 
                  finally b.Free; end;
                end;
            end;

          opcSub, opcMul, opcDiv, opcMod:
            begin 
                if (FTop >= 2) and (FStack[FTop-2].DataType = dtNumeric) and (FStack[FTop-1].DataType = dtNumeric) then
                begin
                  if FStackLockEnabled then FStackLock.Acquire;
                  try
                    case Inst.OpCode of
                      opcSub: FStack[FTop-2].FNumVal := FStack[FTop-2].FNumVal - FStack[FTop-1].FNumVal;
                      opcMul: FStack[FTop-2].FNumVal := FStack[FTop-2].FNumVal * FStack[FTop-1].FNumVal;
                      opcDiv: FStack[FTop-2].FNumVal := VM_SafeDivide(FStack[FTop-2].FNumVal, FStack[FTop-1].FNumVal);
                      opcMod: FStack[FTop-2].FNumVal := VM_SafeMod(FStack[FTop-2].FNumVal, FStack[FTop-1].FNumVal);
                    end;
                    Dec(FTop);
                    TmpC := FStack[FTop]; 
                    FStack[FTop] := nil;
                  finally
                    if FStackLockEnabled then FStackLock.Release;
                  end;
                  
                  // Pembebasan memori (Destructor) dilakukan dengan aman di luar Lock untuk menghindari Deadlock
                  if Assigned(TmpC) then TmpC.Free; 
                end else
                
                begin
                  // Penyatuan Fallback untuk optimasi cache CPU
                  b := Pop;  
                  try 
                    a := Pop;
                    try
                        if (Inst.OpCode = opcMul) and (a.DataType = dtString) and (b.DataType = dtNumeric) then
                          Push(Helper_StringMultiply(a.StrVal, Trunc(b.NumVal)))
                        else if (Inst.OpCode = opcMul) and (a.DataType = dtNumeric) and (b.DataType = dtString) then
                          Push(Helper_StringMultiply(b.StrVal, Trunc(a.NumVal)))
                        else if (a.DataType = dtObject) then
                        begin
                           case Inst.OpCode of
                             opcSub: StrKey := '__sub__';
                             opcMul: StrKey := '__mul__';
                             opcDiv: StrKey := '__div__';
                             opcMod: StrKey := '__mod__';
                           end;
                           if a.ObjVal.Members.HasVar(StrKey) or (a.ObjVal.Definition.Methods.IndexOf(StrKey) <> -1) then
                             Push(CallMagicMethod(a, StrKey, [b]))
                           else 
                             errMSG.callerror(97,'TVM.Run (Math Op tidak dikenali Object)',CurrentLine, CurrentCol);
                        end
                        else 
                          errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol); 
                    finally a.Free; end;
                  finally b.Free; end; 
                end;
            end;

          opcEqual:    
            begin 
                b := Pop; 
                try 
                  a := Pop; 
                  try
                    // : Gunakan Helper Universal yang sudah ada
                    Push(TValue.CreateBool(ValuesAreEqual(a, b)));
                  finally
                    a.Free;
                  end;
                finally  
                  b.Free; 
                end; 
            end;
           
          opcLess, opcGreater, opcLessEq, opcGreaterEq:
            begin 
                b := Pop; 
                try 
                  a := Pop; 
                  try
                    if (a.DataType = dtNumeric) and (b.DataType = dtNumeric) then 
                    begin
                        case Inst.OpCode of
                          opcLess:        Push(TValue.CreateBool(a.NumVal < b.NumVal));
                          opcGreater:   Push(TValue.CreateBool(a.NumVal > b.NumVal));
                          opcLessEq:    Push(TValue.CreateBool(a.NumVal <= b.NumVal));
                          opcGreaterEq: Push(TValue.CreateBool(a.NumVal >= b.NumVal));
                        end;
                    end else 
                    if (a.DataType = dtString) and (b.DataType = dtString) then 
                    begin
                        case Inst.OpCode of
                          opcLess:        Push(TValue.CreateBool(a.StrVal < b.StrVal));
                          opcGreater:   Push(TValue.CreateBool(a.StrVal > b.StrVal));
                          opcLessEq:    Push(TValue.CreateBool(a.StrVal <= b.StrVal));
                          opcGreaterEq: Push(TValue.CreateBool(a.StrVal >= b.StrVal));
                        end;
                    end else 
                        errMSG.callerror(101,'TVM.Run',CurrentLine, CurrentCol); 
                  finally
                    a.Free; 
                  end;
                finally 
                  b.Free; 
                end; 
            end;

          opcNotEqual: 
            begin 
                b := Pop; 
                try 
                  a := Pop; 
                  try
                    // : Gunakan Helper Universal yang sudah ada dengan negasi
                    Push(TValue.CreateBool(not ValuesAreEqual(a, b)));
                  finally
                    a.Free;
                  end;
                finally  
                  b.Free; 
                end; 
            end; 
            
          opcIn:
            begin
                b := Pop; 
                a := Pop; 
                FoundItem := False;
                try
                  if b.DataType = dtArray then
                  begin
                    b.ArrayVal.FLock.Acquire;
                    try
                        for i := 0 to b.ArrayVal.Count - 1 do
                        begin
                          // --- : Gunakan Helper Universal ---
                          if ValuesAreEqual(a, b.ArrayVal[i]) then
                          begin
                            FoundItem := True;
                            Break;
                          end;
                        end;
                        Push(TValue.CreateBool(FoundItem));
                    finally b.ArrayVal.FLock.Release; end;
                  end
                  else if b.DataType = dtDict then
                  begin
                    if a.DataType <> dtString then 
                        errMSG.callerror(57,'TVM.Run',CurrentLine, CurrentCol); 
                   
                    Push(TValue.CreateBool(b.DictVal.HasKey(a.StrVal)));
                  end
                  else if b.DataType = dtString then
                  begin
                    if a.DataType <> dtString then 
                        errMSG.callerror(58,'TVM.Run',CurrentLine, CurrentCol); 
                    Push(TValue.CreateBool(Pos(a.StrVal, b.StrVal) > 0));
                  end
                  else 
                    errMSG.callerror(39,'TVM.Run',CurrentLine, CurrentCol); 
                finally
                  a.Free; b.Free;
                end;
            end;

          opcNegate:
            begin
                a := Pop;
                try
                  if a.DataType <> dtNumeric then 
                    errMSG.callerror(2,'TVM.Run',CurrentLine, CurrentCol); 
                  Push(TValue.CreateNum(-a.NumVal));
                finally a.Free; end;
            end;
            
          opcNot:
            begin
                a := Pop;
                try Push(TValue.CreateBool(not a.IsTrue)); finally a.Free; end;
            end;

          opcGetVar, opcGetGlobal:
            begin
              if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(102, 'TVM.Run', CurrentLine, CurrentCol);
          
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              
              CacheSlot := @FGlobalCache[CurrentFrame^.IP - 1];
              
              if CacheSlot^.GValid
                 and (CacheSlot^.GVarName = VarName)
                 and (CacheSlot^.GItem <> nil)
                 and (CacheSlot^.GRoot = Pointer(CurrentFrame^.Env.GetGlobal))
                 and Assigned(CacheSlot^.GItem^.Value)
                 and (TSymbolTable(CacheSlot^.GRoot).Generation = CacheSlot^.GGen) then
              begin
                // ─── FAST PATH ───
                Push(CacheSlot^.GItem^.Value.Clone);
              end
              else
              begin
                // ─── SLOW PATH ───
                Push(CurrentFrame^.Env.GetVar(VarName));
                
                // Refresh cache: hanya cache jika entry ada di ROOT env
                LookupRoot := CurrentFrame^.Env.GetGlobal;
                LookupItem := LookupRoot.FindLocalEntry(VarName);
                
                if (LookupItem <> nil) and Assigned(LookupItem^.Value) then
                begin
                  CacheSlot^.GVarName := VarName;
                  CacheSlot^.GItem := LookupItem;
                  CacheSlot^.GRoot := Pointer(LookupRoot);
                  CacheSlot^.GGen := LookupRoot.Generation;
                  CacheSlot^.GValid := True;
                end
                else
                begin
                  // Bukan global — biarkan, next read akan retry
                  CacheSlot^.GValid := False;
                  CacheSlot^.GItem := nil;
                end;
              end;
            end;
            
          opcDefineVar, opcDefineGlobal, opcDefineConstGlobal:
            begin
              if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(103, 'TVM.Run', CurrentLine, CurrentCol);
          
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              a := Pop;
              try
                CurrentFrame^.Env.DefineVar(VarName, a,
                  Inst.OpCode = opcDefineConstGlobal);
              except
                // DefineVar SUDAH Free(a) pada error path
                raise;
              end;
            end;

          opcDefineOrReplaceGlobal:
            begin
              if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(103, 'TVM.Run', CurrentLine, CurrentCol);
              
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              a := Pop;
              try
                CurrentFrame^.Env.DefineOrReplaceVar(VarName, a, Inst.Operand2 = 1);
              except
                raise;
              end;
            end;
            
          opcSetVar, opcSetGlobal:
            begin
              if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(104, 'TVM.Run', CurrentLine, CurrentCol);
          
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              a := Pop;
              try
                CurrentFrame^.Env.AssignVar(VarName, a);
              except
                // AssignVar SUDAH Free(a) pada error path — JANGAN Free lagi di sini
                raise;
              end;
            end;

          opcGetLocal: Push(FetchLocal(Inst.Operand));
          opcSetLocal: StoreLocal(Inst.Operand, Pop);

          opcPopLocals:
            begin
                for i := 1 to Inst.Operand do 
                begin
                  // PROTEKSI MEMORI: Hentikan pemotongan jika menyentuh batas aman frame saat ini
                  if FTop <= CurrentFrame^.BaseSlot then Break; 
                  
                  Dec(FTop);
                  if Assigned(FStack[FTop]) then 
                  begin
                    FStack[FTop].Free;
                    FStack[FTop] := nil;
                  end;
                end;
            end;
            
          opcPopLocalsKeepTop:
            begin
              FStackLock.Acquire; 
              try
                if FTop <= CurrentFrame^.BaseSlot then
                  errMSG.callerror(107,'TVM.Run',CurrentLine, CurrentCol); 
                 
                Dec(FTop);
                ResultVal := FStack[FTop]; // Amankan Return Value
                FStack[FTop] := nil;
                
                i := FTop - Inst.Operand;
                if i < CurrentFrame^.BaseSlot then 
                  i := CurrentFrame^.BaseSlot;
                  
                while FTop > i do 
                begin
                  Dec(FTop);
                  if Assigned(FStack[FTop]) then 
                  begin
                    FStack[FTop].Free; // Bebaskan instan! Tanpa Array sementara.
                    FStack[FTop] := nil;
                  end;
                end;
                
                FStack[FTop] := ResultVal; // Kembalikan Return Value ke puncak stack
                Inc(FTop);
              finally
                FStackLock.Release;
              end;
            end;

          opcJump: 
            begin
                if (CurrentFrame^.IP + Inst.Operand < 0) or (CurrentFrame^.IP + Inst.Operand > CurrentFrame^.Chunk.CodeCount) then
                  errMSG.callerror(108,'TVM.Run',CurrentLine, CurrentCol); 
                
                Inc(CurrentFrame^.IP, Inst.Operand);
            end;
            
          opcJumpIfFalse:
            begin
                a := Pop;
                if not a.IsTrue then 
                begin
                  if (CurrentFrame^.IP + Inst.Operand < 0) or (CurrentFrame^.IP + Inst.Operand > CurrentFrame^.Chunk.CodeCount) then
                  begin
                    a.Free;
                    errMSG.callerror(108,'TVM.Run',CurrentLine, CurrentCol); 
                  end;
                  Inc(CurrentFrame^.IP, Inst.Operand);
                end;
                a.Free;
            end;

          opcCall:
            begin
                ArgCount := Inst.Operand;
                
                if (FTop < ArgCount + 1) or (FTop < 1) then 
                  errMSG.callerror(109, 'TVM.Run (Stack Underflow pada pemanggilan fungsi)', errMSG.xrow, errMSG.xcol); 
                  
                i := FTop - ArgCount - 1; 
                if (i < 0) or (i >= STACK_MAX) then
                  errMSG.callerror(109, 'TVM.Run (Pointer Stack Korup)', errMSG.xrow, errMSG.xcol);

                a := FStack[i]; 

                if a.DataType = dtNative then
                begin
                  EvalArgs := TObjectList.Create(False); 
                  try
                    for MethodIdx := i + 1 to FTop - 1 do 
                        EvalArgs.Add(FStack[MethodIdx]); 
                        
                    ResultVal := nil;
                    try
                        ResultVal := a.NativeFunc(EvalArgs, CurrentFrame^.Env); 
                    finally
                        CleanStackTo(i); 
                    end;
                    
                    Push(ResultVal);
                  finally 
                    EvalArgs.Free; 
                  end;
                end
                else if a.DataType = dtFunction then
                begin
                  SetupFrame(a, ArgCount, i + 1);
                end
                else if (a.DataType = dtDict) and a.DictVal.HasKey('__native_simplified') then
                begin
                  SetLength(ArgArr, ArgCount);
                  for MethodIdx := 0 to ArgCount - 1 do
                    ArgArr[MethodIdx] := FStack[i + 1 + MethodIdx];
                  
                  try
                    ResultVal := CallNativeSimplified(a.DictVal, ArgArr);
                  finally
                    CleanStackTo(i);
                  end;
                  
                  Push(ResultVal);
                end
                else if (a.DataType = dtDict) and 
                                  a.DictVal.HasKey('__ffi_raw') and
                                  a.DictVal.HasKey('__ffi_sig') then
                begin
                  // ✨ PHASE 5: FFI call
                  SetLength(ArgArr, ArgCount);
                  for MethodIdx := 0 to ArgCount - 1 do
                    ArgArr[MethodIdx] := FStack[i + 1 + MethodIdx];
                  
                  try
                    ResultVal := CallFFIWrapped(a.DictVal, ArgArr);
                  finally
                    CleanStackTo(i);
                  end;
                  
                  Push(ResultVal);
                end
                else 
                  errMSG.callerror(110, 'TVM.Run (Target bukan fungsi)', errMSG.xrow, errMSG.xcol);             
            
            end;

          opcTailCall:
            begin
                ArgCount := Inst.Operand;
                if (FTop < ArgCount + 1) or (FTop < 1) then 
                  errMSG.callerror(109, 'TVM.Run (Stack Underflow pada pemanggilan fungsi)', errMSG.xrow, errMSG.xcol); 
                  
                i := FTop - ArgCount - 1; 
                if (i < 0) or (i >= STACK_MAX) then
                  errMSG.callerror(109, 'TVM.Run (Pointer Stack Korup)', errMSG.xrow, errMSG.xcol);

                a := FStack[i]; 
                
                if (a.DataType = dtDict) and 
                   a.DictVal.HasKey('__native_simplified') then
                begin
                  SetLength(ArgArr, ArgCount);
                  for MethodIdx := 0 to ArgCount - 1 do
                    ArgArr[MethodIdx] := FStack[i + 1 + MethodIdx];
                  
                  TargetObj := CallNativeSimplified(a.DictVal, ArgArr);
                  
                  TeardownCurrentFrame;
                  if FFrameCount = 0 then
                  begin
                    Result := TargetObj;
                    FHasResult := True;
                    Exit;
                  end;
                  
                  Push(TargetObj);
                  CurrentFrame := @FFrames[FFrameCount - 1];
                end
                else
                if a.DataType = dtNative then
                begin
                  EvalArgs := TObjectList.Create(False); 
                  try
                    for MethodIdx := i + 1 to FTop - 1 do EvalArgs.Add(FStack[MethodIdx]); 
                    
                    try
                      ResultVal := a.NativeFunc(EvalArgs, CurrentFrame^.Env); 
                    finally
                      CleanStackTo(i);
                    end;
                    
                    if Assigned(ResultVal) then
                    begin
                      TargetObj := ResultVal.DeepClone; 
                      ResultVal.Free; 
                    end else TargetObj := TValue.CreateNull;

                    TeardownCurrentFrame; 
                    if FFrameCount = 0 then begin Result := TargetObj; Exit; end;
                    
                    Push(TargetObj); 
                    CurrentFrame := @FFrames[FFrameCount - 1]; 
                  finally EvalArgs.Free; end;
                end else 
                if a.DataType = dtFunction then
                begin
                  SetLength(ArgArr, math.Max(ArgCount, Length(a.FuncVal.Params))); 
                  TargetObj := a.Clone; 
                  TempScope := nil; // Inisialisasi untuk proteksi
                  
                  try
                    for MethodIdx := 0 to ArgCount - 1 do
                        ArgArr[MethodIdx] := FStack[i + 1 + MethodIdx].Clone; 
                  
                    if Assigned(TargetObj.BoundSelf) then
                    begin
                      if Assigned(TargetObj.ClosureEnv) then TempScope := TSymbolTable.Create(TargetObj.ClosureEnv)
                      else TempScope := TSymbolTable.Create(FEnv.GetGlobal);
                      TempScope.DefineVar('self', TargetObj.BoundSelf.Clone);
                      TempScope.Retain; 
                    end else
                    begin
                      if Assigned(TargetObj.ClosureEnv) then TempScope := TargetObj.ClosureEnv
                      else TempScope := FEnv.GetGlobal;
                      TempScope.Retain; 
                    end;    
   
                    for MethodIdx := ArgCount to Length(TargetObj.FuncVal.Params) - 1 do
                    begin
                      if Assigned(TargetObj.FuncVal.Params[MethodIdx].DefaultChunk) then
                      begin
                        ParamVM := TVM.Create(TempScope);
                        try 
                          ArgArr[MethodIdx] := ParamVM.Run(TargetObj.FuncVal.Params[MethodIdx].DefaultChunk);
                        finally 
                          ParamVM.Free; 
                        end;
                      end
                      else ArgArr[MethodIdx] := TValue.CreateNull;
                    end;
                    
                    CleanStackTo(CurrentFrame^.BaseSlot - 1);
                    
                    Push(TargetObj); 
                    for MethodIdx := 0 to High(ArgArr) do 
                    begin
                      Push(ArgArr[MethodIdx]); 
                      ArgArr[MethodIdx] := nil; 
                    end;
                    
                  except
                    // PERBAIKAN 2: Tangkap dan bersihkan SEMUA alokasi jika default params gagal
                    if Assigned(TempScope) then TempScope.Release;
                    TargetObj.Free;
                    for MethodIdx := 0 to High(ArgArr) do if Assigned(ArgArr[MethodIdx]) then ArgArr[MethodIdx].Free;
                    SetLength(ArgArr, 0);
                    raise; 
                  end;
                  
                  CurrentFrame^.Env.Release; 
                  CurrentFrame^.Env := TempScope;
                  
                  CurrentFrame^.FuncValue := TargetObj.Clone; 
                  
                  if Assigned(FActiveChunks) 
                     and Assigned(CurrentFrame^.Chunk) 
                     and (FFrameCount > 1) then
                  begin
                    for Scan := FActiveChunks.Count - 1 downto 0 do
                    begin
                      if Pointer(FActiveChunks[Scan]) = Pointer(CurrentFrame^.Chunk) then
                      begin
                        FActiveChunks.Delete(Scan);
                        CurrentFrame^.Chunk.ReleaseUse;
                        Break;
                      end;
                    end;
                  end;
                  
                  CurrentFrame^.Chunk := TargetObj.FuncVal.Chunk;
                  CurrentFrame^.IP := 0; 
                  
                  // AcquireUse chunk baru untuk tracking
                  if Assigned(CurrentFrame^.Chunk) then
                  begin
                    CurrentFrame^.Chunk.AcquireUse;
                    if not Assigned(FActiveChunks) then
                      FActiveChunks := TList.Create;
                    FActiveChunks.Add(CurrentFrame^.Chunk);
                    EnsureInlineCache(CurrentFrame^.Chunk.CodeCount);
                  end;    
                  
                  SetLength(ArgArr, 0);
                end

                else errMSG.callerror(110, 'TVM.Run (TailCall)', errMSG.xrow, errMSG.xcol); 
            end;

          opcHalt:
            begin
                // FIX KRITIS: Teardown semua frame sampai root sebelum keluar.
                // Tanpa ini, Env dan FuncValue pada frame non-root akan bocor
                // ketika opcHalt dipanggil dari dalam fungsi (mis. sys.exit()).
                while FFrameCount > 1 do
                begin
                  CurrentFrame := @FFrames[FFrameCount - 1];
                  TeardownCurrentFrame;
                end;
                
                // ✅ TAHAP A — BUG-5: Ambil nilai teratas stack sebagai Result.
                //    Sebelumnya nilai ini dibuang dan selalu di-set ke Null,
                //    sehingga return value dari TempChunk wrapper (mis. di
                //    TScriptThread.Execute) hilang.
                if FTop > 0 then
                begin
                  Dec(FTop);
                  Result := FStack[FTop];
                  FStack[FTop] := nil;
                  if not Assigned(Result) then
                    Result := TValue.CreateNull;
                end
                else
                  Result := TValue.CreateNull;
                
                FHasResult := True;
                Break;
            end;
            
          opcBuildArray:
            begin
                ArgCount := Inst.Operand; 
                if FTop < ArgCount then errMSG.callerror(111,'TVM.Run',CurrentLine, CurrentCol); 
                if ArgCount > arrMax then errMSG.callerror(112,'TVM.Run',CurrentLine, CurrentCol); 

                SetLength(ArgArr, ArgCount); 
                FStackLock.Acquire; 
                try
                  for i := 0 to ArgCount - 1 do 
                  begin
                    ArgArr[i] := FStack[FTop - ArgCount + i];
                    FStack[FTop - ArgCount + i] := nil; 
                  end;
                  Dec(FTop, ArgCount); 
                finally
                  FStackLock.Release;
                end;

                a := TValue.CreateArray(TValueList.Create(True));
                try 
                  a.ArrayVal.Capacity := Max(a.ArrayVal.Capacity, ArgCount); 
                  for i := 0 to ArgCount - 1 do
                  begin
                    if Assigned(ArgArr[i]) then 
                    begin
                      a.ArrayVal.Add(ArgArr[i]);
                      // PERBAIKAN 1: Putuskan referensi lokal agar aman jika terjadi eksepsi
                      ArgArr[i] := nil; 
                    end
                    else a.ArrayVal.Add(TValue.CreateNull);
                  end;
                  SetLength(ArgArr, 0);
                except
                  for i := 0 to ArgCount - 1 do if Assigned(ArgArr[i]) then ArgArr[i].Free;
                  a.Free; 
                  raise;
                end;
                Push(a); 
            end;

          opcBuildDict:
            begin
                ArgCount := Inst.Operand * 2;
                if FTop < ArgCount then errMSG.callerror(120,'TVM.Run',CurrentLine, CurrentCol); 
                if Inst.Operand > arrMax then errMSG.callerror(121,'TVM.Run',CurrentLine, CurrentCol); 
          
                SetLength(ArgArr, ArgCount);
                FStackLock.Acquire;
                try
                  i := FTop - ArgCount;
                  for MethodIdx := 0 to ArgCount - 1 do
                  begin
                    ArgArr[MethodIdx] := FStack[i + MethodIdx];
                    FStack[i + MethodIdx] := nil;
                  end;
                  Dec(FTop, ArgCount);
                finally
                  FStackLock.Release;
                end;
                
                a := TValue.CreateDict(TDictValue.Create);
                try 
                  i := 0;
                  while i < ArgCount do
                  begin
                    if ArgArr[i].DataType <> dtString then errMSG.callerror(122,'TVM.Run',CurrentLine, CurrentCol); 
                    a.DictVal.SetValue(ArgArr[i].StrVal, ArgArr[i+1].Clone);
          
                    ArgArr[i].Free;     
                    ArgArr[i] := nil;   // <-- PERBAIKAN: Menghapus pointer agar aman di blok except
                    ArgArr[i+1].Free;   
                    ArgArr[i+1] := nil; // <-- PERBAIKAN: Menghapus pointer
                    Inc(i, 2);
                  end;
                  SetLength(ArgArr, 0);
                except
                  for MethodIdx := 0 to ArgCount - 1 do 
                    if Assigned(ArgArr[MethodIdx]) then ArgArr[MethodIdx].Free;
                  a.Free;
                  raise;
                end;
                Push(a); 
            end;

          opcGetIndex:
            begin
                b := Pop; 
                a := Pop; 
                try
                  if a.DataType = dtArray then
                  begin
                    if b.DataType <> dtNumeric then errMSG.callerror(6,'TVM.Run',CurrentLine, CurrentCol); 
                    
                    i := Trunc(b.NumVal);
                    TempVal := nil; 
                    
                    a.ArrayVal.FLock.Acquire;
                    try
                        if i < 0 then i := a.ArrayVal.Count + i; 
                        
                        if (i >= 0) and (i < a.ArrayVal.Count) and Assigned(a.ArrayVal[i]) then 
                          TempVal := a.ArrayVal[i].Clone
                        else TempVal := TValue.CreateNull;
                    finally a.ArrayVal.FLock.Release; end;
                    
                    Push(TempVal); 
                  end else 
                  if a.DataType = dtDict then
                  begin
                    if b.DataType <> dtString then errMSG.callerror(50,'TVM.Run',CurrentLine, CurrentCol); 
                    
                    TempVal := a.DictVal.GetValue(b.StrVal);
                    // PERBAIKAN LOGIKA: Harus di Clone untuk menjaga independensi objek di stack!
                    if Assigned(TempVal) then Push(TempVal.Clone) else Push(TValue.CreateNull);
                  end else 
                  if a.DataType = dtString then
                  begin
                    i := Trunc(b.NumVal);
                    if i < 0 then i := Length(a.StrVal) + i;
                    
                    if (i < 0) or (i >= Length(a.StrVal)) then errMSG.callerror(49,'TVM.Run',CurrentLine, CurrentCol); 
                    Push(TValue.CreateStr(a.StrVal[i + 1]));
                  end else 
                  if (a.DataType = dtObject) and (a.ObjVal.Members.HasVar('__getitem__') or (a.ObjVal.Definition.Methods.IndexOf('__getitem__') <> -1)) then
                    Push(CallMagicMethod(a, '__getitem__', [b]))
                  else errMSG.callerror(4,'TVM.Run',CurrentLine, CurrentCol); 

                finally a.Free; b.Free; end;
            end;

          opcSetIndex:
            begin
                c := nil; b := nil; a := nil; TargetObj := nil; 
                try
                  FStackLock.Acquire;
                  try
                    if FTop < 3 then 
                      raise EScriptFatalError.CreateFmt('VM PANIC (Error 84): Stack Underflow di SetIndex pada Baris %d', [CurrentLine]);
                    
                    Dec(FTop); c := FStack[FTop]; FStack[FTop] := nil;
                    Dec(FTop); b := FStack[FTop]; FStack[FTop] := nil;
                    Dec(FTop); a := FStack[FTop]; FStack[FTop] := nil;
                  finally FStackLock.Release; end;
                  
                  StrKey := CurrentFrame^.Chunk.Constants[Inst.Operand].StrVal; 
                  
                  if a.DataType = dtArray then
                  begin
                    if b.DataType <> dtNumeric then errMSG.callerror(6, 'TVM.Run', CurrentLine, CurrentCol); 
                        
                    i := Trunc(b.NumVal);
                    a.ArrayVal.FLock.Acquire;
                    try
                        if i < 0 then i := a.ArrayVal.Count + i;
                        if (i < 0) or (i >= arrMax) then errMSG.callerror(7, 'TVM.Run', CurrentLine, CurrentCol); 

                        if a.ArrayVal.Count <= i then a.ArrayVal.Capacity := Max(a.ArrayVal.Capacity, i + 1);
                        while a.ArrayVal.Count <= i do a.ArrayVal.Add(TValue.CreateNull);
                        
                        if (StrKey <> '') and (StrKey <> '=') then
                        begin
                           if Assigned(a.ArrayVal.Items[i]) then TargetObj := a.ArrayVal.Items[i].Clone
                           else TargetObj := TValue.CreateNull;
                           
                           try
                              try 
                                TmpC := VM_CompoundOp(StrKey, TargetObj, c); 
                              except 
                                c.Free; c := nil; 
                                raise; 
                              end;
                              c.Free; c := TmpC;
                           finally 
                              if Assigned(TargetObj) then TargetObj.Free; TargetObj := nil; 
                           end;
                        end;
                        
                        a.ArrayVal.Items[i] := c.Clone;
                        if a.ArrayVal.FGCState = gcBlack then a.ArrayVal.Items[i].Mark;
                    finally a.ArrayVal.FLock.Release; end;
                  end else 

                  if a.DataType = dtDict then
                  begin
                    if b.DataType <> dtString then 
                      errMSG.callerror(50, 'TVM.Run', CurrentLine, CurrentCol); 
                      
                    if (StrKey <> '') and (StrKey <> '=') then
                    begin
                      TargetObj := nil;
                      TempVal := a.DictVal.CompoundAssign(b.StrVal, StrKey, c, TargetObj);
                      
                      // Free OldVal
                      if Assigned(TargetObj) then
                      begin
                        TargetObj.Free;
                        TargetObj := nil;
                      end;
                      
                      // c dikonsumsi oleh CompoundAssign di caller — free di sini
                      c.Free;
                      c := TempVal;
                      TempVal := nil;
                    end else
                    begin
                      a.DictVal.SetValue(b.StrVal, c.Clone);
                    end;
                  end
                  
                  else errMSG.callerror(123, 'TVM.Run', CurrentLine, CurrentCol); 
                  
                  Push(c.Clone);
                finally
                  if Assigned(a) then a.Free; 
                  if Assigned(b) then b.Free; 
                  if Assigned(c) then c.Free;
                end;
            end;

          opcToIterArray:
            begin
                a := Pop;
                try
                  IterArr := TValueList.Create(True);
                  try
                    if a.DataType = dtArray then
                    begin
                        a.ArrayVal.FLock.Acquire;
                        try
                          for i := 0 to a.ArrayVal.Count - 1 do IterArr.Add(a.ArrayVal[i].Clone);
                        finally a.ArrayVal.FLock.Release; end;
                    end else 
                    if a.DataType = dtDict then
                    begin
                        TempKeys := a.DictVal.GetKeys;
                        for i := 0 to High(TempKeys) do IterArr.Add(TValue.CreateStr(TempKeys[i]));
                    end else 
                    if a.DataType = dtString then
                    begin
                        i := 1;
                        while i <= Length(a.StrVal) do 
                        begin
                          idx := GetUTF8CharLen(a.StrVal, i);
                          // FIX: Failsafe jika karakter string malformed/corrupted
                          if idx <= 0 then idx := 1; 
                          
                          IterArr.Add(TValue.CreateStr(Copy(a.StrVal, i, idx)));
                          Inc(i, idx);
                        end;
                    end

                    else errMSG.callerror(124,'TVM.Run (Tipe data tidak bisa diiterasi)',CurrentLine, CurrentCol); 
                    
                    b := TValue.CreateArray(IterArr);
                  except IterArr.Free; raise; end;
                finally a.Free; end;
                Push(b); 
            end;

          opcSlice:
            begin
                VStep := nil; VEnd := nil; VStart := nil; a := nil;
                try
                  VStep := Pop; VEnd := Pop; VStart := Pop; a := Pop; 
                  Push(Helper_SliceData(a, VStart, VEnd, VStep));
                finally
                  if Assigned(VStep) then VStep.Free; 
                  if Assigned(VEnd) then VEnd.Free; 
                  if Assigned(VStart) then VStart.Free; 
                  if Assigned(a) then a.Free;
                end;
            end;

          opcGetProp:
            begin
              a := Pop;
              StrKey := CurrentFrame^.Chunk.Constants[Inst.Operand].StrVal;
              try
                if (a.DataType = dtObject) and Assigned(a.ObjVal) then
                begin
                  // ✅ ALWAYS SAFE PATH — hapus cache branch
                  if a.ObjVal.Members.HasVar(StrKey) then
                    Push(a.ObjVal.Members.GetVar(StrKey))
                  else
                  begin
                    MethodIdx := a.ObjVal.Definition.Methods.IndexOf(StrKey);
                    if MethodIdx <> -1 then
                      Push(TValue.CreateFunc(a.ObjVal.Definition.Methods.Data[MethodIdx],
                                              nil, a.Clone))
                    else
                      Push(Helper_GetNativeProperty(a, StrKey));
                  end;
                end
                else
                  Push(Helper_GetNativeProperty(a, StrKey));
              finally
                a.Free;
              end;
            end;

          opcSetProp: 
            begin
                c := Pop; a := Pop;
                StrKey := CurrentFrame^.Chunk.Constants[Inst.Operand].StrVal;
                VarName := CurrentFrame^.Chunk.Constants[Inst.Operand2].StrVal;
                try
                  if (a.DataType = dtObject) and Assigned(a.ObjVal) then begin
                    if (VarName <> '') and (VarName <> '=') then begin
                        if a.ObjVal.Members.HasVar(StrKey) then TargetObj := a.ObjVal.Members.GetVar(StrKey) else TargetObj := TValue.CreateNull;
                        try
                          TempVal := VM_CompoundOp(VarName, TargetObj, c);
                          c.Free; c := TempVal;
                        finally TargetObj.Free; end;
                    end;
                    a.ObjVal.Members.AssignVar(StrKey, c.Clone);
                    Push(c.Clone);
                  end else if a.DataType = dtDict then begin
                    if (VarName <> '') and (VarName <> '=') then 
                    begin
                      // ✅ FIX P1.5: Gunakan CompoundAssign untuk atomicity
                      TargetObj := nil;
                      TempVal := a.DictVal.CompoundAssign(StrKey, VarName, c, TargetObj);
                      
                      // Free OldVal
                      if Assigned(TargetObj) then
                      begin
                        TargetObj.Free;
                        TargetObj := nil;
                      end;
                      
                      // c dikonsumsi di dalam — free di sini
                      c.Free;
                      c := TempVal;
                      TempVal := nil;
                      
                      Push(c.Clone);
                    end else
                    begin
                      a.DictVal.SetValue(StrKey, c.Clone);
                      Push(c.Clone);
                    end;
                  end else errMSG.callerror(125,'TVM.Run',CurrentLine, CurrentCol); 
                finally a.Free; c.Free; end;
            end;

          opcMethodCall:
            begin
                StrKey := CurrentFrame^.Chunk.Constants[Inst.Operand].StrVal; 
                ArgCount := Inst.Operand2; 
                if FTop < ArgCount + 1 then errMSG.callerror(109,'TVM.Run',CurrentLine, CurrentCol); 
                HandleMethodCall(False, ArgCount, StrKey);
            end;

          opcBindClosure:
            begin
              a := Pop;
              try
                if a.DataType = dtFunction then
                begin
                  ResultVal := TValue.CreateFunc(
                    a.FuncVal,
                    CurrentFrame^.Env,
                    a.BoundSelf
                  );
          
                  // FIX C-03: Jangan self-register function ke env-nya sendiri.
                  // Ini menciptakan reference cycle dan merusak GC.
                  // Recursive function di dalam closure TIDAK butuh self-register
                  // karena nama fungsi sudah di-resolve via opcGetLocal pada slot
                  // tempat ia dibuat — ini sudah di-emit compiler via `AddLocal`.
                  //
                  // Jika compiler memerlukan akses rekursif lewat nama, itu
                  // ditangani oleh parent scope / global env, bukan env ini.
          
                  Push(ResultVal);
                  ResultVal := nil;
                end
                else
                  Push(a.Clone);
              finally
                if Assigned(ResultVal) then
                begin
                  ResultVal.Free;
                  ResultVal := nil;
                end;
                a.Free;
              end;
            end;

          opcNewObject:
            begin
                StrKey := CurrentFrame^.chunk.Constants[Inst.Operand].StrVal; 
                ArgCount := Inst.Operand2;

                SetLength(ArgArr, ArgCount);
                for i := ArgCount - 1 downto 0 do ArgArr[i] := Pop;

                TargetObj := CurrentFrame^.Env.GetVar(StrKey); 
                try
                  if (not Assigned(TargetObj)) or (TargetObj.DataType <> dtClassDef) then
                    errMSG.callerror(128, 'TVM.Run (Class tidak ditemukan atau tidak valid: ' + StrKey + ')', CurrentLine, CurrentCol); 

                  a := TValue.CreateObj(TInstanceValue.Create(TargetObj.ClassDefVal));
                  try 
                    for i := 0 to TargetObj.ClassDefVal.Fields.Count - 1 do
                        a.ObjVal.Members.DefineVar(TargetObj.ClassDefVal.Fields[i], TValue.CreateNull);

                    i := TargetObj.ClassDefVal.Methods.IndexOf('create');
                    if i <> -1 then
                    begin
                        b := TValue.CreateFunc(TargetObj.ClassDefVal.Methods.Data[i], nil, a.Clone);
                        try
                          TempScope := TSymbolTable.Create(FEnv.GetGlobal);
                          TempScope.DefineVar('self', a.Clone);
                          
                          ParamVM := TVM.Create(TempScope);
                          TempChunk := TChunk.Create;
                          try
                            TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(b.Clone));
                            for MethodIdx := 0 to ArgCount - 1 do TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(ArgArr[MethodIdx].Clone));
                            TempChunk.AddInstruction(opcCall, ArgCount);
                            TempChunk.AddInstruction(opcHalt);
                            ParamVM.Run(TempChunk).Free; 
                          finally TempChunk.Free; ParamVM.Free; TempScope.Release; end;
                        finally b.Free; end;
                    end else 
                    begin
                        if ArgCount > 0 then errMSG.callerror(129,'TVM.Run',CurrentLine, CurrentCol); 
                    end;
                    Push(a); 
                  except a.Free; raise; end;
                finally
                  if Assigned(TargetObj) then TargetObj.Free; 
                  for i := 0 to ArgCount - 1 do ArgArr[i].Free;
                end;
            end;
            
          opcInheritClass:
            begin
                if FTop < 2 then errMSG.callerror(130,'TVM.Run',CurrentLine, CurrentCol); 
                b := Pop; 
                a := Pop; // PERBAIKAN: Pop 'a' agar stack seimbang
                
                try
                  if (a.DataType = dtClassDef) and (b.DataType = dtClassDef) then
                  begin
                    NewDef := TTypeDefinition.Create(a.ClassDefVal.Name, a.ClassDefVal.Kind);
                    for i := 0 to a.ClassDefVal.Fields.Count - 1 do NewDef.Fields.Add(a.ClassDefVal.Fields[i]);
                        
                    for i := 0 to a.ClassDefVal.Methods.Count - 1 do
                    begin
                        NewDef.Methods.Add(a.ClassDefVal.Methods.Keys[i], a.ClassDefVal.Methods.Data[i]);
                        a.ClassDefVal.Methods.Data[i].Retain; 
                    end;

                    for i := 0 to b.ClassDefVal.Fields.Count - 1 do
                        if NewDef.Fields.IndexOf(b.ClassDefVal.Fields[i]) = -1 then NewDef.Fields.Add(b.ClassDefVal.Fields[i]);

                    for i := 0 to b.ClassDefVal.Methods.Count - 1 do
                    begin
                        StrKey := b.ClassDefVal.Methods.Keys[i];
                        if NewDef.Methods.IndexOf(StrKey) = -1 then
                        begin
                          NewDef.Methods.Add(StrKey, b.ClassDefVal.Methods.Data[i]);
                          b.ClassDefVal.Methods.Data[i].Retain;
                        end;
                    end;
                    
                    a.ClassDefVal.Release;
                    NewDef.Retain; 
                    a.FClassDefVal := NewDef; 
                    
                    Push(a.Clone); // Kembalikan definisi kelas yang telah diperbarui ke Stack
                  end else errMSG.callerror(131,'TVM.Run',CurrentLine, CurrentCol); 
                finally 
                  a.Free;
                  b.Free; 
                end;
            end;

          opcBuildRecord:
            begin
                a := Pop; 
                try
                  if a.DataType <> dtClassDef then errMSG.callerror(132,'TVM.Run',CurrentLine, CurrentCol); 
                   
                  TargetObj := TValue.CreateObj(TInstanceValue.Create(a.ClassDefVal));
                  try
                    for i := 0 to a.ClassDefVal.Fields.Count - 1 do TargetObj.ObjVal.Members.DefineVar(a.ClassDefVal.Fields[i], TValue.CreateNull);
                    Push(TargetObj);
                  except
                    if Assigned(TargetObj) then TargetObj.Free;
                    raise;
                  end;
                finally a.Free; end;
            end;
            
          opcReturn:
            begin
                ResultVal := Pop; 
                
                try
                  TeardownCurrentFrame;
                except
                  if Assigned(ResultVal) then
                  begin
                    ResultVal.Free;
                    ResultVal := nil;
                  end;
                  raise;
                end;
                
                if FFrameCount = 0 then
                begin
                  Result := ResultVal;
                  // D.1 fix: Break (bukan Exit) → FState := vmDead execute.
                  // FHasResult := True → bottom tidak overwrite Result dgn Null.
                  FHasResult := True;
                  Break;
                end;
                
                Push(ResultVal); 
                CurrentFrame := @FFrames[FFrameCount - 1];             
            end;

          opcReturnNull:
            begin
              ResultVal := TValue.CreateNull;
              try
                TeardownCurrentFrame;
              except
                if Assigned(ResultVal) then
                begin
                  ResultVal.Free;
                  ResultVal := nil;
                end;
                raise;
              end;
              
              if FFrameCount = 0 then
              begin
                Result := ResultVal;
                Exit;
              end;
              
              Push(ResultVal);
              CurrentFrame := @FFrames[FFrameCount - 1];
            end;
            
          opcThrow:
            begin
              a := Pop;
              try
                raise EScriptUserThrow.Create(a);
              except
                raise;
              end;
            end;

          opcJumpIfNull:
            begin
              if FTop < 1 then
                errMSG.callerror(94, 'opcJumpIfNull: stack underflow',
                                 CurrentLine, CurrentCol);
              if (FStack[FTop - 1] = nil) or (FStack[FTop - 1].DataType = dtNull) then
              begin
                if (CurrentFrame^.IP + Inst.Operand < 0) or
                   (CurrentFrame^.IP + Inst.Operand > CurrentFrame^.Chunk.CodeCount) then
                  errMSG.callerror(108, 'opcJumpIfNull: jump OOB',
                                   CurrentLine, CurrentCol);
                Inc(CurrentFrame^.IP, Inst.Operand);
              end;
            end;

          opcJumpIfNotNull:
            begin
              if FTop < 1 then
                errMSG.callerror(94, 'opcJumpIfNotNull: stack underflow',
                                 CurrentLine, CurrentCol);
              if (FStack[FTop - 1] <> nil) and (FStack[FTop - 1].DataType <> dtNull) then
              begin
                if (CurrentFrame^.IP + Inst.Operand < 0) or
                   (CurrentFrame^.IP + Inst.Operand > CurrentFrame^.Chunk.CodeCount) then
                  errMSG.callerror(108, 'opcJumpIfNotNull: jump OOB',
                                   CurrentLine, CurrentCol);
                Inc(CurrentFrame^.IP, Inst.Operand);
              end;
            end;
  
          opcYield:
            begin
                ResultVal := Pop; 
                FState := vmYielded;
                Result := ResultVal; 
                Exit; 
            end;
           
          opcImport:
            begin
                a := Pop; 
                try
                  if a.DataType <> dtString then errMSG.callerror(31,'TVM.Run',CurrentLine, CurrentCol); 
            
                  // ✅ Fase D: resolusi package import
                  if IsPackageImport(a.StrVal) then
                  begin
                    StrKey := ResolvePackageImport(a.StrVal, CurrentFrame^.Chunk.SourceFile);
                    if StrKey = '' then
                      errMSG.callerror(36,
                        'import: package "' + a.StrVal + '" tidak ditemukan. ' +
                        'Jalankan `pkg.install` dulu, atau pastikan folder ' +
                        '`packages/` ada di project root (dekat pascak.json).',
                        CurrentLine, CurrentCol);
                  end
                  else
                    StrKey := GetSafeSandboxedPath(a.StrVal, CurrentFrame^.Chunk.SourceFile);
                  
                  // akses ModuleManager via context
                  if Assigned(FContext) and Assigned(FContext.ModuleManager) then
                  
                  VarName := LoadScriptFromFile(StrKey); 
                  if VarName = '' then 
                    errMSG.callerror(133,'TVM.Run',CurrentLine, CurrentCol); 
                  
                  TempScope := TSymbolTable.Create(FEnv.GetGlobal); 
                  ParamVM := TVM.Create(TempScope); 
                  TempChunk := nil;
                  try
                      with TParser.Create(TLexer.Create(VarName)) do
                      try
                        with TCompiler.Create do
                        try
                          Compile(ParseMainProgram, True);
                          Chunk.OptimizeBytecode; 
                          
                          Chunk.SourceFile := StrKey; 
                          TempChunk := Chunk; 
                          ParamVM.Run(TempChunk).Free;
                          
                          // FIX: Kosongkan referensi TempChunk agar blok finally di bawah tidak 
                          // menghancurkan bytecode yang sekarang sedang dipakai oleh modul ter-ekspor
                          TempChunk := nil; 
                          
                        finally Free; end;
                      finally FLexer.Free; Free; end;

                      ErrDict := TempScope.GetExportedDict; 
                      TargetObj := TValue.CreateDict(ErrDict); 
                      Push(TargetObj);
                      
                      if Assigned(FContext) and Assigned(FContext.ModuleManager) then
                        FContext.ModuleManager.AddModule(StrKey, ErrDict);
                  
                  finally
                    ParamVM.Free;
                    TempScope.Release; 
                    // Jika terjadi error saat eksekusi modul, blok di bawah tetap aman membuang sampah
                    if Assigned(TempChunk) then TempChunk.Free; 
                  end;
               finally a.Free; end;
            end;

          opcSpread:
            begin
                errMSG.callerror(144, 'Instruksi opcSpread telah dihentikan, harusnya dibungkus oleh opcCallSpread di fase Compile', CurrentLine, CurrentCol);
            end;

          opcCallSpread:
            begin
                b := Pop;
                try
                  PushSpreadArray(b);
                  ArgCount := Inst.Operand + b.ArrayVal.Count; 
                finally b.Free; end;

                if (FTop < ArgCount + 1) or (FTop < 1) then errMSG.callerror(109, 'TVM.Run (Stack Underflow pada pemanggilan fungsi)', CurrentLine, CurrentCol); 
                  
                i := FTop - ArgCount - 1; 
                if (i < 0) or (i >= STACK_MAX) then errMSG.callerror(109, 'TVM.Run (Pointer Stack Korup)', CurrentLine, CurrentCol);

                a := FStack[i]; 
  
                if a.DataType = dtNative then
                begin
                  EvalArgs := TObjectList.Create(False); 
                  try
                    for MethodIdx := i + 1 to FTop - 1 do EvalArgs.Add(FStack[MethodIdx]); 
                    ResultVal := nil;
                    try ResultVal := a.NativeFunc(EvalArgs, CurrentFrame^.Env); 
                    finally CleanStackTo(i); end;
                    Push(ResultVal);
                  finally EvalArgs.Free; end;
                end
                else if a.DataType = dtFunction then SetupFrame(a, ArgCount, i + 1)
                else errMSG.callerror(110, 'TVM.Run (Target bukan fungsi)', CurrentLine, CurrentCol); 
            end;

          opcMethodCallSpread:
            begin
                StrKey := CurrentFrame^.Chunk.Constants[Inst.Operand].StrVal; 
                b := Pop; 
                try
                  PushSpreadArray(b); 
                  ArgCount := Inst.Operand2 + b.ArrayVal.Count; 
                finally b.Free; end;
                if FTop < ArgCount + 1 then errMSG.callerror(109,'TVM.Run',CurrentLine, CurrentCol);
                HandleMethodCall(True, ArgCount, StrKey);
            end;  
            
          opcIncrLocal:
            begin
              if (Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) then                 
                errMSG.callerror(105,'TVM.Run (opcIncrLocal: operand out of bounds)',CurrentLine,CurrentCol);
                
              TmpC := FStack[CurrentFrame^.BaseSlot + Inst.Operand];
              if (TmpC <> nil) and (TmpC.DataType = dtNumeric) then
              begin
                // FAST PATH: langsung mutasi Double
                TmpC.FNumVal := TmpC.FNumVal + 1.0;
              end
              else
              begin
                // SLOW PATH: null atau non-numeric → coerce ke 0 lalu +1
                if TmpC <> nil then TmpC.Free;
                FStack[CurrentFrame^.BaseSlot + Inst.Operand] := TValue.CreateNum(1.0);
              end;
            end;
          
          opcDecrLocal:
            begin
              if (Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) then                
                errMSG.callerror(105,'TVM.Run (opcDecrLocal: operand out of bounds)',CurrentLine,CurrentCol);
              
              TmpC := FStack[CurrentFrame^.BaseSlot + Inst.Operand];
              if (TmpC <> nil) and (TmpC.DataType = dtNumeric) then
              begin
                TmpC.FNumVal := TmpC.FNumVal - 1.0;
              end
              else
              begin
                if TmpC <> nil then TmpC.Free;
                FStack[CurrentFrame^.BaseSlot + Inst.Operand] := TValue.CreateNum(-1.0);
              end;
            end;      
            
          opcAddNum:
            begin
              // Fast path: asumsi kedua operand numeric (dijamin oleh JIT)
              if (FTop >= 2) and 
                 (FStack[FTop-2].DataType = dtNumeric) and 
                 (FStack[FTop-1].DataType = dtNumeric) then
              begin
                FStackLock.Acquire;
                try
                  FStack[FTop-2].FNumVal := FStack[FTop-2].FNumVal + FStack[FTop-1].FNumVal;
                  Dec(FTop);
                  TmpC := FStack[FTop];
                  FStack[FTop] := nil;
                finally
                  FStackLock.Release;
                end;
                if Assigned(TmpC) then TmpC.Free;
              end
              else
              begin
                // v1.11.12: deopt -- fall back to generic opcAdd
                { v1.11.13: reset to generic opcode so future executions
                  take the fast generic path, not this fallback. HitCount
                  is >= 200 so re-specialization won't trigger. }
                CurrentFrame^.Chunk.Code[CurrentFrame^.IP - 1].OpCode := opcAdd;
                b := Pop;
                try
                  a := Pop;
                  try
                    if (a.DataType = dtString) or (b.DataType = dtString) then
                      Push(Helper_MergeStrings(a, b))
                    else if (a.DataType = dtArray) and (b.DataType = dtArray) then
                      Push(Helper_MergeArrays(a, b))
                    else if (a.DataType = dtObject) then
                    begin
                      if a.ObjVal.Members.HasVar('__add__') or (a.ObjVal.Definition.Methods.IndexOf('__add__') <> -1) then
                        Push(CallMagicMethod(a, '__add__', [b]))
                      else
                        errMSG.callerror(95,'TVM.Run',CurrentLine, CurrentCol);
                    end
                    else
                      errMSG.callerror(96,'TVM.Run',CurrentLine, CurrentCol);
                  finally a.Free; end;
                finally b.Free; end;
              end;
            end;
          
          opcSubNum:
            begin
              if (FTop >= 2) and 
                 (FStack[FTop-2].DataType = dtNumeric) and 
                 (FStack[FTop-1].DataType = dtNumeric) then
              begin
                FStackLock.Acquire;
                try
                  FStack[FTop-2].FNumVal := FStack[FTop-2].FNumVal - FStack[FTop-1].FNumVal;
                  Dec(FTop);
                  TmpC := FStack[FTop];
                  FStack[FTop] := nil;
                finally
                  FStackLock.Release;
                end;
                if Assigned(TmpC) then TmpC.Free;
              end
              else
              begin
                // v1.11.12: deopt -- fall back to generic opcSub (object magic)
                { v1.11.13: reset to generic opcode (see opcAddNum) }
                CurrentFrame^.Chunk.Code[CurrentFrame^.IP - 1].OpCode := opcSub;
                b := Pop;
                try
                  a := Pop;
                  try
                    if (a.DataType = dtObject) then
                    begin
                      if a.ObjVal.Members.HasVar('__sub__') or (a.ObjVal.Definition.Methods.IndexOf('__sub__') <> -1) then
                        Push(CallMagicMethod(a, '__sub__', [b]))
                      else
                        errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol);
                    end
                    else
                      errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol);
                  finally a.Free; end;
                finally b.Free; end;
              end;
            end;
          
          opcMulNum:
            begin
              if (FTop >= 2) and 
                 (FStack[FTop-2].DataType = dtNumeric) and 
                 (FStack[FTop-1].DataType = dtNumeric) then
              begin
                FStackLock.Acquire;
                try
                  FStack[FTop-2].FNumVal := FStack[FTop-2].FNumVal * FStack[FTop-1].FNumVal;
                  Dec(FTop);
                  TmpC := FStack[FTop];
                  FStack[FTop] := nil;
                finally
                  FStackLock.Release;
                end;
                if Assigned(TmpC) then TmpC.Free;
              end
              else
              begin
                // v1.11.12: deopt -- fall back to generic opcMul (string mult + object magic)
                { v1.11.13: reset to generic opcode (see opcAddNum) }
                CurrentFrame^.Chunk.Code[CurrentFrame^.IP - 1].OpCode := opcMul;
                b := Pop;
                try
                  a := Pop;
                  try
                    if (a.DataType = dtString) and (b.DataType = dtNumeric) then
                      Push(Helper_StringMultiply(a.StrVal, Trunc(b.NumVal)))
                    else if (a.DataType = dtNumeric) and (b.DataType = dtString) then
                      Push(Helper_StringMultiply(b.StrVal, Trunc(a.NumVal)))
                    else if (a.DataType = dtObject) then
                    begin
                      if a.ObjVal.Members.HasVar('__mul__') or (a.ObjVal.Definition.Methods.IndexOf('__mul__') <> -1) then
                        Push(CallMagicMethod(a, '__mul__', [b]))
                      else
                        errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol);
                    end
                    else
                      errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol);
                  finally a.Free; end;
                finally b.Free; end;
              end;
            end;
          
          opcDivNum:
            begin
              if (FTop >= 2) and 
                 (FStack[FTop-2].DataType = dtNumeric) and 
                 (FStack[FTop-1].DataType = dtNumeric) then
              begin
                if SameValue(FStack[FTop-1].FNumVal, 0.0, 1E-15) then
                  errMSG.callerror(12, 'Division by zero', CurrentLine, CurrentCol);
                  
                FStackLock.Acquire;
                try
                  FStack[FTop-2].FNumVal := FStack[FTop-2].FNumVal / FStack[FTop-1].FNumVal;
                  Dec(FTop);
                  TmpC := FStack[FTop];
                  FStack[FTop] := nil;
                finally
                  FStackLock.Release;
                end;
                if Assigned(TmpC) then TmpC.Free;
              end
              else
              begin
                // v1.11.12: deopt -- fall back to generic opcDiv (object magic)
                { v1.11.13: reset to generic opcode (see opcAddNum) }
                CurrentFrame^.Chunk.Code[CurrentFrame^.IP - 1].OpCode := opcDiv;
                b := Pop;
                try
                  a := Pop;
                  try
                    if (a.DataType = dtObject) then
                    begin
                      if a.ObjVal.Members.HasVar('__div__') or (a.ObjVal.Definition.Methods.IndexOf('__div__') <> -1) then
                        Push(CallMagicMethod(a, '__div__', [b]))
                      else
                        errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol);
                    end
                    else
                      errMSG.callerror(97,'TVM.Run (Math Op)',CurrentLine, CurrentCol);
                  finally a.Free; end;
                finally b.Free; end;
              end;
            end;
          
          opcGetIndexArrayInt:
            begin
              b := Pop;
              a := Pop;
              try
                if (a.DataType <> dtArray) or (b.DataType <> dtNumeric) then
                begin
                  Push(a);   // Kembalikan ke stack untuk fallback
                  Push(b);
                  errMSG.callerror(6, 'TVM.Run (opcGetIndexArrayInt: JIT deopt)', CurrentLine, CurrentCol);
                end;
                
                i := Trunc(b.NumVal);
                if i < 0 then i := a.ArrayVal.Count + i;
                
                a.ArrayVal.FLock.Acquire;
                try
                  if (i >= 0) and (i < a.ArrayVal.Count) and Assigned(a.ArrayVal[i]) then
                    Push(a.ArrayVal[i].Clone)
                  else
                    Push(TValue.CreateNull);
                finally
                  a.ArrayVal.FLock.Release;
                end;
              finally
                a.Free;
                b.Free;
              end;
            end;        
            
          opcSumArrayIndex:
            begin
              // Bounds check base slot
              if (Inst.Operand < 0) or (Inst.Operand2 < 0) or (Inst.Operand3 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) or
                 (CurrentFrame^.BaseSlot + Inst.Operand2 >= STACK_MAX) or
                 (CurrentFrame^.BaseSlot + Inst.Operand3 >= STACK_MAX) then
                errMSG.callerror(105, 'TVM.Run (opcSumArrayIndex: operand out of bounds)', CurrentLine, CurrentCol);
          
              // Ambil pointer langsung ke slot lokal (tanpa Clone)
              TmpC := FStack[CurrentFrame^.BaseSlot + Inst.Operand2];  // arr
              TempVal := FStack[CurrentFrame^.BaseSlot + Inst.Operand3]; // i
          
              // Validasi arr
              if (TmpC = nil) or (TmpC.DataType <> dtArray) then
                errMSG.callerror(6, 'TVM.Run (opcSumArrayIndex: target bukan array)', CurrentLine, CurrentCol);
          
              // Validasi i
              if (TempVal = nil) or (TempVal.DataType <> dtNumeric) then
                errMSG.callerror(6, 'TVM.Run (opcSumArrayIndex: index bukan numerik)', CurrentLine, CurrentCol);
          
              Idx := Trunc(TempVal.NumVal);
              if Idx < 0 then Idx := TmpC.ArrayVal.Count + Idx;
          
              // Akses elemen array (dengan lock)
              TmpC.ArrayVal.FLock.Acquire;
              try
                if (Idx >= 0) and (Idx < TmpC.ArrayVal.Count) and 
                   Assigned(TmpC.ArrayVal[Idx]) and 
                   (TmpC.ArrayVal[Idx].DataType = dtNumeric) then
                begin
                  // ✅ FAST PATH: Langsung tambah Double akumulator
                  a := FStack[CurrentFrame^.BaseSlot + Inst.Operand]; // sum
                  
                  if (a <> nil) and (a.DataType = dtNumeric) then
                  begin
                    // Mutasi langsung field Double — tidak ada alokasi!
                    a.FNumVal := a.FNumVal + TmpC.ArrayVal[Idx].NumVal;
                  end else
                  begin
                    // SLOW PATH: sum bukan numeric (diinisialisasi null/string)
                    if a <> nil then a.Free;
                    FStack[CurrentFrame^.BaseSlot + Inst.Operand] := 
                      TValue.CreateNum(TmpC.ArrayVal[Idx].NumVal);
                  end;
                end else
                begin
                  // Fallback ke slow path: elemen bukan numeric atau OOB
                  errMSG.callerror(6, 'TVM.Run (opcSumArrayIndex: elemen invalid/OOB)', CurrentLine, CurrentCol);
                end;
              finally
                TmpC.ArrayVal.FLock.Release;
              end;
            end;
            
          opcAddLocalLocal:
            begin
              if (Inst.Operand < 0) or (Inst.Operand2 < 0) or (Inst.Operand3 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) or
                 (CurrentFrame^.BaseSlot + Inst.Operand2 >= STACK_MAX) or
                 (CurrentFrame^.BaseSlot + Inst.Operand3 >= STACK_MAX) then
                errMSG.callerror(105, 'TVM.Run (opcAddLocalLocal: operand out of bounds)', CurrentLine, CurrentCol);
              
              a := FStack[CurrentFrame^.BaseSlot + Inst.Operand];
              b := FStack[CurrentFrame^.BaseSlot + Inst.Operand2];
              
              // ─── FAST PATH ───
              if (a <> nil) and (a.DataType = dtNumeric) and 
                 (b <> nil) and (b.DataType = dtNumeric) then
              begin
                case Inst.Operand3 of
                  0: a.FNumVal := a.FNumVal + b.FNumVal;
                  1: a.FNumVal := a.FNumVal - b.FNumVal;
                  2: a.FNumVal := a.FNumVal * b.FNumVal;
                  3: begin
                       if SameValue(b.FNumVal, 0.0, 1E-15) then
                         errMSG.callerror(12, 'Division by zero', CurrentLine, CurrentCol);
                       a.FNumVal := a.FNumVal / b.FNumVal;
                     end;
                  4: begin
                       if SameValue(b.FNumVal, 0.0, 1E-15) then
                         errMSG.callerror(12, 'Modulo by zero', CurrentLine, CurrentCol);
                       a.FNumVal := a.FNumVal - (b.FNumVal * math.Floor(a.FNumVal / b.FNumVal));
                     end;
                else
                  errMSG.callerror(45, 'TVM.Run (opcAddLocalLocal: subop tidak valid)', CurrentLine, CurrentCol);
                end;
              end
              // ─── SLOW PATH: null + numeric ───
              else if (a <> nil) and (a.DataType = dtNull) and 
                      (b <> nil) and (b.DataType = dtNumeric) then
              begin
                // Coerce null → 0, lalu simpan hasil
                a.Free;
                FStack[CurrentFrame^.BaseSlot + Inst.Operand] := 
                  TValue.CreateNum(b.NumVal);
              end
              // ─── ERROR PATH ───
              else
              begin
                // Konversi subop ke operator string untuk VM_CompoundOp
                case Inst.Operand3 of
                  0: StrKey := '+';
                  1: StrKey := '-';
                  2: StrKey := '*';
                  3: StrKey := '/';
                  4: StrKey := '%';
                else
                  StrKey := '+';
                end;
                
                // VM_CompoundOp tidak mengambil ownership a/b; hanya membaca.
                TargetObj := VM_CompoundOp(StrKey, a, b);
                if Assigned(TargetObj) then
                begin
                  // Replace slot dengan nilai baru
                  FStack[CurrentFrame^.BaseSlot + Inst.Operand] := TargetObj;
                  // Free nilai lama (a) — bukan TargetObj
                  if Assigned(a) and (Pointer(a) <> Pointer(TargetObj)) then
                    a.Free;
                  TargetObj := nil;   // ownership pindah ke stack
                end;
              end;              
            end;        
            
          opcForLoopCond:
            begin
              if (Inst.Operand < 0) or
                 (Inst.Operand2 < 0) or
                 (Inst.Operand3 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) or
                 (CurrentFrame^.BaseSlot + Inst.Operand2 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand2 >= STACK_MAX) then
                errMSG.callerror(105,'TVM.Run (opcForLoopCond: operand out of bounds)',
                                 CurrentLine, CurrentCol);
          
              a := FStack[CurrentFrame^.BaseSlot + Inst.Operand];   // i
              b := FStack[CurrentFrame^.BaseSlot + Inst.Operand2];  // #end_i
          
              if (a = nil) or (a.DataType <> dtNumeric) then
                errMSG.callerror(19, 'TVM.Run (opcForLoopCond: i bukan numerik)',
                  CurrentLine, CurrentCol);
              if (b = nil) or (b.DataType <> dtNumeric) then
                errMSG.callerror(19, 'TVM.Run (opcForLoopCond: #end_i bukan numerik)',
                  CurrentLine, CurrentCol);
          
              if not (a.FNumVal <= b.FNumVal) then
              begin
                // ✨ FIX BUG-C: validasi tujuan lompatan SEBELUM loncat.
                if (Inst.Operand3 < 0) or
                   (CurrentFrame^.IP + Inst.Operand3 > CurrentFrame^.Chunk.CodeCount) then
                  errMSG.callerror(108,
                    'TVM.Run (opcForLoopCond: jump out of bounds)',
                    CurrentLine, CurrentCol);
          
                Inc(CurrentFrame^.IP, Inst.Operand3);
              end;
              // Condition TRUE → lanjut ke body (IP sudah di-increment sebelumnya)
            end;
            
          opcForLoopCondDown:
            begin
              if (Inst.Operand < 0) or
                 (Inst.Operand2 < 0) or
                 (Inst.Operand3 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) or
                 (CurrentFrame^.BaseSlot + Inst.Operand2 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand2 >= STACK_MAX) then
                errMSG.callerror(105,
                  'TVM.Run (opcForLoopCondDown: operand OOB)',
                  CurrentLine, CurrentCol);
          
              a := FStack[CurrentFrame^.BaseSlot + Inst.Operand];   // i
              b := FStack[CurrentFrame^.BaseSlot + Inst.Operand2];  // #end_i
          
              if (a = nil) or (a.DataType <> dtNumeric) then
                errMSG.callerror(19,
                  'TVM.Run (opcForLoopCondDown: i bukan numerik)',
                  CurrentLine, CurrentCol);
              if (b = nil) or (b.DataType <> dtNumeric) then
                errMSG.callerror(19,
                  'TVM.Run (opcForLoopCondDown: end bukan numerik)',
                  CurrentLine, CurrentCol);
          
              // Lanjut loop selama i >= end; keluar saat i < end
              if not (a.FNumVal >= b.FNumVal) then
              begin
                if (Inst.Operand3 < 0) or
                   (CurrentFrame^.IP + Inst.Operand3 > CurrentFrame^.Chunk.CodeCount) then
                  errMSG.callerror(108,
                    'TVM.Run (opcForLoopCondDown: jump OOB)',
                    CurrentLine, CurrentCol);
          
                Inc(CurrentFrame^.IP, Inst.Operand3);
              end;
            end;            

          opcForLoopCheckGlobal:
            begin
              { v1.11.48: fused global for-loop top check }
              if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(102, 'TVM.Run (opcForLoopCheckGlobal: gidx OOB)', CurrentLine, CurrentCol);
              if (Inst.Operand2 < 0) or (CurrentFrame^.BaseSlot + Inst.Operand2 >= STACK_MAX) then
                errMSG.callerror(105, 'TVM.Run (opcForLoopCheckGlobal: end slot OOB)', CurrentLine, CurrentCol);
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              { v1.11.48a: inline cache for global read }
              CacheSlot := @FGlobalCache[CurrentFrame^.IP - 1];
              if CacheSlot^.GValid
                 and (CacheSlot^.GVarName = VarName)
                 and (CacheSlot^.GItem <> nil)
                 and (CacheSlot^.GRoot = Pointer(CurrentFrame^.Env.GetGlobal))
                 and Assigned(CacheSlot^.GItem^.Value)
                 and (TSymbolTable(CacheSlot^.GRoot).Generation = CacheSlot^.GGen) then
              begin
                a := CacheSlot^.GItem^.Value;
              end
              else
              begin
                a := CurrentFrame^.Env.GetVar(VarName);
                LookupRoot := CurrentFrame^.Env.GetGlobal;
                LookupItem := LookupRoot.FindLocalEntry(VarName);
                if (LookupItem <> nil) and Assigned(LookupItem^.Value) then
                begin
                  CacheSlot^.GVarName := VarName;
                  CacheSlot^.GItem := LookupItem;
                  CacheSlot^.GRoot := Pointer(LookupRoot);
                  CacheSlot^.GGen := LookupRoot.Generation;
                  CacheSlot^.GValid := True;
                end
                else
                begin
                  CacheSlot^.GValid := False;
                  CacheSlot^.GItem := nil;
                end;
              end;
              b := FStack[CurrentFrame^.BaseSlot + Inst.Operand2];
              if (a = nil) or (a.DataType <> dtNumeric) then
                errMSG.callerror(19, 'TVM.Run (opcForLoopCheckGlobal: i non-numeric)', CurrentLine, CurrentCol);
              if (b = nil) or (b.DataType <> dtNumeric) then
                errMSG.callerror(19, 'TVM.Run (opcForLoopCheckGlobal: end non-numeric)', CurrentLine, CurrentCol);
              if (Inst.Operand3 and $40000000) <> 0 then
              begin
                if a.FNumVal < b.FNumVal then
                  Inc(CurrentFrame^.IP, Inst.Operand3 and $3FFFFFFF);
              end
              else
              begin
                if a.FNumVal > b.FNumVal then
                  Inc(CurrentFrame^.IP, Inst.Operand3 and $3FFFFFFF);
              end;
            end;

          opcForLoopIncGlobal:
            begin
              { v1.11.48: fused global for-loop bottom increment + jump-back }
              if (Inst.Operand < 0) or (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(102, 'TVM.Run (opcForLoopIncGlobal: gidx OOB)', CurrentLine, CurrentCol);
              if (Inst.Operand2 < 0) or (CurrentFrame^.BaseSlot + Inst.Operand2 >= STACK_MAX) then
                errMSG.callerror(105, 'TVM.Run (opcForLoopIncGlobal: end slot OOB)', CurrentLine, CurrentCol);
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              { v1.11.48a: inline cache for global read }
              CacheSlot := @FGlobalCache[CurrentFrame^.IP - 1];
              if CacheSlot^.GValid
                 and (CacheSlot^.GVarName = VarName)
                 and (CacheSlot^.GItem <> nil)
                 and (CacheSlot^.GRoot = Pointer(CurrentFrame^.Env.GetGlobal))
                 and Assigned(CacheSlot^.GItem^.Value)
                 and (TSymbolTable(CacheSlot^.GRoot).Generation = CacheSlot^.GGen) then
              begin
                a := CacheSlot^.GItem^.Value;
              end
              else
              begin
                a := CurrentFrame^.Env.GetVar(VarName);
                LookupRoot := CurrentFrame^.Env.GetGlobal;
                LookupItem := LookupRoot.FindLocalEntry(VarName);
                if (LookupItem <> nil) and Assigned(LookupItem^.Value) then
                begin
                  CacheSlot^.GVarName := VarName;
                  CacheSlot^.GItem := LookupItem;
                  CacheSlot^.GRoot := Pointer(LookupRoot);
                  CacheSlot^.GGen := LookupRoot.Generation;
                  CacheSlot^.GValid := True;
                end
                else
                begin
                  CacheSlot^.GValid := False;
                  CacheSlot^.GItem := nil;
                end;
              end;
              b := FStack[CurrentFrame^.BaseSlot + Inst.Operand2];
              if (a = nil) or (a.DataType <> dtNumeric) then
                errMSG.callerror(19, 'TVM.Run (opcForLoopIncGlobal: i non-numeric)', CurrentLine, CurrentCol);
              if (b = nil) or (b.DataType <> dtNumeric) then
                errMSG.callerror(19, 'TVM.Run (opcForLoopIncGlobal: end non-numeric)', CurrentLine, CurrentCol);
              if a.FNumVal <> b.FNumVal then
              begin
                if (Inst.Operand3 and $40000000) <> 0 then
                  CurrentFrame^.Env.AtomicAddNumeric(VarName, -1.0)
                else
                  CurrentFrame^.Env.AtomicAddNumeric(VarName, 1.0);
                Dec(CurrentFrame^.IP, Inst.Operand3 and $3FFFFFFF);
              end;
            end;

          opcIncrGlobal:
            begin
              if (Inst.Operand < 0) or 
                 (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(103, 'TVM.Run (opcIncrGlobal)', CurrentLine, CurrentCol);
              
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              
              // Fast path: atomic numeric increment
              if not CurrentFrame^.Env.AtomicAddNumeric(VarName, 1.0) then
              begin
                // Fallback: string concat atau error
                a := CurrentFrame^.Env.GetVar(VarName);
                try
                  b := TValue.CreateNum(1.0);
                  try
                    if a.DataType = dtString then
                      ResultVal := Helper_MergeStrings(a, b)
                    else
                      errMSG.callerror(96, 
                        'TVM.Run (opcIncrGlobal: cannot increment non-numeric)', 
                        CurrentLine, CurrentCol);
                    try
                      CurrentFrame^.Env.AssignVar(VarName, ResultVal.Clone);
                    finally
                      ResultVal.Free;
                    end;
                  finally
                    b.Free;
                  end;
                finally
                  a.Free;
                end;
              end;
            end;
          
          opcDecrGlobal:
            begin
              if (Inst.Operand < 0) or 
                 (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(103, 'TVM.Run (opcDecrGlobal)', CurrentLine, CurrentCol);
              
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              
              if not CurrentFrame^.Env.AtomicAddNumeric(VarName, -1.0) then
              begin
                a := CurrentFrame^.Env.GetVar(VarName);
                try
                  b := TValue.CreateNum(-1.0);
                  try
                    if a.DataType = dtString then
                      ResultVal := Helper_MergeStrings(a, b)
                    else
                      errMSG.callerror(97, 
                        'TVM.Run (opcDecrGlobal: cannot decrement non-numeric)', 
                        CurrentLine, CurrentCol);
                    try
                      CurrentFrame^.Env.AssignVar(VarName, ResultVal.Clone);
                    finally
                      ResultVal.Free;
                    end;
                  finally
                    b.Free;
                  end;
                finally
                  a.Free;
                end;
              end;
            end;
          
          opcAddGlobalConst:
            begin
              if (Inst.Operand < 0) or 
                 (Inst.Operand >= CurrentFrame^.Chunk.VarNames.Count) then
                errMSG.callerror(103, 'TVM.Run (opcAddGlobalConst)', CurrentLine, CurrentCol);
              if (Inst.Operand2 < 0) or 
                 (Inst.Operand2 >= CurrentFrame^.Chunk.Constants.Count) then
                errMSG.callerror(93, 'TVM.Run (opcAddGlobalConst)', CurrentLine, CurrentCol);
              
              VarName := CurrentFrame^.Chunk.VarNames[Inst.Operand];
              TempVal := CurrentFrame^.Chunk.Constants[Inst.Operand2];
              
              if TempVal.DataType <> dtNumeric then
                errMSG.callerror(45, 
                  'TVM.Run (opcAddGlobalConst: constant not numeric)', 
                  CurrentLine, CurrentCol);
              
              if not CurrentFrame^.Env.AtomicAddNumeric(VarName, TempVal.NumVal) then
              begin
                a := CurrentFrame^.Env.GetVar(VarName);
                try
                  if a.DataType = dtString then
                  begin
                    ResultVal := Helper_MergeStrings(a, TempVal);
                    try
                      CurrentFrame^.Env.AssignVar(VarName, ResultVal.Clone);
                    finally
                      ResultVal.Free;
                    end;
                  end
                  else
                    errMSG.callerror(96, 
                      'TVM.Run (opcAddGlobalConst: type mismatch)', 
                      CurrentLine, CurrentCol);
                finally
                  a.Free;
                end;
              end;
            end;            
            
          opcAddLocalConst:
            begin
              if (Inst.Operand < 0) or (Inst.Operand2 < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand < 0) or
                 (CurrentFrame^.BaseSlot + Inst.Operand >= STACK_MAX) or
                 (Inst.Operand2 >= CurrentFrame^.Chunk.Constants.Count) then
                errMSG.callerror(105, 'TVM.Run (opcAddLocalConst: operand OOB)',
                  CurrentLine, CurrentCol);
              
              a := FStack[CurrentFrame^.BaseSlot + Inst.Operand];
              b := CurrentFrame^.Chunk.Constants[Inst.Operand2];
              
              if (b = nil) or (b.DataType <> dtNumeric) then
                errMSG.callerror(45,
                  'TVM.Run (opcAddLocalConst: const bukan numeric)',
                  CurrentLine, CurrentCol);
              
              if (a <> nil) and (a.DataType = dtNumeric) then
                // FAST PATH: mutasi Double langsung
                a.FNumVal := a.FNumVal + b.NumVal
              else if (a = nil) or (a.DataType = dtNull) then
              begin
                // Coerce null → delta
                if a <> nil then a.Free;
                FStack[CurrentFrame^.BaseSlot + Inst.Operand] :=
                  TValue.CreateNum(b.NumVal);
              end
              else
                errMSG.callerror(96,
                  'TVM.Run (opcAddLocalConst: tipe tidak kompatibel)',
                  CurrentLine, CurrentCol);
            end;
            
          else //TVM.Run
            errMSG.callerror(47,'TVM.Run',CurrentLine, CurrentCol); 
        end; //case Inst.OpCode of
        
        // JIT-lite feedback collection
        if (Inst.OpCode in [opcAdd, opcSub, opcMul, opcDiv]) and
           (InterlockedCompareExchange(
              CurrentFrame^.Chunk.FActiveUses, 0, 0) = 1) then
        begin
          PInst := @CurrentFrame^.Chunk.Code[CurrentFrame^.IP - 1];
          
          // ✅ Validasi: chunk ini masih hidup dan valid.
          if (PInst <> nil) and (CurrentFrame^.IP - 1 < CurrentFrame^.Chunk.CodeCount) then
          begin
            // Gunakan InterlockedIncrement + atomic OR untuk menghindari race.
            // Word dan Byte selalu atomic pada x86/x64, tapi tetap kita
            // jaga dengan saturasi nilai.
            if PInst^.HitCount < 32000 then
              Inc(PInst^.HitCount);
            
            if (FTop >= 2) and 
               (FStack[FTop-2].DataType = dtNumeric) and 
               (FStack[FTop-1].DataType = dtNumeric) then
              PInst^.TypeFeedback := PInst^.TypeFeedback or 1
            else
              PInst^.TypeFeedback := PInst^.TypeFeedback or 2;
            
            if (PInst^.HitCount >= 100) and 
               (PInst^.HitCount < 200) and
               (PInst^.TypeFeedback = 1) then
            begin
              case PInst^.OpCode of
                opcAdd: PInst^.OpCode := opcAddNum;
                opcSub: PInst^.OpCode := opcSubNum;
                opcMul: PInst^.OpCode := opcMulNum;
                opcDiv: PInst^.OpCode := opcDivNum;
              end;
            end;
          end;
        end;
      end; // END INNER LOOP      
      LoopActive := False; // Jika mencapai titik ini, eksekusi VM selesai normal

    except
      on E: EScriptFatalError do raise;
      on E: Exception do
      begin
        STrace := GenerateStackTrace(); 
        
        // ✅ C-4: extract thrown value — kalau user throw, ambil ThrownValue,
        // kalau runtime error, bungkus jadi dict {message, trace}.
        ThrownVal := nil;
        if E is EScriptUserThrow then
        begin
          ThrownVal := EScriptUserThrow(E).ThrownValue;
          // Ambil ownership — jangan biarkan destructor EScriptUserThrow membebaskan
          EScriptUserThrow(E).ThrownValue := nil;
        end
        else
        begin
          ErrDict := TDictValue.Create;
          ErrDict.SetValue('message', TValue.CreateStr(E.Message));
          ErrDict.SetValue('trace', TValue.CreateStr(STrace));
          ThrownVal := TValue.CreateDict(ErrDict);
        end;
        
        // ✅ C-4: walk handler stack sampai ketemu type match
        Handled := False;
        while FExceptionCount > 0 do
        begin
          Dec(FExceptionCount);
          
          if ExceptionMatchesType(ThrownVal, FExceptions[FExceptionCount].TypeName) then
          begin
            // Match — dispatch ke handler ini
            while FLockDepth > FExceptions[FExceptionCount].BaseLockDepth do 
            begin ScriptLock.Release; Dec(FLockDepth); end;
            
            while (FFrameCount - 1) > FExceptions[FExceptionCount].FrameIdx do 
            begin
              if Assigned(FFrames[FFrameCount - 1].Env) then 
              begin 
                FFrames[FFrameCount - 1].Env.Release; 
                FFrames[FFrameCount - 1].Env := nil; 
              end;
              SafeClearFuncValue(FFrames[FFrameCount - 1].FuncValue);
              Dec(FFrameCount);
            end;
            
            CurrentFrame := @FFrames[FFrameCount - 1];
    
            FStackLock.Acquire;
            try
              while FTop > FExceptions[FExceptionCount].BaseTop do 
              begin
                Dec(FTop);
                if Assigned(FStack[FTop]) then 
                begin 
                  FStack[FTop].Free; 
                  FStack[FTop] := nil; 
                end;
              end;
            finally 
              FStackLock.Release; 
            end;
            
            Push(ThrownVal);
            ThrownVal := nil;   // ownership transferred to stack
            
            CurrentFrame^.IP := FExceptions[FExceptionCount].CatchIP;
            FState := vmRunning;
            Handled := True;
            Break;
          end;
          // else: type mismatch — coba handler berikutnya (outer)
        end;
     
        if not Handled then
        begin
          // Tidak ada handler yang cocok — propagate ke host
          if Assigned(ThrownVal) then
          begin
            ThrownVal.Free;
            ThrownVal := nil;
          end;
          
          // Print deferred to outer handler (runScript). Re-raised exception
          // always carries FormattedBanner (built below) so error is visible
          // regardless of caller (CLI or embed). Previously the banner was
          // dropped during re-raise, causing silent exit 1 for errors that
          // originated from errMSG.callerror (e.g. sandbox violations).
          
          while FLockDepth > 0 do 
          begin 
            ScriptLock.Release; 
            Dec(FLockDepth); 
          end;
          
          for i := 0 to FFrameCount - 1 do
          begin
            if Assigned(FFrames[i].Env) then
            begin
              ZombieLock.Acquire;
              try
                if Assigned(ZombieQueue) then
                  ZombieQueue.Add(FFrames[i].Env);
              finally
                ZombieLock.Release;
              end;
              FFrames[i].Env := nil;
            end;
            SafeClearFuncValue(FFrames[i].FuncValue);
          end;
          
          while FTop > 0 do 
          begin 
            Dec(FTop); 
            if Assigned(FStack[FTop]) then 
            begin 
              FStack[FTop].Free; 
              FStack[FTop] := nil; 
            end; 
          end;
          
          FState := vmDead; 
          LoopActive := False;
          
          // Re-raise with FormattedBanner preserved (or built if missing)
          // + STrace appended. Outer handler (runScript) prints once.
          if E is EScriptRuntimeError then
            ReRaiseBanner := EScriptRuntimeError(E).FormattedBanner
          else
            ReRaiseBanner := '';

          if ReRaiseBanner = '' then
            ReRaiseBanner := #10'=== RUNTIME EXCEPTION ==='#10 + E.Message;

          if STrace <> '' then
            ReRaiseBanner := ReRaiseBanner + #10#10 + STrace;

          if Pos('Interpreter Halted:', E.Message) > 0 then
            ReRaiseErr := EScriptRuntimeError.Create(E.Message)
          else
            ReRaiseErr := EScriptRuntimeError.Create('Interpreter Halted: ' + E.Message);

          ReRaiseErr.FormattedBanner := ReRaiseBanner;
          raise ReRaiseErr;
        
        end;
      end;
    end;

  end; // END OUTER LOOP
  
  FState := vmDead;
  
  // ✅ FIX P2.1: Hapus redundant loop — CleanStackTo sudah bersihkan
  //    Tambahkan assertion untuk verifikasi di debug build
  {$IFDEF DEBUG}
  Assert(FTop = 0, 'Stack tidak bersih setelah eksekusi VM!');
  {$ENDIF}
  
  if Assigned(FFrames[0].Env) then 
  begin
    FFrames[0].Env.Release;
    FFrames[0].Env := nil; 
  end;
  
  // ✅ FIX P0.1: JANGAN free FuncValue — hanya nil-kan
  SafeClearFuncValue(FFrames[0].FuncValue);
  
  // ✅ TAHAP A — BUG-5: Hanya isi Result jika belum di-set oleh opcHalt
  if not FHasResult then
    Result := TValue.CreateNull;
end;

function TVM.Resume(Arg: TValue): TValue;
begin
  Result := nil;

  // 1. Cek jika coroutine sudah selesai/mati
  if FState = vmDead then 
    errMSG.callerror(135,'TVM.Resume',errMSG.xrow,errMSG.xcol); 
  
  // 2. Pastikan coroutine memang dalam kondisi terjeda (yielded) atau siap jalan (ready/running)
  if (FState <> vmYielded) and (FState <> vmReady) then 
    errMSG.callerror(136,'TVM.Resume',errMSG.xrow,errMSG.xcol); 

  // 3. Masukkan nilai argumen dari resume ke dalam stack sebagai hasil dari ekspresi 'yield' di dalam script
  if FState = vmYielded then
  begin
    if Assigned(Arg) then 
      Push(Arg.Clone) 
    else 
      Push(TValue.CreateNull);
  end;
    
  // 4. Lanjutkan eksekusi VM dari IP terakhir
  Result := Run(nil, True);
end;

procedure TVM.InitAsCoroutine(FuncValue: TValue; BaseEnv: TSymbolTable);
begin
  FTop := 0;
  FFrameCount := 1;
  FFrames[0].FuncValue := FuncValue.Clone;
  FFrames[0].Chunk := FuncValue.FuncVal.Chunk;
  FFrames[0].IP := 0;
  FFrames[0].BaseSlot := 0;
  if Assigned(FuncValue.ClosureEnv) then
    FFrames[0].Env := FuncValue.ClosureEnv
  else
    FFrames[0].Env := BaseEnv;
  FFrames[0].Env.Retain;
  FState := vmReady;

  // D.1 fix: init state yang biasanya di-set oleh Run(IsResume=False)
  FStartTime := GetTickCount64;
  FInstructionCount := 0;
  EnsureInlineCache(FuncValue.FuncVal.Chunk.CodeCount);
end;

//yield===================
//Coroutine (Yield/Resume)
//========================


constructor TVMFunction.Create;
begin
  FRefCount := 1;
  Chunk := nil;
end;

destructor TVMFunction.Destroy;
var
  i: Integer;
begin
  if Assigned(Chunk) then Chunk.Free;
  for i := 0 to High(Params) do
  begin
    if Assigned(Params[i].DefaultChunk) then
      Params[i].DefaultChunk.Free;
  end;

  inherited;
end;

procedure TVMFunction.Retain;
begin
  InterlockedIncrement(FRefCount);
end;

procedure TVMFunction.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

//event===================
//event loop
//========================
procedure ProcessGCZombies;
var
  ProcessedCount, DynamicLimit: Integer;
  Obj: TObject;
begin
  if not Assigned(ZombieQueue) then Exit;
  
  ZombieLock.Acquire;
  try
    if ZombieQueue.Count = 0 then Exit;
    // Dinamis: Bersihkan 20% dari total antrean atau minimal 50 objek
    DynamicLimit := ZombieQueue.Count div 5;
    if DynamicLimit < 50 then DynamicLimit := 50;
  finally
    ZombieLock.Release;
  end;

  ProcessedCount := 0;
  while ProcessedCount < DynamicLimit do
  begin
    Obj := nil;
    ZombieLock.Acquire;
    try
      if ZombieQueue.Count > 0 then
      begin
        Obj := TObject(ZombieQueue[ZombieQueue.Count - 1]);
        ZombieQueue.Delete(ZombieQueue.Count - 1);
      end;
    finally
      ZombieLock.Release; 
    end;

    if Obj = nil then Break; 
    Inc(ProcessedCount);

    // KEAJAIBAN POLIMORFISME: Tahap 1, 2, dan 3 tereksekusi tanpa RTTI
    TGCManagedObject(Obj).Retain;
    try
      TGCManagedObject(Obj).ClearReferences;
    finally
      TGCManagedObject(Obj).Release; 
    end;
  end;
end;

constructor TEventLoop.Create;
begin
  FTasks := TList.Create;
  FLock := TCriticalSection.Create;
  FWakeEvent := RTLEventCreate;
end;

destructor TEventLoop.Destroy;
var
  i: Integer;
  Task: PEventTask;
begin
  FLock.Acquire;
  try
    for i := 0 to FTasks.Count - 1 do
    begin
      Task := PEventTask(FTasks[i]);
      if Assigned(Task^.CallbackFunc) then Task^.CallbackFunc.Free;
      if Assigned(Task^.Payloads) then Task^.Payloads.Free;
      Dispose(Task);
    end;
    FTasks.Clear;
  finally
    FLock.Release;
  end;
  FTasks.Free;
  FLock.Free;
  RTLEventDestroy(FWakeEvent);
  inherited;
end;

function TEventLoop.SetTimer(Callback: TValue; DelayMs: QWord; IsInterval: Boolean): Integer;
var NewTask: PEventTask;
begin
  if not (Callback.DataType in [dtFunction, dtNative]) then errMSG.callerror(137, 'TEventLoop.SetTimer', errMSG.xrow, errMSG.xcol);
  NewTask := New(PEventTask);
  if IsInterval then NewTask^.TaskType := etInterval else NewTask^.TaskType := etTimer;
  NewTask^.CallbackFunc := Callback.Clone; 
  NewTask^.Payloads := TValueList.Create(True);
  NewTask^.IntervalMs := DelayMs;
  NewTask^.TriggerTime := GetTickCount64 + DelayMs;
  NewTask^.IsActive := True;

  NewTask^.TimerID := InterlockedIncrement64(GTimerCounter);
  Result := Integer(NewTask^.TimerID);

  FLock.Acquire;
  try
    FTasks.Add(NewTask);
  finally
    FLock.Release;
  end;
  RTLEventSetEvent(FWakeEvent);
end;

function TEventLoop.ClearTimer(TimerID: Int64): Boolean;
var
  i: Integer;
  Task: PEventTask;
begin
  Result := False;
  FLock.Acquire;
  try
    for i := 0 to FTasks.Count - 1 do
    begin
      Task := PEventTask(FTasks[i]);
      if Assigned(Task) and (Task^.TimerID = TimerID) and Task^.IsActive then
      begin
        Task^.IsActive := False;
        Result := True;
        Break;
      end;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TEventLoop.PushIOPayload(Callback: TValue; Payload: TValue);
var NewTask: PEventTask;
begin
  NewTask := New(PEventTask);
  NewTask^.TaskType := etIOWait;
  NewTask^.CallbackFunc := Callback.Clone;
  NewTask^.Payloads := TValueList.Create(True);
  NewTask^.Payloads.Add(Payload.Clone); // <-- PERBAIKAN: Wajib dikloning untuk mencegah Dangling Pointer dari Thread asal
  NewTask^.TriggerTime := 0; 
  NewTask^.IsActive := True;

  FLock.Acquire;
  try
    FTasks.Add(NewTask);
  finally
    FLock.Release;
  end;
  RTLEventSetEvent(FWakeEvent); 
end;

procedure TEventLoop.RunLoop(CallEnv: TSymbolTable);
var
  i, ActiveCount, ReadyCount: Integer;
  Task: PEventTask;
  CurrentTime, NextWakeTime, SleepDelta: QWord;
  SafeWaitTime: Integer;
  MiniVM: TVM; 
  TempChunk: TChunk; 
  PayloadItem: TValue;
  ResultVal: TValue;
  ReadyTasks: array of PEventTask; 
  DeadTasks: array of PEventTask;
  DeadCount: Integer;
  SavedContext: TEngineContext;   // ✨ PHASE 7.5
  Ctx: TEngineContext;      // ✅ T-2b
  HasWorker: Boolean;       // ✅ T-2b
  StuckCount: Integer; 
begin
  // ✨ FIX LANGKAH 8: Set context untuk thread ini dari CallEnv
  // Ini memastikan semua TValue yang dibuat dari dalam event loop callbacks
  // akan menggunakan TEngineContext yang benar (bukan global fallback).
  SavedContext := GCurrentContext;
  if Assigned(CallEnv) then
  begin
    try
      GCurrentContext := CallEnv.GetGlobal.Context;
    except
      // Fallback: keep existing context (mis. saat GetGlobal throw)
    end;
  end;
  
  StuckCount:= 0; 
  try
    repeat
      //if Assigned(CheckPendingSignalsHook) then
        //CheckPendingSignalsHook(CallEnv);      
      if Assigned(TickCoTasksHook) then
        TickCoTasksHook;
      
      if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
    
      // B.1.4: tick WS event loop (non-blocking, 20ms timeout)
      if Assigned(GWSEventLoop) then
      begin
        try
          { v1.9.3: non-blocking poll when idle (no WS clients + no tasks).
            Saves ~20ms startup for pure CLI scripts. }
          if (GWSEventLoop.ActiveConns > 0) or (FTasks.Count > 0) then
            GWSEventLoop.Tick(20)
          else
            GWSEventLoop.Tick(0);
        except
          // fail-silent — error WS tidak boleh matikan script event loop
        end;
      end;
      
      if Assigned(ProcessAsyncCallbacksHook) then
        ProcessAsyncCallbacksHook;   
        
      ActiveCount := 0; ReadyCount  := 0; DeadCount := 0;      
      CurrentTime := GetTickCount64; 
      NextWakeTime := High(QWord); 

      // === FASE 1: Snapshot task yang siap eksekusi ===
      FLock.Acquire;
      try
        SetLength(ReadyTasks, FTasks.Count);
        SetLength(DeadTasks, FTasks.Count);
        
        for i := FTasks.Count - 1 downto 0 do
        begin
          Task := PEventTask(FTasks[i]);
          if not Task^.IsActive then
          begin
            DeadTasks[DeadCount] := Task;
            Inc(DeadCount);
            FTasks.Delete(i); 
            Continue;
          end;
          
          Inc(ActiveCount);
          if CurrentTime >= Task^.TriggerTime then
          begin
            ReadyTasks[ReadyCount] := Task;
            Inc(ReadyCount);
          end else
          begin
            if Task^.TriggerTime < NextWakeTime then 
              NextWakeTime := Task^.TriggerTime;
          end;
        end;
      finally
        FLock.Release;
      end;

      // === FASE 2: Bersihkan task mati ===
      for i := 0 to DeadCount - 1 do
      begin
        Task := DeadTasks[i];
        if Assigned(Task^.CallbackFunc) then Task^.CallbackFunc.Free;
        if Assigned(Task^.Payloads) then Task^.Payloads.Free;
        Dispose(Task);
      end;
      SetLength(DeadTasks, 0);
      
      // === FASE 3: Eksekusi task yang siap ===
      for i := 0 to ReadyCount - 1 do
      begin
        Task := ReadyTasks[i];
        
        // Inisialisasi nil SEBELUM try agar finally aman
        MiniVM := nil;
        TempChunk := nil;
        PayloadItem := nil;
        ResultVal := nil;
        
        // Inisialisasi threadvar lokal
        if not Assigned(errMSG) then errMSG := Terror.Create; 
        
        try
          try
            MiniVM := TVM.Create(CallEnv);
            TempChunk := TChunk.Create;
            
            // Push callback
            TempChunk.AddInstruction(opcConstant, 
              TempChunk.AddConstant(Task^.CallbackFunc.Clone));
            
            // Push payload (jika ada)
            if Task^.Payloads.Count > 0 then
            begin
              PayloadItem := Task^.Payloads[0];
              TempChunk.AddInstruction(opcConstant, 
                TempChunk.AddConstant(PayloadItem.Clone));
              TempChunk.AddInstruction(opcCall, 1);
              
              // Task non-interval: clear payload setelah eksekusi
              if Task^.TaskType <> etInterval then 
                Task^.Payloads.Clear; 
            end else 
              TempChunk.AddInstruction(opcCall, 0);
           
            TempChunk.AddInstruction(opcReturn);
            
            // Eksekusi dan simpan hasil
            ResultVal := MiniVM.Run(TempChunk);
            try
              if Assigned(ResultVal) then ResultVal.Free;
            finally
              ResultVal := nil;
            end;
            
          except
            on E: Exception do
            begin
              IOLock.Acquire;
              try 
                Writeln(#10'=== Unhandled Exception di Event Loop ==='#10, E.Message); 
              finally 
                IOLock.Release; 
              end;
            end;
          end;
        finally
          // Bersihkan resource lokal
          if Assigned(TempChunk) then 
          begin
            TempChunk.Free; 
            TempChunk := nil;
          end;
          if Assigned(MiniVM) then 
          begin
            MiniVM.Free;
            MiniVM := nil;
          end;
        end;    
        
        // === FASE 3b: Update scheduling ===
        FLock.Acquire; 
        try
          if Task^.TaskType = etInterval then
          begin
            // Reschedule untuk interval berikutnya
            Task^.TriggerTime := GetTickCount64 + Task^.IntervalMs;
            if Task^.TriggerTime < NextWakeTime then 
              NextWakeTime := Task^.TriggerTime;
          end else 
            Task^.IsActive := False; 
        finally 
          FLock.Release; 
        end;    
      end;

      // === FASE 4: Pemrosesan GC zombies ===
      ProcessGCZombies();

      // === FASE 5: Sleep jika tidak ada task siap ===
      if (ActiveCount > 0) and (ReadyCount = 0) then 
      begin
        CurrentTime := GetTickCount64;
        if NextWakeTime > CurrentTime then
        begin
          SleepDelta := NextWakeTime - CurrentTime;
          if SleepDelta > $7FFFFFFF then 
            SafeWaitTime := $7FFFFFFF
          else 
            SafeWaitTime := Integer(SleepDelta);
          
          RTLEventWaitFor(FWakeEvent, SafeWaitTime);
        end else 
        begin
          RTLEventWaitFor(FWakeEvent, 0); 
        end;
      end;
      RTLEventResetEvent(FWakeEvent);
      
      // ✅ T-2b: cek worker pool. Kalau masih ada task pending,
      // tunggu wake event singkat untuk memberi worker kesempatan
      // memposting hasil ke event loop.
      if ActiveCount = 0 then
      begin
        Ctx := GCurrentContext;
        HasWorker := Assigned(Ctx) and Assigned(Ctx.WorkerPool) 
                     and Ctx.WorkerPool.HasActiveTasks;
        
        if HasWorker then
        begin
          Inc(StuckCount);
          // ✅ T-2b: watchdog — max 5 detik stuck
          if StuckCount > 250 then   // 250 × 20ms = 5 detik
          begin
            WriteLn(ErrOutput, 
              '[loop] watchdog: worker pool stuck selama 5s, forcing exit');
            Flush(ErrOutput);
            Break;
          end;
          Sleep(20);
          Continue;
        end;
        Break;
      end
      else
        StuckCount := 0;   // reset setiap ada progress
      
    until False;
    
    // Final cleanup zombie setelah loop berakhir
    ProcessGCZombies();
    
  finally
    // ✨ FIX: Restore context ke state sebelumnya
    GCurrentContext := SavedContext;
  end;
end;

{ ✅ Non-blocking single iteration. Dipakai oleh Native_Sleep supaya
  worker pool / http async / timer callback dapat diproses selama
  script masih running, bukan hanya setelah script selesai. }
function TEventLoop.HasPendingTasks: Boolean;
begin
  Result := False;
  if Assigned(FTasks) then
  begin
    FLock.Acquire;
    try
      Result := FTasks.Count > 0;
    finally
      FLock.Release;
    end;
  end;
end;

function TEventLoop.TickOnce(CallEnv: TSymbolTable): Integer;
var
  i, ReadyCount, DeadCount: Integer;
  Task: PEventTask;
  CurrentTime: QWord;
  ReadyTasks: array of PEventTask;
  DeadTasks: array of PEventTask;
  MiniVM: TVM;
  TempChunk: TChunk;
  PayloadItem, ResultVal: TValue;
  SavedContext: TEngineContext;
begin
  Result := 0;
  //CheckPendingSignals(CallEnv);
  //TickCoTasks;
  
  if Assigned(CheckPendingSignalsHook) then
    CheckPendingSignalsHook(CallEnv);
  if Assigned(TickCoTasksHook) then
    TickCoTasksHook;
  
  SavedContext := GCurrentContext;
  if Assigned(CallEnv) then
    try GCurrentContext := CallEnv.GetGlobal.Context;
    except end;
  
  try
    if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Exit;
    
    ReadyCount := 0; DeadCount := 0;
    CurrentTime := GetTickCount64;
    
    FLock.Acquire;
    try
      SetLength(ReadyTasks, FTasks.Count);
      SetLength(DeadTasks, FTasks.Count);
      
      for i := FTasks.Count - 1 downto 0 do
      begin
        Task := PEventTask(FTasks[i]);
        if not Task^.IsActive then
        begin
          DeadTasks[DeadCount] := Task;
          Inc(DeadCount);
          FTasks.Delete(i);
          Continue;
        end;
        
        if CurrentTime >= Task^.TriggerTime then
        begin
          ReadyTasks[ReadyCount] := Task;
          Inc(ReadyCount);
        end;
      end;
    finally
      FLock.Release;
    end;
    
    for i := 0 to DeadCount - 1 do
    begin
      Task := DeadTasks[i];
      if Assigned(Task^.CallbackFunc) then Task^.CallbackFunc.Free;
      if Assigned(Task^.Payloads) then Task^.Payloads.Free;
      Dispose(Task);
    end;
    
    for i := 0 to ReadyCount - 1 do
    begin
      Task := ReadyTasks[i];
      MiniVM := nil;
      TempChunk := nil;
      PayloadItem := nil;
      ResultVal := nil;
      
      if not Assigned(errMSG) then errMSG := Terror.Create;
      
      try
        try
          MiniVM := TVM.Create(CallEnv);
          TempChunk := TChunk.Create;
          TempChunk.AddInstruction(opcConstant, 
            TempChunk.AddConstant(Task^.CallbackFunc.Clone));
          
          if Task^.Payloads.Count > 0 then
          begin
            PayloadItem := Task^.Payloads[0];
            TempChunk.AddInstruction(opcConstant, 
              TempChunk.AddConstant(PayloadItem.Clone));
            TempChunk.AddInstruction(opcCall, 1);
            
            if Task^.TaskType <> etInterval then 
              Task^.Payloads.Clear; 
          end else 
            TempChunk.AddInstruction(opcCall, 0);
          
          TempChunk.AddInstruction(opcReturn);
          
          ResultVal := MiniVM.Run(TempChunk);
          if Assigned(ResultVal) then ResultVal.Free;
        except
          on E: Exception do
          begin
            IOLock.Acquire;
            try 
              Writeln(#10'=== Uncaught in TickOnce ==='#10, E.Message); 
            finally 
              IOLock.Release; 
            end;
          end;
        end;
      finally
        if Assigned(TempChunk) then TempChunk.Free;
        if Assigned(MiniVM) then MiniVM.Free;
      end;
      
      FLock.Acquire;
      try
        if Task^.TaskType = etInterval then
          Task^.TriggerTime := GetTickCount64 + Task^.IntervalMs
        else 
          Task^.IsActive := False; 
      finally 
        FLock.Release; 
      end;
      
      Inc(Result);
    end;
  finally
    GCurrentContext := SavedContext;
  end;
end;

constructor TNativeEventEmitter.Create;
begin
  FListeners := TEventBusMap.Create;
  FLock := TCriticalSection.Create;
end;

destructor TNativeEventEmitter.Destroy;
var
  i: Integer;
begin
  for i := 0 to FListeners.Count - 1 do
    FListeners.Data[i].Free; // Otomatis menghancurkan memori list internalnya
  FListeners.Free;
  FLock.Free;
  inherited;
end;

procedure TNativeEventEmitter.Subscribe(const EventName: string; Callback: TValue);
var
  List: TValueList;
  Idx: Integer;
begin
  if Callback.DataType <> dtFunction then
    raise EScriptRuntimeError.Create('Fatal: Subscribe membutuhkan argumen callback berupa fungsi!'); 

  FLock.Acquire;
  try
    Idx := FListeners.IndexOf(EventName);
    if Idx = -1 then
    begin
      List := TValueList.Create(True);
      FListeners.Add(EventName, List);
    end else
    begin
      List := FListeners.Data[Idx];
    end;
    List.Add(Callback.Clone); // Isolasi memory function
  finally
    FLock.Release;
  end;
end;

procedure TNativeEventEmitter.EmitEvent(const EventName: string; Args: TObjectList; CallEnv: TSymbolTable);
var
  Idx, i, argIdx: Integer;
  List, Snapshot: TValueList;
  TargetCallback, PayloadItem: TValue;
  MiniVM: TVM;
  TempChunk: TChunk;
begin
  Snapshot := TValueList.Create(True); // Penampung aman
  
  FLock.Acquire;
  try
    Idx := FListeners.IndexOf(EventName);
    if Idx <> -1 then
    begin
      List := FListeners.Data[Idx];
      // Salin referensi callback secepat mungkin
      for i := 0 to List.Count - 1 do
        Snapshot.Add(List[i].Clone); 
    end;
  finally
    // MUTLAK: Lepaskan kunci SEBELUM eksekusi VM agar thread lain tidak Hang!
    FLock.Release; 
  end;

  if Snapshot.Count = 0 then
  begin
    Snapshot.Free;
    Exit;
  end;

  try
    // Eksekusi callback dengan aman di luar Critical Section
    for i := 0 to Snapshot.Count - 1 do
    begin
      TargetCallback := Snapshot[i];
      MiniVM := TVM.Create(CallEnv.GetGlobal);
      TempChunk := TChunk.Create;
      try
        TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(TargetCallback.Clone));
        
        for argIdx := 1 to Args.Count - 1 do 
        begin
          PayloadItem := TValue(Args[argIdx]);
          TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(PayloadItem.Clone));
        end;
        
        TempChunk.AddInstruction(opcCall, Args.Count - 1);
        TempChunk.AddInstruction(opcReturn);
        
        MiniVM.Run(TempChunk).Free; 
      except
        on E: Exception do
        begin
          IOLock.Acquire;
          try Writeln('=== Event Emitter Exception pada [', EventName, '] ==='#10, E.Message); finally IOLock.Release; end;
        end;
      end;
      
      TempChunk.Free;
      MiniVM.Free;
    end;
  finally
    Snapshot.Free; // Bersihkan snapshot
  end;
end;

procedure TNativeEventEmitter.Mark;
var
  i: Integer;
  List: TValueList;
begin
  FLock.Acquire;
  try
    if Assigned(FListeners) then
    begin
      for i := 0 to FListeners.Count - 1 do
      begin
        List := FListeners.Data[i];
        if Assigned(List) then
        begin
          List.Mark; // TValueList sudah memiliki prosedur Mark Anda sendiri
        end;
      end;
    end;
  finally
    FLock.Release;
  end;
end;

//========================
//NATIVE GROUP============
//========================
function Native_GetTick(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateNum(GetTickCount64);
end;

function Native_Sleep(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ms, Chunk, Elapsed: Integer;
  Ctx: TEngineContext;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    errMSG.callerror(138, 'Native_Sleep', errMSG.xrow, errMSG.xcol); 
    
  Ms := Trunc(TValue(Args[0]).NumVal);
  if Ms <= 0 then
    Exit(TValue.CreateNull);

  Ctx := GetContextFromEnv(CallEnv);

  Elapsed := 0;
  while Elapsed < Ms do
  begin
    Chunk := 10;
    if Ms - Elapsed < Chunk then
      Chunk := Ms - Elapsed;
    
    // Tick WS event loop (blocking sampai Chunk ms)
    if Assigned(GWSEventLoop) then
      try GWSEventLoop.Tick(Chunk); except end;
    
    // ✅ Tick per-engine event loop (worker pool, http.getAsync, timer)
    // agar callback fire selama script masih running.
    if Assigned(Ctx) and Assigned(Ctx.EventLoop) then
      try Ctx.EventLoop.TickOnce(CallEnv); except end;
    
    if Assigned(ProcessAsyncCallbacksHook) then
      ProcessAsyncCallbacksHook;    
    
    // Hindari busy loop kalau GWSEventLoop tidak ada
    if not Assigned(GWSEventLoop) then
      Sleep(Chunk);
    
    Inc(Elapsed, Chunk);
  end;
    
  Result := TValue.CreateNull;
end;

function Native_SetTimeout(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
  FnVal: TValue;
  DelayMs: Integer;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtFunction) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(140, 'setTimeout(fn, ms)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  FnVal := TValue(Args[0]);
  DelayMs := Trunc(TValue(Args[1]).NumVal);
  if DelayMs < 0 then DelayMs := 0;

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) or not Assigned(Ctx.EventLoop) then
  begin
    errMSG.callerror(144, 'setTimeout: event loop tidak tersedia', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Result := TValue.CreateNum(Ctx.EventLoop.SetTimer(FnVal, QWord(DelayMs), False));
end;

function Native_SetInterval(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
  FnVal: TValue;
  DelayMs: Integer;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtFunction) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(140, 'setInterval(fn, ms)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  FnVal := TValue(Args[0]);
  DelayMs := Trunc(TValue(Args[1]).NumVal);
  if DelayMs < 1 then DelayMs := 1;

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) or not Assigned(Ctx.EventLoop) then
  begin
    errMSG.callerror(144, 'setInterval: event loop tidak tersedia', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Result := TValue.CreateNum(Ctx.EventLoop.SetTimer(FnVal, QWord(DelayMs), True));
end;

function Native_ClearTimer(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
  TimerID: Int64;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'clearTimeout(id)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  TimerID := Trunc(TValue(Args[0]).NumVal);

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) or not Assigned(Ctx.EventLoop) then
    Exit(TValue.CreateBool(False));

  Result := TValue.CreateBool(Ctx.EventLoop.ClearTimer(TimerID));
end;

function Native_On(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('on(event, callback) membutuhkan 2 argumen (string, function)');
  
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) or not Assigned(Ctx.EventEmitter) then
    raise EScriptRuntimeError.Create('EventEmitter tidak tersedia di engine context');
  
  Ctx.EventEmitter.Subscribe(TValue(Args[0]).StrVal, TValue(Args[1]));
  Result := TValue.CreateBool(True);
end;

function Native_Emit(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('emit(event, [args]) membutuhkan minimal 1 argumen string');
  
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) or not Assigned(Ctx.EventEmitter) then
    raise EScriptRuntimeError.Create('EventEmitter tidak tersedia di engine context');
  
  Ctx.EventEmitter.EmitEvent(TValue(Args[0]).StrVal, Args, CallEnv);
  Result := TValue.CreateBool(True);
end;

{ ====================================================================
  RUNTIME METRICS
  ==================================================================== }
function Native_RuntimeStats(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Stats: TDictValue;
  Gen0Count, Gen1Count, ZombieCount, VmCount: Integer;
  
  CtxStats: TEngineContext;
  MemUsed: Int64;
  MemQuota: Int64;  
begin
  Stats := TDictValue.Create;
  try
    // GC stats
    MemLock.Acquire;
    try
      if Assigned(Gen0Objects) then Gen0Count := Gen0Objects.Count else Gen0Count := 0;
      if Assigned(Gen1Objects) then Gen1Count := Gen1Objects.Count else Gen1Count := 0;
    finally
      MemLock.Release;
    end;
    
    ZombieLock.Acquire;
    try
      if Assigned(ZombieQueue) then ZombieCount := ZombieQueue.Count else ZombieCount := 0;
    finally
      ZombieLock.Release;
    end;
    
    VmCount := 0;
    if Assigned(ActiveVMs) then
    begin
      GCRootLock.Acquire;
      try
        VmCount := ActiveVMs.Count;
      finally
        GCRootLock.Release;
      end;
    end;
    
    CtxStats := GetContextFromEnv(CallEnv);
    if Assigned(CtxStats) and (CtxStats.FEngineMagic = ENGINE_MAGIC_CONST) then
    begin
      MemUsed := InterlockedCompareExchange64(CtxStats.MemUsage, 0, 0);
      MemQuota := CtxStats.MemQuota;
    end
    else
    begin
      MemUsed := GlobalMemUsage;
      MemQuota := GlobalMemQuota;
    end;
    
    Stats.SetValue('memory_used', TValue.CreateNum(MemUsed));
    Stats.SetValue('memory_quota', TValue.CreateNum(MemQuota));
    Stats.SetValue('memory_percent', TValue.CreateNum(
      Math.IfThen(MemQuota > 0, 100.0 * MemUsed / MemQuota, 0)));    
    
    Stats.SetValue('gc_gen0', TValue.CreateNum(Gen0Count));
    Stats.SetValue('gc_gen1', TValue.CreateNum(Gen1Count));
    Stats.SetValue('gc_zombie', TValue.CreateNum(ZombieCount));
    Stats.SetValue('active_vms', TValue.CreateNum(VmCount));
    Stats.SetValue('active_threads', TValue.CreateNum(ActiveThreads));
    Stats.SetValue('gc_running', TValue.CreateNum(IsGCRunning));
    
    Result := TValue.CreateDict(Stats);
  except
    Stats.Free;
    raise;
  end;
end;

function Native_ProfilerEnable(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  Ctx := GetContextFromEnv(CallEnv);   // ✨ PHASE 7
  if Assigned(Ctx) and Assigned(Ctx.Profiler) then
    Ctx.Profiler.Enable;
  Result := TValue.CreateNull;
end;

function Native_ProfilerDisable(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  // ✨ PHASE 7.5: Ambil context dari CallEnv (bukan global)
  Ctx := GetContextFromEnv(CallEnv);
  
  if Assigned(Ctx) and Assigned(Ctx.Profiler) then
    Ctx.Profiler.Disable;
  // Fail-silent: disable saat context nil bukan error kritis
  
  Result := TValue.CreateNull;
end;

function Native_ProfilerReport(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
  FileName: string;
begin
  FileName := '';
  if (Args.Count >= 1) and (Args[0] <> nil) and (TValue(Args[0]).DataType = dtString) then
    FileName := TValue(Args[0]).StrVal;
  
  // ✨ PHASE 7.5: Ambil context dari CallEnv (bukan global)
  Ctx := GetContextFromEnv(CallEnv);
  
  if not Assigned(Ctx) or not Assigned(Ctx.Profiler) then
  begin
    // Tidak ada profiler — return nilai netral
    if FileName = '' then
      Result := TValue.CreateStr('Profiler tidak tersedia di engine context')
    else
      Result := TValue.CreateNull;
    Exit;
  end;
  
  // Akses via context
  if FileName = '' then
    Result := TValue.CreateStr(Ctx.Profiler.GetReport)
  else
  begin
    Ctx.Profiler.DumpReport(FileName);
    Result := TValue.CreateNull;
  end;
end;

//print===================
//========================
function BuildStringArray(Args: TObjectList): TStringArray;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, Args.Count);
  for i := 0 to Args.Count - 1 do
    Result[i] := TValueToString(TValue(Args[i]), False);
end;

procedure ProcessPrintIO(Args: TObjectList; AutoNewLine: Boolean);
var
  i: Integer;
  StrArray: TStringArray;
begin
  if Args.Count = 0 then
  begin
    if AutoNewLine then 
    begin IOLock.Acquire; try Writeln; finally IOLock.Release; end; end;
    Exit;
  end;

  StrArray := BuildStringArray(Args);
  IOLock.Acquire; 
  try
    for i := 0 to High(StrArray) do
      if StrArray[i] <> '' then Write(StrArray[i]);
    if AutoNewLine then Writeln;    
  finally
    IOLock.Release;
  end;
end;

function Native_Print(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  ProcessPrintIO(Args, False);
  Result := TValue.CreateNull;
end;

function Native_Println(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  ProcessPrintIO(Args, True);
  Result := TValue.CreateNull;
end;

//input===================
//========================
function Native_Input(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  S: string;
begin
  // Jika ada argumen string, cetak sebagai Prompt terlebih dahulu
  if (Args.Count > 0) and (TValue(Args[0]).DataType = dtString) then
  begin
    IOLock.Acquire;
    try
      Write(TValue(Args[0]).StrVal);
    finally
      IOLock.Release;
    end;
  end else 
  if Args.Count > 0 then
    raise EScriptRuntimeError.Create('Fungsi input() hanya menerima argumen berupa string prompt opsional.');

  // Baca input dari Standard Input (Terminal)
  Readln(S);
  
  Result := TValue.CreateStr(S);
end;

//thread==================
//========================
constructor TScriptThread.Create(AFunc: TValue; AArgs: TValue;
  ABaseEnv: TSymbolTable; AContext: TEngineContext = nil;
  const AScriptFileName: string = '');  
begin
  FFuncVal := nil;
  FArgsVal := nil;
  FThreadEnv := nil;
  FOwnerContext := nil;

  inherited Create(True);
  FreeOnTerminate := False;

  // Registrasi thread ke global list untuk join di akhir program
  if not Assigned(ScriptThreadList) then
  begin
    if not Assigned(ScriptThreadLock) then
      ScriptThreadLock := TCriticalSection.Create;
    ScriptThreadLock.Acquire;
    try
      if not Assigned(ScriptThreadList) then
        ScriptThreadList := TList.Create;
    finally
      ScriptThreadLock.Release;
    end;
  end;
  
  ScriptThreadLock.Acquire;
  try
    ScriptThreadList.Add(Self);
  finally
    ScriptThreadLock.Release;
  end;

  try
    InterlockedIncrement(ActiveThreads);

    if Assigned(AContext) then
    begin
      AContext.Retain;
      FOwnerContext := AContext;
    end;

    if not Assigned(AFunc) or
       (AFunc.DataType <> dtFunction) or
       not Assigned(AFunc.FuncVal) then
      raise EScriptRuntimeError.Create(
        'thread(): argumen pertama harus berupa function'
      );

    FFuncVal := AFunc.Clone;

    if Assigned(AArgs) and
       (AArgs.DataType <> dtNull) then
      FArgsVal := AArgs.DeepClone
    else
      FArgsVal := TValue.CreateNull;
 
    {
      Thread environment menjadi child dari closure environment.
      Create() sudah memiliki reference pertama.
      Jangan Retain tambahan.
    }
    if Assigned(FFuncVal.ClosureEnv) then
      FThreadEnv := TSymbolTable.Create(FFuncVal.ClosureEnv)
    else if Assigned(ABaseEnv) then
      FThreadEnv := TSymbolTable.Create(ABaseEnv.GetGlobal)
    else
      raise EScriptRuntimeError.Create(
        'Gagal membuat environment untuk thread'
      );

    if Assigned(FOwnerContext) then
      FThreadEnv.Context := FOwnerContext;

    FScriptFileName := AScriptFileName;
    Start;
  except
    on E: Exception do
    begin
      if Assigned(FFuncVal) then
      begin
        FFuncVal.Free;
        FFuncVal := nil;
      end;

      if Assigned(FArgsVal) then
      begin
        FArgsVal.Free;
        FArgsVal := nil;
      end;

      if Assigned(FThreadEnv) then
      begin
        FThreadEnv.Release;
        FThreadEnv := nil;
      end;

      if Assigned(FOwnerContext) then
      begin
        FOwnerContext.Release;
        FOwnerContext := nil;
      end;

      InterlockedDecrement(ActiveThreads);
      raise;
    end;
  end;
end;

destructor TScriptThread.Destroy;
begin
  // ═══════════════════════════════════════════════════════════════
  // ✅ TAHAP A FIX: VM di-free SEBELUM Chunk.
  //
  // VM.Destroy memanggil FActiveChunks[i].ReleaseUse. Jika Chunk
  // sudah dibebaskan terlebih dahulu, ReleaseUse menulis ke memori
  // yang sudah milik heap allocator → corrupt → AV di thread lain.
  // ═══════════════════════════════════════════════════════════════
  
  if Assigned(FThreadVM) then
  begin
    try
      FThreadVM.Free;
    except
      on E: Exception do
      begin
        if Assigned(IOLock) then
        begin
          IOLock.Acquire;
          try Writeln('Thread cleanup error (VM): ', E.Message);
          finally IOLock.Release; end;
        end;
      end;
    end;
    FThreadVM := nil;
  end;

  if Assigned(FThreadChunk) then
  begin
    try
      FThreadChunk.Free;
    except
      on E: Exception do
      begin
        if Assigned(IOLock) then
        begin
          IOLock.Acquire;
          try Writeln('Thread cleanup error (Chunk): ', E.Message);
          finally IOLock.Release; end;
        end;
      end;
    end;
    FThreadChunk := nil;
  end;

  // ─── Setelah VM & Chunk di-free, baru release sumber daya lain ───

  if Assigned(FFuncVal) then
  begin
    FFuncVal.Free;
    FFuncVal := nil;
  end;

  if Assigned(FArgsVal) then
  begin
    FArgsVal.Free;
    FArgsVal := nil;
  end;

  if Assigned(FThreadEnv) then
  begin
    FThreadEnv.Release;
    FThreadEnv := nil;
  end;

  if Assigned(FOwnerContext) then
  begin
    FOwnerContext.Release;
    FOwnerContext := nil;
  end;

  if InterlockedDecrement(ActiveThreads) <= 0 then
  begin
    if Assigned(ThreadEvent) and
       (InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0) then
    begin
      try
        RTLEventSetEvent(ThreadEvent);
      except
      end;
    end;
  end;

  inherited Destroy;
end;

procedure TScriptThread.Execute;
var
  LocalVM: TVM;
  TempChunk: TChunk;
  TempResult: TValue;
  ThreadFunc: TValue;

  SavedContext: TEngineContext;
  LocalContext: TEngineContext;
begin
  LocalVM := nil;
  TempChunk := nil;
  TempResult := nil;
  ThreadFunc := nil;

  if not Assigned(errMSG) then
    errMSG := Terror.Create;

  SavedContext := GCurrentContext;
  LocalContext := FOwnerContext;
  if not Assigned(LocalContext) and Assigned(FThreadEnv) then
    LocalContext := FThreadEnv.Context;
  if Assigned(LocalContext) then
    GCurrentContext := LocalContext;
  if FScriptFileName <> '' then
    FileName := FScriptFileName;

  try
    if not Assigned(FFuncVal) then Exit;
    if FFuncVal.DataType <> dtFunction then Exit;

    RandSeed := GetTickCount64 xor GetThreadID;
    ThreadFunc := FFuncVal.Clone;

    LocalVM := TVM.Create(FThreadEnv);

    TempChunk := TChunk.Create;

    TempChunk.AddInstruction(opcConstant,
      TempChunk.AddConstant(ThreadFunc));

    ThreadFunc := nil;

    TempChunk.AddInstruction(opcCall, 0);
    TempChunk.AddInstruction(opcHalt);

    TempResult := LocalVM.Run(TempChunk);

    if Assigned(TempResult) then
    begin
      TempResult.Free;
      TempResult := nil;
    end;

  except
    on E: Exception do
    begin
      PushThreadError(Format('Thread[%x] %s: %s',
        [GetThreadID, E.ClassName, E.Message]));
  
      // Cetak ke console hanya jika verbose mode diaktifkan
      if GVerboseThreadErrors and Assigned(IOLock) then
      begin
        IOLock.Acquire;
        try
          Writeln;
          Writeln('=== THREAD ERROR ===');
          Writeln('Pesan: ', E.Message);
        finally
          IOLock.Release;
        end;
      end;
    end;
  end;
  
  if Assigned(ThreadFunc) then
  begin
    ThreadFunc.Free;
    ThreadFunc := nil;
  end;

  FThreadVM := LocalVM;
  FThreadChunk := TempChunk;
  LocalVM := nil;
  TempChunk := nil;
  
  GCurrentContext := SavedContext;
end;

//jembatan native thread untuk script
function Native_RunThread(Args: TObjectList; CallEnv: TSymbolTable): TValue;
const
  MAX_SCRIPT_THREADS = 64;
var
  TargetFunc: TValue;
  TargetArgs: TValue;
  Ctx: TEngineContext;
begin
  // ─── Validasi argumen ───
  if Args.Count < 1 then
    raise EScriptRuntimeError.Create(
      'thread() membutuhkan minimal 1 argumen (fungsi)');

  // ─── Batas maksimal thread aktif ───
  if InterlockedCompareExchange(ActiveThreads, 0, 0) >= MAX_SCRIPT_THREADS then
    raise EScriptRuntimeError.Create(
      'Fatal: Batas maksimal thread aktif tercapai.');

  // ─── Ambil fungsi target ───
  TargetFunc := TValue(Args[0]);

  if not Assigned(TargetFunc) or
     (TargetFunc.DataType <> dtFunction) or
     not Assigned(TargetFunc.FuncVal) then
    raise EScriptRuntimeError.Create(
      'Argumen pertama thread() harus berupa fungsi');

  // ─── Ambil argumen opsional ───
  // ══════════════════════════════════════════════════════════════════
  // FIX KRITIS: hanya ambil Args[1] jika fungsi target MEMILIKI parameter.
  //
  // Alasan: pada iterasi loop kedua dan seterusnya, Args.Count bisa
  // lebih besar dari yang diharapkan karena stack VM tidak sepenuhnya
  // bersih. Kalau kita ambil Args[1] tanpa cek, argumen hantu ini akan
  // diteruskan ke fungsi yang tidak punya parameter → nyangkut sebagai
  // slot lokal → menggeser operand opcForLoopCond.
  // ══════════════════════════════════════════════════════════════════
  TargetArgs := nil;
  if (Args.Count > 1) and
     (Length(TargetFunc.FuncVal.Params) > 0) then
    TargetArgs := TValue(Args[1]);

  // ─── Resolve engine context dari environment caller ───
  Ctx := GetContextFromEnv(CallEnv);

  // ─── Buat dan jalankan thread ───
  // TScriptThread.Create akan otomatis:
  //   1. Register ke ScriptThreadList (untuk join di runScript)
  //   2. Start thread dengan FreeOnTerminate := False
  //   3. Retain AContext (cleanup di TScriptThread.Destroy)
  TScriptThread.Create(TargetFunc, TargetArgs, CallEnv, Ctx, FileName);

  Result := TValue.CreateBool(True);
end;

function Native_PoolRun(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TargetFunc, TargetArgs, TargetCallback: TValue;
  Ctx: TEngineContext;   // ✨ FIX: deklarasi Ctx
begin
  if Args.Count < 1 then 
    raise EScriptRuntimeError.Create('pool.run() membutuhkan minimal 1 argumen fungsi!');
    
  TargetFunc := TValue(Args[0]);
  if TargetFunc.DataType <> dtFunction then
    raise EScriptRuntimeError.Create('Argumen pertama pool.run() harus fungsi!');

  TargetArgs := nil;
  TargetCallback := nil;

  if Args.Count >= 2 then TargetArgs := TValue(Args[1]);
  if Args.Count >= 3 then
  begin
    if TValue(Args[2]).DataType = dtFunction then
      TargetCallback := TValue(Args[2])
    else
      raise EScriptRuntimeError.Create('Argumen ketiga pool.run() harus fungsi callback!');
  end;

  // ✨ PHASE 7: Akses WorkerPool via context
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
    raise EScriptRuntimeError.Create('Worker pool tidak tersedia di engine context');
  
  EnsureWorkerPoolForCtx(Ctx);
  Ctx.WorkerPool.EnqueueTask(TargetFunc, TargetArgs, TargetCallback);

  Result := TValue.CreateBool(True);
end;

// ═══════════════════════════════════════════════════════════════
//  Package Manager Natives
// ═══════════════════════════════════════════════════════════════
// Build TValue array dari TStringList
function StringListToTValueArray(const L: TStringList): TValue;
var
  Arr: TValueList;
  I: Integer;
begin
  Arr := TValueList.Create(True);
  try
    for I := 0 to L.Count - 1 do
      Arr.Add(TValue.CreateStr(L[I]));
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

// pkg.install(registryDir, [projectDir]) → dict
//   {ok: bool, installed: [str], error: str}
function Native_PkgInstall(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  RegistryDir, ProjectDir: string;
  List: TStringList;
  Err: string;
  Dict: TDictValue;
  Ok: Boolean;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
  begin
    errMSG.callerror(144, 'pkg.install(registryDir, [projectDir]) butuh 1-2 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  if TValue(Args[0]).DataType <> dtString then
  begin
    errMSG.callerror(139, 'pkg.install: registryDir harus string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  RegistryDir := TValue(Args[0]).StrVal;
  ProjectDir := '';

  if Args.Count >= 2 then
  begin
    if TValue(Args[1]).DataType <> dtString then
    begin
      errMSG.callerror(139, 'pkg.install: projectDir harus string',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    ProjectDir := TValue(Args[1]).StrVal;
  end;

  // Default: current directory
  if ProjectDir = '' then
    ProjectDir := GetCurrentDir;

  // Registry dir: resolve relative ke cwd kalau bukan absolut
  if not ((Length(RegistryDir) > 0) and (RegistryDir[1] = '/')) then
    RegistryDir := GetCurrentDir + PathDelim + RegistryDir;

  List := TStringList.Create;
  try
    Ok := PSInstallProject(RegistryDir, ProjectDir, List, Err);

    Dict := TDictValue.Create;
    try
      Dict.SetValue('ok', TValue.CreateBool(Ok));
      if Ok then
      begin
        Dict.SetValue('installed', StringListToTValueArray(List));
        Dict.SetValue('projectDir', TValue.CreateStr(ProjectDir));
      end
      else
        Dict.SetValue('error', TValue.CreateStr(Err));
    except
      Dict.Free;
      raise;
    end;

    Result := TValue.CreateDict(Dict);
  finally
    List.Free;
  end;
end;

// pkg.list([projectDir]) → dict
//   {ok: bool, packages: [str], error: str}
function Native_PkgList(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ProjectDir: string;
  List: TStringList;
  Err: string;
  Dict: TDictValue;
  Ok: Boolean;
begin
  if Args.Count > 1 then
  begin
    errMSG.callerror(144, 'pkg.list([projectDir]) maksimal 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  ProjectDir := '';
  if Args.Count = 1 then
  begin
    if TValue(Args[0]).DataType <> dtString then
    begin
      errMSG.callerror(139, 'pkg.list: projectDir harus string',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    ProjectDir := TValue(Args[0]).StrVal;
  end;

  if ProjectDir = '' then
    ProjectDir := GetCurrentDir;

  List := TStringList.Create;
  try
    Ok := PSListInstalled(ProjectDir, List, Err);

    Dict := TDictValue.Create;
    try
      Dict.SetValue('ok', TValue.CreateBool(Ok));
      if Ok then
      begin
        Dict.SetValue('packages', StringListToTValueArray(List));
        Dict.SetValue('projectDir', TValue.CreateStr(ProjectDir));
      end
      else
        Dict.SetValue('error', TValue.CreateStr(Err));
    except
      Dict.Free;
      raise;
    end;

    Result := TValue.CreateDict(Dict);
  finally
    List.Free;
  end;
end;

// pkg.resolve(registryDir, manifestPath) → dict
//   {ok: bool, resolved: dict, error: str}
//   resolved = {name: {version, url, integrity}}
function Native_PkgResolve(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  RegistryDir, ManifestPath: string;
  M: TPSManifest;
  Reg: TPSLocalRegistry;
  Resolver: TPSResolver;
  L: TPSLockfile;
  Err: string;
  Dict, ResolvedDict, EntryDict: TDictValue;
  I: Integer;
  R: TPSResolved;
begin
  if Args.Count <> 2 then
  begin
    errMSG.callerror(144, 'pkg.resolve(registryDir, manifestPath) butuh 2 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  if (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'pkg.resolve: kedua argumen harus string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  RegistryDir := TValue(Args[0]).StrVal;
  ManifestPath := TValue(Args[1]).StrVal;

  if not ((Length(RegistryDir) > 0) and (RegistryDir[1] = '/')) then
    RegistryDir := GetCurrentDir + PathDelim + RegistryDir;
  if not ((Length(ManifestPath) > 0) and (ManifestPath[1] = '/')) then
    ManifestPath := GetCurrentDir + PathDelim + ManifestPath;

  Dict := TDictValue.Create;
  try
    M := TPSManifest.Create;
    try
      if not PSManifestLoad(ManifestPath, M) then
      begin
        Dict.SetValue('ok', TValue.CreateBool(False));
        Dict.SetValue('error', TValue.CreateStr('gagal parse manifest'));
        Exit(TValue.CreateDict(Dict));
      end;

      if not PSManifestValidate(M, Err) then
      begin
        Dict.SetValue('ok', TValue.CreateBool(False));
        Dict.SetValue('error', TValue.CreateStr('manifest tidak valid: ' + Err));
        Exit(TValue.CreateDict(Dict));
      end;

      Reg := TPSLocalRegistry.Create(RegistryDir);
      try
        Resolver := TPSResolver.Create(Reg);
        L := TPSLockfile.Create;
        try
          if not Resolver.Resolve(M, L, Err) then
          begin
            Dict.SetValue('ok', TValue.CreateBool(False));
            Dict.SetValue('error', TValue.CreateStr('resolve gagal: ' + Err));
            Exit(TValue.CreateDict(Dict));
          end;

          ResolvedDict := TDictValue.Create;
          for I := 0 to L.Resolved.Count - 1 do
          begin
            R := L.Resolved[I];
            EntryDict := TDictValue.Create;
            EntryDict.SetValue('version', TValue.CreateStr(R.Version));
            EntryDict.SetValue('url', TValue.CreateStr(R.URL));
            EntryDict.SetValue('integrity', TValue.CreateStr(R.Integrity));
            ResolvedDict.SetValue(R.Name, TValue.CreateDict(EntryDict));
          end;

          Dict.SetValue('ok', TValue.CreateBool(True));
          Dict.SetValue('resolved', TValue.CreateDict(ResolvedDict));
        finally
          L.Free;
          Resolver.Free;
        end;
      finally
        Reg.Free;
      end;
    finally
      M.Free;
    end;

    Result := TValue.CreateDict(Dict);
  except
    Dict.Free;
    raise;
  end;
end;

//tipe data===============
//========================
// Mengembalikan tipe data dalam bentuk String (huruf kecil)
function Native_TypeOf(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: TValue;
  Res: string;
begin
  if (Args = nil) or (Args.Count <> 1) then 
    raise EScriptRuntimeError.Create('typeOf() membutuhkan tepat 1 argumen');
    
  V := TValue(Args[0]);
  
  // <-- PERBAIKAN LOGIKA: Cegah Access Violation jika pointer V ternyata murni nil
  if not Assigned(V) then
  begin
    Result := TValue.CreateStr('null');
    Exit;
  end;
  
  case V.DataType of
    dtNumeric:  Res := 'numeric';
    dtString:   Res := 'string';
    dtBoolean:  Res := 'boolean';
    dtArray:    Res := 'array';
    dtObject:   Res := 'object';
    dtDict:     Res := 'dictionary';
    dtFunction: Res := 'function';
    dtNative:   Res := 'native_function';
    dtClassDef: Res := 'class_definition';
    dtNull:     Res := 'null';
    dtPointer:  Res := 'pointer'; 
    dtDLLHandle: Res := 'dll';  
    else        Res := 'unknown';
  end;
  
  Result := TValue.CreateStr(Res);
end;

function Native_IsInstance(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  Target, PropVal: TValue;
  ClassNameStr, DefName: string;
begin
  if (Args.Count <> 2) or (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('isInstance(obj, "ClassName") membutuhkan tepat 2 argumen.');

  Target := TValue(Args[0]);
  ClassNameStr := TValue(Args[1]).StrVal;

  if Target.DataType <> dtObject then Exit(TValue.CreateBool(False));

  DefName := Target.ObjVal.Definition.Name;
  if DefName = ClassNameStr then 
    Exit(TValue.CreateBool(True));

  if Target.ObjVal.Members.HasVar('__is_' + ClassNameStr) then
  begin
    PropVal := Target.ObjVal.Members.GetVar('__is_' + ClassNameStr);
    try
      if Assigned(PropVal) then
        Result := TValue.CreateBool(PropVal.IsTrue)
      else
        Result := TValue.CreateBool(False);
    finally
      if Assigned(PropVal) then PropVal.Free;
    end;
  end
  else
    Result := TValue.CreateBool(False);
end;

// Pengecekan spesifik (mengembalikan Boolean)
function Native_IsArray(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('isArray() membutuhkan tepat 1 argumen');
  Result := TValue.CreateBool(TValue(Args[0]).DataType = dtArray);
end;

function Native_IsDict(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('isDict() membutuhkan tepat 1 argumen');
  Result := TValue.CreateBool(TValue(Args[0]).DataType = dtDict);
end;

//array manipulation=====
//========================
function Native_Push(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  i: Integer;
  PushArgs: TValueArray; // PERBAIKAN: Gunakan tipe yang sudah ada di unit (bukan array of TValue biasa)
begin
  if (Args.Count < 2) then raise Exception.Create('Error: "push" membutuhkan minimal 2 argumen (Array, Value...).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama "push" harus Array.');
  
  SetLength(PushArgs, Args.Count - 1);
  for i := 1 to Args.Count - 1 do
    PushArgs[i - 1] := TValue(Args[i]);
    
  Result := BuiltIn_Array_Push(TValue(Args[0]), PushArgs);
end;

// pop(array) -> Mengambil dan menghapus elemen terakhir dari array
function Native_Pop(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) then raise Exception.Create('Error: "pop" membutuhkan 1 argumen (Array).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen "pop" harus Array.');
  Result := BuiltIn_Array_Pop(TValue(Args[0]), []);
end;

// delete(array, index) -> Menghapus elemen pada index tertentu
function Native_Delete(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  Target : TValue;
  //TargetObj: TValue; 
  Idx: Integer;
  StrKey: string;
begin
  if (Args.Count <> 2) then raise Exception.Create('Error: "delete" membutuhkan 2 argumen (Koleksi, Index/Key).');
  Target := TValue(Args[0]);
  
  if Target.DataType = dtArray then 
  begin
    if TValue(Args[1]).DataType <> dtNumeric then raise Exception.Create('Error: Index array harus numerik.');
    Idx := Trunc(TValue(Args[1]).NumVal);

    Target.ArrayVal.FLock.Acquire; 
    try
      if Idx < 0 then Idx := Target.ArrayVal.Count + Idx;
      
      if (Idx >= 0) and (Idx < Target.ArrayVal.Count) then
      begin
        if Assigned(Target.ArrayVal[Idx]) then Result := Target.ArrayVal[Idx].Clone 
        else Result := TValue.CreateNull;
          
        Target.ArrayVal.Delete(Idx);
      end
      else raise Exception.Create('Error: Index array out of bounds pada "delete".');
    finally
      Target.ArrayVal.FLock.Release;
    end;
  end else 
  if Target.DataType = dtDict then
  begin
    if TValue(Args[1]).DataType <> dtString then raise Exception.Create('Error: Key dictionary harus string.');
    StrKey := TValue(Args[1]).StrVal;

    Target.DictVal.FLock.Acquire; 
    try
      // ✅ FIX P1.5: GetValueClone — aman
      Result := Target.DictVal.GetValueClone(StrKey); 
      if not (Result.DataType = dtNull) then
      begin
        Target.DictVal.Remove(StrKey); 
      end else
      begin
        Result.Free;
        raise Exception.Create('Error: Key tidak ditemukan dalam dictionary pada "delete".');
      end;
    finally
      Target.DictVal.FLock.Release;
    end;
  end
  
  else 
    raise Exception.Create('Error: Argumen pertama "delete" harus Array atau Dictionary.');
end;

function Native_Sort(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count < 1) or (Args.Count > 2) then raise Exception.Create('Error: "sort" membutuhkan 1 atau 2 argumen.');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  
  if Args.Count = 2 then Result := BuiltIn_Array_Sort(TValue(Args[0]), [TValue(Args[1])])
  else Result := BuiltIn_Array_Sort(TValue(Args[0]), []);
end;

function Native_Clear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 1 then raise Exception.Create('Error: "clear" membutuhkan 1 argumen (Array).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  Result := BuiltIn_Array_Clear(TValue(Args[0]), []);
end;

function Native_Reverse(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 1 then raise Exception.Create('Error: "reverse" membutuhkan 1 argumen (Array).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  Result := BuiltIn_Array_Reverse(TValue(Args[0]), []);
end;

function Native_Join(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count < 1) or (Args.Count > 2) then raise Exception.Create('Error: "join" membutuhkan 1-2 argumen.');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  
  if Args.Count = 2 then Result := BuiltIn_Array_Join(TValue(Args[0]), [TValue(Args[1])])
  else Result := BuiltIn_Array_Join(TValue(Args[0]), []);
end;

function Native_IndexOf(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 2 then raise Exception.Create('Error: "indexOf" membutuhkan 2 argumen (Array, Value).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  Result := BuiltIn_Array_IndexOf(TValue(Args[0]), [TValue(Args[1])]);
end;

function Native_Map(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 2 then raise Exception.Create('Error: "map" membutuhkan 2 argumen (Array, Callback).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  Result := BuiltIn_Array_Map(TValue(Args[0]), [TValue(Args[1])]);
end;

function Native_Filter(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Args.Count <> 2 then raise Exception.Create('Error: "filter" membutuhkan 2 argumen (Array, Callback).');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  Result := BuiltIn_Array_Filter(TValue(Args[0]), [TValue(Args[1])]);
end;

function Native_Reduce(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count < 2) or (Args.Count > 3) then raise Exception.Create('Error: "reduce" membutuhkan 2-3 argumen.');
  if TValue(Args[0]).DataType <> dtArray then raise Exception.Create('Error: Argumen pertama harus Array.');
  
  if Args.Count = 3 then Result := BuiltIn_Array_Reduce(TValue(Args[0]), [TValue(Args[1]), TValue(Args[2])])
  else Result := BuiltIn_Array_Reduce(TValue(Args[0]), [TValue(Args[1])]);
end;

//enumerate===============
//========================
function Native_Enumerate(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Target: TValue;
  OuterArr, InnerArr: TValueList;
  i, j, CharLen: Integer; 
  TempKeys: TStringArray;
  TempArrayRefs: array of TValue;
begin
  if Args.Count <> 1 then 
    raise EScriptRuntimeError.Create('enumerate() membutuhkan tepat 1 argumen koleksi');
    
  Target := TValue(Args[0]);
  OuterArr := TValueList.Create(True);
  SetLength(TempArrayRefs, 0); // Inisialisasi awal
  
  try
    if Target.DataType = dtArray then
    begin
      Target.ArrayVal.FLock.Acquire;
      try
        SetLength(TempArrayRefs, Target.ArrayVal.Count);
        for i := 0 to Target.ArrayVal.Count - 1 do
          TempArrayRefs[i] := Target.ArrayVal[i].Clone;
      finally
        Target.ArrayVal.FLock.Release;
      end;

      // [PERBAIKAN LOGIKA]: Memindahkan try..except ke dalam loop agar presisi
      for i := 0 to High(TempArrayRefs) do
      begin
        InnerArr := TValueList.Create(True);
        try
          InnerArr.Add(TValue.CreateNum(i));               
          InnerArr.Add(TempArrayRefs[i]);          
          
          TempArrayRefs[i] := nil; 
          
          OuterArr.Add(TValue.CreateArray(InnerArr));
        except
          InnerArr.Free;
          raise;
        end;
      end;
    end else 
    
    if Target.DataType = dtString then
    begin
      i := 1;
      while i <= Length(Target.StrVal) do
      begin
        InnerArr := TValueList.Create(True);
        try
          InnerArr.Add(TValue.CreateNum(OuterArr.Count)); 
          CharLen := GetUTF8CharLen(Target.StrVal, i);
          InnerArr.Add(TValue.CreateStr(Copy(Target.StrVal, i, CharLen)));
          Inc(i, CharLen);
          OuterArr.Add(TValue.CreateArray(InnerArr));
        except
          InnerArr.Free;
          raise;
        end;
      end;
    end else 
    
    if Target.DataType = dtDict then
    begin
      TempKeys := Target.DictVal.GetKeys;   // GetKeys sudah thread-safe
      SetLength(TempArrayRefs, Length(TempKeys));
      for i := 0 to High(TempKeys) do
        TempArrayRefs[i] := Target.DictVal.GetValueClone(TempKeys[i]);  // safe clone
    
      for i := 0 to High(TempKeys) do
      begin
        InnerArr := TValueList.Create(True);
        try
          InnerArr.Add(TValue.CreateStr(TempKeys[i]));
          InnerArr.Add(TempArrayRefs[i]);
          TempArrayRefs[i] := nil;
          OuterArr.Add(TValue.CreateArray(InnerArr));
        except
          InnerArr.Free;
          raise;
        end;
      end;
      SetLength(TempKeys, 0);
    end
    else
      raise EScriptRuntimeError.Create('Argumen enumerate() harus berupa Array, String, atau Dictionary');
      
  except
    OuterArr.Free;
    // Bersihkan elemen yatim-piatu jika iterasi utama gagal
    for j := 0 to High(TempArrayRefs) do
      if Assigned(TempArrayRefs[j]) then TempArrayRefs[j].Free;
    raise;
  end;

  SetLength(TempArrayRefs, 0);
  Result := TValue.CreateArray(OuterArr);
end;

//sha, regex==============
//========================
function Native_SHA1(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  InputStr: string;
begin
  if (Args.Count <> 1) then
    raise EScriptRuntimeError.Create('Fungsi sha1() membutuhkan tepat 1 argumen string.');
    
  if TValue(Args[0]).DataType <> dtString then
    raise EScriptRuntimeError.Create('Argumen sha1() harus berupa tipe data string.');
    
  InputStr := TValue(Args[0]).StrVal;
  
  // SHA1String memproses string, SHA1Print mengubahnya menjadi Hash Hexadecimal Text
  Result := TValue.CreateStr(LowerCase(SHA1Print(SHA1String(InputStr))));
end;

//hardware_access=========
//========================

// Membaca 1 Byte dari alamat memori fisik mentah
function Native_MemPeek(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var TargetAddress: PByte;
begin
  if not GAllowHardware then
    raise EScriptRuntimeError.Create(
      'Hardware access denied. Start with --allow-hardware to enable.');

  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtPointer) then 
    raise EScriptRuntimeError.Create('Hardware.peek(address_pointer) membutuhkan tepat 1 argumen bertipe Pointer.');
    
  TargetAddress := PByte(TValue(Args[0]).PtrVal);
  try 
    Result := TValue.CreateNum(TargetAddress^);
  except 
    on E: Exception do raise EScriptRuntimeError.Create('Hardware Error: SegFault saat membaca memori (Alamat tidak valid)!'); 
  end;
end;

// Menulis 1 Byte ke alamat memori fisik mentah (Berbahaya tapi sangat kuat)
function Native_MemPoke(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var TargetAddress: PByte; DataByte: Byte;
begin
  if not GAllowHardware then
    raise EScriptRuntimeError.Create(
      'Hardware access denied. Start with --allow-hardware to enable.');

  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtPointer) or (TValue(Args[1]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Hardware.poke(address_pointer, value_num) membutuhkan Argumen (Pointer, Numeric).');
    
  TargetAddress := PByte(TValue(Args[0]).PtrVal);
  DataByte := Byte(Trunc(TValue(Args[1]).NumVal));
  
  try 
    TargetAddress^ := DataByte; 
    Result := TValue.CreateBool(True);
  except 
    on E: Exception do raise EScriptRuntimeError.Create('Hardware Error: SegFault saat menulis memori!'); 
  end;
end;

// Mengalokasikan blok memori mentah baru yang bisa digunakan sebagai buffer DMA
function Native_MemAlloc(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var BufferSize: Integer; RawBuffer: Pointer;
begin
  if not GAllowHardware then
    raise EScriptRuntimeError.Create(
      'Hardware access denied. Start with --allow-hardware to enable.');

  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Hardware.alloc(size) membutuhkan 1 argumen numerik.');
    
  BufferSize := Trunc(TValue(Args[0]).NumVal);
  if BufferSize <= 0 then raise EScriptRuntimeError.Create('Ukuran alokasi memori tidak valid.');
  
  GetMem(RawBuffer, BufferSize);
  
  // PERBAIKAN: Trek memori DMA agar tidak bocor
  MemLock.Acquire;
  try
    if GlobalDMAPointers = nil then GlobalDMAPointers := TList.Create;
    GlobalDMAPointers.Add(RawBuffer);
  finally
    MemLock.Release;
  end;
  
  Result := TValue.CreatePtr(RawBuffer);
end;

// Membebaskan buffer DMA/Memori (Wajib dilakukan secara manual oleh script!)
function Native_MemFree(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  RawBuffer: Pointer;
  IsValidPointer: Boolean;
begin
  if not GAllowHardware then
    raise EScriptRuntimeError.Create(
      'Hardware access denied. Start with --allow-hardware to enable.');

  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtPointer) then 
    raise EScriptRuntimeError.Create('Hardware.free(address_pointer) membutuhkan 1 argumen Pointer.');
    
  RawBuffer := TValue(Args[0]).PtrVal;
  IsValidPointer := False;

  if Assigned(RawBuffer) then 
  begin 
    MemLock.Acquire;
    try
      // VALIDASI MUTLAK: Pastikan pointer benar-benar milik alokator DMA VM kita
      if Assigned(GlobalDMAPointers) and (GlobalDMAPointers.IndexOf(RawBuffer) <> -1) then 
      begin
        GlobalDMAPointers.Remove(RawBuffer);
        IsValidPointer := True; 
      end;
    finally
      MemLock.Release;
    end;

    // HANYA lepaskan memori jika validasi sukses
    if IsValidPointer then
    begin
      try
        FreeMem(RawBuffer); 
        Result := TValue.CreateBool(True);
      except
        on E: Exception do 
          raise EScriptRuntimeError.Create('Hardware Error: Access Violation saat FreeMem! ' + E.Message);
      end;
    end
    else
    begin
      // MENCEGAH HOST CRASH AKIBAT EXPLOIT DOUBLE-FREE / INVALID POINTER
      raise EScriptRuntimeError.Create('Hardware Security Halt: Pointer memori tidak valid atau sudah dibebaskan!');
    end;
  end else Result := TValue.CreateBool(False);
end;

function Native_SysGCStep(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  // 1. Jalankan pembersihan cicilan memori Zombie
  ProcessGCZombies();
  
  // 2. Eksekusi Major GC secara PAKSA tanpa peduli jumlah objek, 
  // karena fungsi ini memang dipanggil secara eksplisit oleh programmer skrip.
  RunGarbageCollection(CallEnv, True); 
  
  Result := TValue.CreateNull;
end;

function ExtractStringArgs(Arr: TValue): TStringArray;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, 0);
  if not Assigned(Arr) then Exit;
  if Arr.DataType <> dtArray then Exit;
  
  Arr.ArrayVal.FLock.Acquire;
  try
    SetLength(Result, Arr.ArrayVal.Count);
    for i := 0 to Arr.ArrayVal.Count - 1 do
    begin
      if Assigned(Arr.ArrayVal[i]) and (Arr.ArrayVal[i].DataType = dtString) then
        Result[i] := Arr.ArrayVal[i].StrVal
      else
        Result[i] := '';
    end;
  finally
    Arr.ArrayVal.FLock.Release;
  end;
end;

//pascak_http===============
// Semua fungsi menerima integer handle dari script, dan menggunakan
// pascak_net.pas untuk I/O. Error di-translasi ke errMSG.callerror.
// ====================================================================


// Helper: string → RawByteString tanpa codepage conversion
function StrToRaw(const S: string): RawByteString; inline;
begin
  SetLength(Result, Length(S));
  if Length(S) > 0 then Move(S[1], Result[1], Length(S));
end;

function RawToStr(const B: RawByteString): string; inline;
begin
  SetLength(Result, Length(B));
  if Length(B) > 0 then Move(B[1], Result[1], Length(B));
end;

// Build req dict dari parsed THTTPRequest
function BuildRequestDict(const Req: THTTPRequest): TValue;
var
  D: TDictValue;
  H: TDictValue;
  i: Integer;
begin
  D := TDictValue.Create;
  H := TDictValue.Create;
  
  for i := 0 to Req.HeaderNames.Count - 1 do
    H.SetValue(Req.HeaderNames[i], TValue.CreateStr(Req.HeaderValues[i]));
  
  D.SetValue('method', TValue.CreateStr(Req.Method));
  D.SetValue('path', TValue.CreateStr(Req.Path));
  D.SetValue('query', TValue.CreateStr(Req.QueryString));
  D.SetValue('version', TValue.CreateStr(Req.Version));
  D.SetValue('headers', TValue.CreateDict(H));
  D.SetValue('body', TValue.CreateStr(RawToStr(Req.Body)));
  
  Result := TValue.CreateDict(D);
end;

// Terapkan res dict ke THTTPResponse
procedure ApplyResponseDict(var Resp: THTTPResponse; ResDict: TValue);
var
  Status, HeadersDict, Body: TValue;
  Keys: TStringArray;
  HV: TValue;
  i: Integer;
begin
  if (not Assigned(ResDict)) or (ResDict.DataType <> dtDict) then Exit;
  
  // ✅ FIX: GetValueClone — hindari double-free
  Status := ResDict.DictVal.GetValueClone('status');
  if Assigned(Status) then
  begin
    if Status.DataType = dtNumeric then
    begin
      Resp.Status := Trunc(Status.NumVal);
      Resp.StatusText := HTTPStatusText(Resp.Status);
    end;
    Status.Free;
  end;
  
  HeadersDict := ResDict.DictVal.GetValueClone('headers');
  if Assigned(HeadersDict) and (HeadersDict.DataType = dtDict) then
  begin
    Keys := HeadersDict.DictVal.GetKeys;
    for i := 0 to High(Keys) do
    begin
      HV := HeadersDict.DictVal.GetValueClone(Keys[i]);
      if Assigned(HV) and (HV.DataType = dtString) then
        Resp.SetHeader(Keys[i], HV.StrVal);
      HV.Free;
    end;
  end;
  if Assigned(HeadersDict) then HeadersDict.Free;
  
  Body := ResDict.DictVal.GetValueClone('body');
  if Assigned(Body) then
  begin
    if Body.DataType = dtString then
      Resp.Body := StrToRaw(Body.StrVal);
    Body.Free;
  end;
  
  { v1.11.9: 304 Not Modified must not have Content-Type (RFC 7232 §4.1) }
  if (Resp.Status <> 304) and (Resp.GetHeader('Content-Type') = '') then
    Resp.SetHeader('Content-Type', 'text/plain; charset=utf-8');
end;


//WebSocket Native Bindings===========================================
//==================================================================== 

{ A.1b — Decode chunked transfer encoding (RFC 7230 §4.1)
  Input: full response buffer, Offset = posisi byte pertama setelah headers
  Output: Decoded = body yang sudah di-decode (tanpa chunk metadata)
  Return: True kalau terminator '0\r\n' ketemu (complete), False kalau incomplete/invalid }
function DecodeChunkedBody(const Data: RawByteString; Offset: Integer;
  out Decoded: RawByteString): Boolean;
var
  Pos, LineEnd, DataStart, DataEnd, i: Integer;
  SizeHex: string;
  ChunkSize: Int64;
  c: Char;
begin
  Result := False;
  Decoded := '';
  if (Offset < 1) or (Offset > Length(Data)) then Exit;

  Pos := Offset;
  while Pos <= Length(Data) do
  begin
    // Cari akhir baris chunk-size
    LineEnd := Pos;
    while (LineEnd <= Length(Data)) and (Data[LineEnd] <> #10) do
      Inc(LineEnd);
    if LineEnd > Length(Data) then Exit;   // incomplete

    // Extract hex size (skip extension setelah ';')
    SizeHex := '';
    i := Pos;
    while (i < LineEnd) and (Data[i] <> ';') and (Data[i] <> #13) do
    begin
      SizeHex := SizeHex + Data[i];
      Inc(i);
    end;

    // Parse hex
    ChunkSize := 0;
    for i := 1 to Length(SizeHex) do
    begin
      c := SizeHex[i];
      if (c >= '0') and (c <= '9') then
        ChunkSize := ChunkSize * 16 + (Ord(c) - Ord('0'))
      else if (c >= 'a') and (c <= 'f') then
        ChunkSize := ChunkSize * 16 + (Ord(c) - Ord('a') + 10)
      else if (c >= 'A') and (c <= 'F') then
        ChunkSize := ChunkSize * 16 + (Ord(c) - Ord('A') + 10)
      else
        Exit;   // invalid hex
    end;

    // Advance past CRLF
    Pos := LineEnd + 1;

    // Chunk size 0 = end
    if ChunkSize = 0 then
    begin
      Result := True;
      Exit;
    end;

    // Read chunk data
    DataStart := Pos;
    DataEnd := DataStart + ChunkSize - 1;
    if DataEnd > Length(Data) then Exit;   // incomplete

    Decoded := Decoded + Copy(Data, DataStart, ChunkSize);
    Pos := DataEnd + 1;

    // Skip CRLF after data
    if (Pos <= Length(Data)) and (Data[Pos] = #13) then Inc(Pos);
    if (Pos <= Length(Data)) and (Data[Pos] = #10) then Inc(Pos);
  end;
end;

// menghindari dependency ke fungsi internal pascak_http.pas.
function LocalFindCRLFCRLF(const S: RawByteString): Integer;
var 
  P: Integer;
begin
  Result := -1;
  P := 1;
  while P <= Length(S) - 3 do
  begin
    if (S[P] = #13) and (S[P+1] = #10) and 
       (S[P+2] = #13) and (S[P+3] = #10) then
      Exit(P);
    Inc(P);
  end;
end;

//filesystem Native Wrappers===========================================
// ====================================================================

// Helper: TStringList → TValue array of strings
function StringListToArray(const L: TStringList): TValue;
var
  Arr: TValueList;
  i: Integer;
begin
  Arr := TValueList.Create(True);
  try
    for i := 0 to L.Count - 1 do
      Arr.Add(TValue.CreateStr(L[i]));
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

// fs.glob(baseDir, pattern) → array of relative paths
function Native_FS_Glob(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  BaseDir, Pattern, SafePath: string;
  Results: TStringList;
begin
  if (Args.Count <> 2) or 
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'fs.glob(baseDir, pattern) butuh 2 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateArray(TValueList.Create(True)));
  end;
  
  BaseDir := TValue(Args[0]).StrVal;
  Pattern := TValue(Args[1]).StrVal;
  
  SafePath := GetSafeSandboxedPath(BaseDir);
  
  Results := TStringList.Create;
  try
    if not FSGlob(SafePath, Pattern, Results) then
    begin
      errMSG.callerror(144, 'fs.glob: direktori tidak valid atau tidak ada — ' + SafePath,
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateArray(TValueList.Create(True)));
    end;
    Result := StringListToArray(Results);
  finally
    Results.Free;
  end;
end;

// fs.walkDir(path, [maxDepth]) → array of relative paths
function Native_FS_WalkDir(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  MaxDepth: Integer;
  Results: TStringList;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'fs.walkDir(path, [maxDepth])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateArray(TValueList.Create(True)));
  end;
  
  Path := TValue(Args[0]).StrVal;
  MaxDepth := 0;
  if Args.Count = 2 then
  begin
    if TValue(Args[1]).DataType = dtNumeric then
      MaxDepth := Trunc(TValue(Args[1]).NumVal);
  end;
  
  SafePath := GetSafeSandboxedPath(Path);
  
  Results := TStringList.Create;
  try
    if not FSWalkDir(SafePath, MaxDepth, Results) then
    begin
      errMSG.callerror(144, 'fs.walkDir: direktori tidak valid — ' + SafePath,
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateArray(TValueList.Create(True)));
    end;
    Result := StringListToArray(Results);
  finally
    Results.Free;
  end;
end;

// fs.stat(path) → dict atau null
function Native_FS_Stat(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  Info: TFSInfo;
  D: TDictValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'fs.stat(path) butuh 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  Path := TValue(Args[0]).StrVal;
  SafePath := GetSafeSandboxedPath(Path);
  
  if not FSStat(SafePath, Info) then
    Exit(TValue.CreateNull);
  
  D := TDictValue.Create;
  try
    D.SetValue('size', TValue.CreateNum(Info.Size));
    D.SetValue('mtime', TValue.CreateNum(Info.MTime));
    D.SetValue('isDir', TValue.CreateBool(Info.IsDir));
    D.SetValue('isFile', TValue.CreateBool(Info.IsFile));
    D.SetValue('permissions', TValue.CreateNum(Info.Permissions));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

// fs.copy(src, dst, [recursive]) → bool
function Native_FS_Copy(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Src, Dst, SafeSrc, SafeDst: string;
  Recursive: Boolean;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'fs.copy(src, dst, [recursive])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  Src := TValue(Args[0]).StrVal;
  Dst := TValue(Args[1]).StrVal;
  Recursive := False;
  if Args.Count = 3 then
    Recursive := TValue(Args[2]).IsTrue;
  
  SafeSrc := GetSafeSandboxedPath(Src);
  SafeDst := GetSafeSandboxedPath(Dst);
  
  Result := TValue.CreateBool(FSCopy(SafeSrc, SafeDst, Recursive));
end;

// fs.move(src, dst) → bool
function Native_FS_Move(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Src, Dst, SafeSrc, SafeDst: string;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'fs.move(src, dst)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  Src := TValue(Args[0]).StrVal;
  Dst := TValue(Args[1]).StrVal;
  
  SafeSrc := GetSafeSandboxedPath(Src);
  SafeDst := GetSafeSandboxedPath(Dst);
  
  Result := TValue.CreateBool(FSMove(SafeSrc, SafeDst));
end;

// fs.chmod(path, mode) → bool
function Native_FS_Chmod(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  Mode: Integer;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(140, 'fs.chmod(path, mode)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  Path := TValue(Args[0]).StrVal;
  Mode := Trunc(TValue(Args[1]).NumVal);
  
  SafePath := GetSafeSandboxedPath(Path);
  
  Result := TValue.CreateBool(FSChmod(SafePath, Mode));
end;

// fs.tempFile([prefix]) → string path
function Native_FS_TempFile(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Prefix, TmpPath, BaseDir: string;
begin
  Prefix := '';
  if (Args.Count >= 1) and (TValue(Args[0]).DataType = dtString) then
    Prefix := TValue(Args[0]).StrVal;

  // ✅ Base dir = script dir (threadvar FileName), fallback cwd
  if FileName <> '' then
    BaseDir := IncludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(FileName)))
  else
    BaseDir := IncludeTrailingPathDelimiter(GetCurrentDir);

  if FSTempFile(BaseDir, Prefix, TmpPath) then
    Result := TValue.CreateStr(TmpPath)
  else
  begin
    errMSG.callerror(144, 'fs.tempFile: gagal membuat file', errMSG.xrow, errMSG.xcol);
    Result := TValue.CreateStr('');
  end;
end;

// fs.rmDir(path, [recursive]) → bool
function Native_FS_RmDir(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  Recursive: Boolean;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'fs.rmDir(path, [recursive])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Path := TValue(Args[0]).StrVal;
  Recursive := False;
  if Args.Count = 2 then
    Recursive := TValue(Args[1]).IsTrue;

  SafePath := GetSafeSandboxedPath(Path);
  Result := TValue.CreateBool(FSRemove(SafePath, Recursive));
end;


//DLL/FFI Native Wrappers=============================================
//====================================================================

function ExecuteNativeTypeMethod(TargetObj: TValue; const MethodName: string; 
  const Args: array of TValue): TValue;
var
  Idx: Integer;
  // ✅ F-1: locals untuk DLL dispatch
  FakeArgs: TObjectList;
  LibTmp: TValue;
  // B.1.4c: event-mode dispatch
  WSIdStr, NBSIdVal: TValue;
begin
  Result := nil;

  case TargetObj.DataType of
    dtArray:
      begin
        Idx := ArrayMethodsRegistry.IndexOf(MethodName);
        if Idx >= 0 then Exit(ArrayMethodsRegistry.Data[Idx](TargetObj, Args))
        else errMSG.callerror(62, 'ExecuteNativeTypeMethod;' + MethodName, errMSG.xrow, errMSG.xcol);
      end;
    dtString:
      begin
        Idx := StringMethodsRegistry.IndexOf(MethodName);
        if Idx >= 0 then Exit(StringMethodsRegistry.Data[Idx](TargetObj, Args))
        else errMSG.callerror(63, 'ExecuteNativeTypeMethod;' + MethodName, errMSG.xrow, errMSG.xcol);
      end;
    dtDict:
      begin
        // B.1.4c: event-mode connection (Int64 ID)
        if TargetObj.DictVal.HasKey('__nbs_id') then
        begin
          NBSIdVal := TargetObj.DictVal.GetValueClone('__nbs_id');
          try
            if Assigned(NBSIdVal) and (NBSIdVal.DataType = dtNumeric) then
            begin
              Result := DispatchNBSConnMethod(
                Int64(Trunc(NBSIdVal.NumVal)), MethodName, Args);
              Exit;
            end;
          finally
            if Assigned(NBSIdVal) then NBSIdVal.Free;
          end;
        end;
        
        // ✅ Phase A: dispatch WebSocket connection method (thread mode)
        if TargetObj.DictVal.HasKey('__ws_id') then
        begin
          // Only route WS-specific methods; fall through for dict methods
          if (MethodName = 'send') or (MethodName = 'sendBytes') or
             (MethodName = 'close') or (MethodName = 'isOpen') or
             (MethodName = 'attempts') or (MethodName = 'protocol') or
             (MethodName = 'id') or                                      
             (MethodName = 'state') then
          begin  
            WSIdStr := TargetObj.DictVal.GetValueClone('__ws_id');
            try
              if Assigned(WSIdStr) and (WSIdStr.DataType = dtString) then
              begin
                Result := DispatchWSConnMethod(WSIdStr.StrVal, MethodName, Args);
                Exit;
              end;
            finally
              if Assigned(WSIdStr) then WSIdStr.Free;
            end;
          end;
          // Fall through to DictMethodsRegistry (hasKey, keys, get, etc.)
        end;
        
        // existing:
        Idx := DictMethodsRegistry.IndexOf(MethodName);
        if Idx >= 0 then Exit(DictMethodsRegistry.Data[Idx](TargetObj, Args))
        else errMSG.callerror(66, 'ExecuteNativeTypeMethod;' + MethodName, errMSG.xrow, errMSG.xcol);
      end;

    // ✅ F-1: DLL handle methods
    dtDLLHandle:
      begin
        // ─── isValid() ───
        if MethodName = 'isValid' then
        begin
          if Length(Args) <> 0 then
            errMSG.callerror(144, 'lib.isValid() tidak menerima argumen',
                             errMSG.xrow, errMSG.xcol);
          Exit(TValue.CreateBool(Assigned(TargetObj.DLLVal) and 
                                 (TargetObj.DLLVal.Handle <> NilHandle)));
        end;

        // ─── path() ───
        if MethodName = 'path' then
        begin
          if Length(Args) <> 0 then
            errMSG.callerror(144, 'lib.path() tidak menerima argumen',
                             errMSG.xrow, errMSG.xcol);
          if Assigned(TargetObj.DLLVal) then
            Exit(TValue.CreateStr(TargetObj.DLLVal.Path))
          else
            Exit(TValue.CreateStr(''));
        end;

        // ─── close() — delegate ke fungsi bebas supaya satu jalur ───
        if MethodName = 'close' then
        begin
          if Length(Args) <> 0 then
            errMSG.callerror(144, 'lib.close() tidak menerima argumen',
                             errMSG.xrow, errMSG.xcol);
        
          FakeArgs := TObjectList.Create(False);
          LibTmp := TargetObj.Clone;
          try
            FakeArgs.Add(LibTmp);
            Result := Native_DLL_Close(FakeArgs, nil);
          finally
            LibTmp.Free;
            FakeArgs.Free;
          end;
          Exit;
        end;

        // ─── func(name, sig) — delegate ke Native_DLL_Func ───
        if MethodName = 'func' then
        begin
          if (Length(Args) < 2) or (Length(Args) > 3) then
            errMSG.callerror(140, 'lib.func(name, sig [, structTypes]) butuh 2 atau 3 argumen',
                             errMSG.xrow, errMSG.xcol);
        
          FakeArgs := TObjectList.Create(False);
          LibTmp := TargetObj.Clone;
          try
            FakeArgs.Add(LibTmp);
            FakeArgs.Add(Args[0]);
            FakeArgs.Add(Args[1]);
            if Length(Args) = 3 then
              FakeArgs.Add(Args[2]);    // structTypes
            Result := Native_DLL_Func(FakeArgs, nil);
          finally
            LibTmp.Free;
            FakeArgs.Free;
          end;
          Exit;
        end;

        // ─── symbol(name) — delegate ke Native_DLL_Symbol ───
        if MethodName = 'symbol' then
        begin
          if Length(Args) <> 1 then
            errMSG.callerror(140, 'lib.symbol(name) butuh 1 argumen',
                             errMSG.xrow, errMSG.xcol);

          FakeArgs := TObjectList.Create(False);
          LibTmp := TargetObj.Clone;
          try
            FakeArgs.Add(LibTmp);
            FakeArgs.Add(Args[0]);
            Result := Native_DLL_Symbol(FakeArgs, nil);
          finally
            LibTmp.Free;
            FakeArgs.Free;
          end;
          Exit;
        end;

        errMSG.callerror(144, 'DLL: method tidak dikenal — ' + MethodName,
                         errMSG.xrow, errMSG.xcol);
      end;
  end;

  if Result = nil then 
    Result := TValue.CreateNull; 
end;


// TLS Native Wrappers=================================================
// ====================================================================

procedure EnsureTLSInit;
begin
  // ✅ Fast path
  if Assigned(GTLSContextLock) then Exit;
  
  if not Assigned(GTLSInitLockGuard) then
    GTLSInitLockGuard := TCriticalSection.Create;
  
  GTLSInitLockGuard.Acquire;
  try
    if not Assigned(GTLSContextLock) then
      GTLSContextLock := TCriticalSection.Create;
  finally
    GTLSInitLockGuard.Release;
  end;
end;

// Ambil atau buat shared TLS context (trust sistem CA).
function GetSharedTLSContext(VerifyPeer: Boolean): TTLSContext;
begin
  EnsureTLSInit;
  GTLSContextLock.Acquire;
  try
    if VerifyPeer then
    begin
      if (not Assigned(GSharedTLSContextVerify))
         or (GSharedTLSContextVerify.CtxPtr = nil) then
      begin
        if Assigned(GSharedTLSContextVerify) then
        begin
          GSharedTLSContextVerify.Release;
          GSharedTLSContextVerify := nil;
        end;
        GSharedTLSContextVerify := TTLSContext.Create(True);
      end;
      Result := GSharedTLSContextVerify;
    end
    else
    begin
      if (not Assigned(GSharedTLSContextNoVerify))
         or (GSharedTLSContextNoVerify.CtxPtr = nil) then
      begin
        if Assigned(GSharedTLSContextNoVerify) then
        begin
          GSharedTLSContextNoVerify.Release;
          GSharedTLSContextNoVerify := nil;
        end;
        GSharedTLSContextNoVerify := TTLSContext.Create(False);
      end;
      Result := GSharedTLSContextNoVerify;
    end;
    if Assigned(Result) then Result.Retain;
  finally
    GTLSContextLock.Release;
  end;
end;

procedure ReleaseSharedTLSContext;
begin
  if not Assigned(GTLSContextLock) then Exit;
  GTLSContextLock.Acquire;
  try
    if Assigned(GSharedTLSContextVerify) then
    begin
      GSharedTLSContextVerify.Release;
      GSharedTLSContextVerify := nil;
    end;
    if Assigned(GSharedTLSContextNoVerify) then
    begin
      GSharedTLSContextNoVerify.Release;
      GSharedTLSContextNoVerify := nil;
    end;
  finally
    GTLSContextLock.Release;
  end;
end;

// tls.init() → bool
function Native_TLS_Init(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateBool(TLSInit);
end;

// tls.shutdown() → void
function Native_TLS_Shutdown(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  ReleaseSharedTLSContext;
  TLSShutdown;
  Result := TValue.CreateNull;
end;

// tls.version() → string
function Native_TLS_Version(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateStr(TLSVersion);
end;

// tls.isLoaded() → bool
function Native_TLS_IsLoaded(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateBool(TLSIsLoaded);
end;

// DLL loader==========================================================
// ====================================================================







//yield====================
//=========================
function IsValidVM(Ptr: Pointer): Boolean;
var 
  i: Integer;
begin
  Result := False;
  if not Assigned(GCRootLock) then Exit;
  GCRootLock.Acquire;
  try
    if Assigned(ActiveVMs) then
      for i := 0 to ActiveVMs.Count - 1 do
        if ActiveVMs[i] = Ptr then Exit(True);
  finally 
    GCRootLock.Release; 
  end;
end;

function Native_CoroutineFree(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  CoVM: TVM;
  PtrVal: Pointer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtPointer) then
    raise EScriptRuntimeError.Create('coroutine_free() membutuhkan tepat 1 argumen berupa objek coroutine (pointer)!');
  
  PtrVal := TValue(Args[0]).PtrVal; 
  
  if IsValidVM(PtrVal) then
  begin
    CoVM := TVM(PtrVal); 
    
    // Matikan state agar Host Application tahu ini sudah tidak valid
    CoVM.FState := vmDead;
    
    // Panggil Free murni. TObject.Free akan memanggil TVM.Destroy 
    // yang SECARA OTOMATIS membersihkan seluruh Stack dan Closure Environment.
    CoVM.Free; 
    
    Result := TValue.CreateBool(True);
  end
  else
    Result := TValue.CreateBool(False);
end;

function Native_CoroutineCreate(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TargetFunc: TValue;
  CoVM: TVM;
begin Result := nil;
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtFunction) then
  begin
    Result := nil;
    raise EScriptRuntimeError.Create('coroutine.create() membutuhkan tepat 1 argumen fungsi!');
  end;

  TargetFunc := TValue(Args[0]);
  
  // Instansiasi Mesin VM Terpisah Khusus untuk Coroutine ini
  CoVM := TVM.Create(CallEnv.GetGlobal);
  
  // SETUP FRAME MANUAL (Tanpa memanggil CoVM.Run)
  // Ini memposisikan Instruction Pointer (IP) di angka 0, siap dieksekusi saat resume() pertama kali dipanggil
  CoVM.FTop := 0;
  CoVM.FFrameCount := 1;
  
  // PERBAIKAN LOGIKA (DANGLING POINTER): Gunakan Clone() untuk mempertahankan ownership
  // dari Argumen, mencegah memory corrupt jika object Args dihapus oleh Caller
  CoVM.FFrames[0].FuncValue := TargetFunc.Clone;
  
  // : Gunakan .Chunk, bukan .CompiledChunk
  CoVM.FFrames[0].Chunk := TargetFunc.FuncVal.Chunk;
  CoVM.FFrames[0].IP := 0;
  CoVM.FFrames[0].BaseSlot := 0;
  
  // <-- PERBAIKAN LOGIKA: Prioritaskan ClosureEnv agar lexical scoping dari outer function tetap hidup
  if Assigned(TargetFunc.ClosureEnv) then
    CoVM.FFrames[0].Env := TargetFunc.ClosureEnv
  else
    CoVM.FFrames[0].Env := CallEnv.GetGlobal;
    
  CoVM.FFrames[0].Env.Retain;
  
  // Set state awal bahwa coroutine ini siap dijalankan
  CoVM.FState := vmReady; 
  
  // Bungkus pointer memory ke dalam TValue agar bisa dikontrol oleh script
  Result := TValue.CreatePtr(Pointer(CoVM)); 
end;

function Native_CoroutineResume(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  CoVM: TVM;
  PtrVal: Pointer;
  ArgToYield: TValue;
begin
  Result := nil;
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtPointer) then
    raise EScriptRuntimeError.Create('resume() membutuhkan argumen pertama berupa objek coroutine!');
  
  PtrVal := TValue(Args[0]).PtrVal; 
  if not IsValidVM(PtrVal) then
    raise EScriptRuntimeError.Create('Coroutine Error: Coroutine sudah mati atau dihapus dari memori.');
    
  CoVM := TVM(PtrVal); 

  ArgToYield := nil;
  if (Args.Count > 1) and Assigned(Args[1]) then
    ArgToYield := TValue(Args[1]).Clone
  else
    ArgToYield := TValue.CreateNull; 

  // PERBAIKAN LOGIKA: Bungkus Resume dalam try..finally agar ArgToYield pasti di-Free oleh pemanggil
  try
    Result := CoVM.Resume(ArgToYield);
  finally
    ArgToYield.Free;
  end;
end;

function Native_Eval(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  CodeStr: string;
  SubLex: TLexer; SubPars: TParser; SubRoot: TBlockNode;
  SubComp: TCompiler; SubVM: TVM; RawRes: TValue;
begin 
  Result := nil; // KOREKSI: Jangan alokasikan obyek dulu. Cukup nil.
  
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('Fatal Error: fungsi eval() membutuhkan tepat 1 argumen bertipe string.');

  CodeStr := TValue(Args[0]).StrVal;

  // [PERBAIKAN]: Inisialisasi nil sebelum try agar aman dibersihkan
  SubLex  := nil;
  SubPars := nil;
  SubRoot := nil;
  SubComp := nil;
  SubVM := nil;
  try
    SubLex  := TLexer.Create(CodeStr);
    SubPars := TParser.Create(SubLex);
    SubRoot := SubPars.ParseMainProgram; 
    if SubRoot <> nil then
    begin
      try 
        SubComp := TCompiler.Create;
        SubVM := TVM.Create(CallEnv.GetGlobal);
        try
          SubComp.Compile(SubRoot, True);
          SubComp.Chunk.OptimizeBytecode;
          
          RawRes := SubVM.Run(SubComp.Chunk);
          
          if Assigned(RawRes) then
            Result := RawRes; // Transfer ownership secara langsung (tanpa alokasi ganda)
            
        finally
          SubVM.Free;
          SubComp.Free;
        end;
      finally
        SubRoot.Free;
      end;
    end;
  finally
    // TObject.Free pada FPC otomatis mengabaikan pemanggilan jika object bernilai nil
    if Assigned(SubPars) then SubPars.Free;
    if Assigned(SubLex) then SubLex.Free;
  end;
  
  // Fallback pengaman absolut jika eksekusi gagal/kosong
  if Result = nil then Result := TValue.CreateNull;
end;

function EnsureTestContext: TTestContext;
begin
  if not Assigned(GTestContext) then
    GTestContext := TTestContext.Create;
  Result := GTestContext;
end;

procedure FormatAssertionError(const ATestName, AMessage: string);
begin
  IOLock.Acquire;
  try
    Writeln('  ✗ FAIL: ', ATestName);
    if AMessage <> '' then
      Writeln('    ', AMessage);
  finally
    IOLock.Release;
  end;
end;

procedure FormatAssertionPass(const ATestName: string);
begin
  // Silent pass untuk menghindari noise. Bisa diaktifkan dengan flag.
  {$IFDEF VERBOSE_TESTS}
  IOLock.Acquire;
  try
    Writeln('  ✓ PASS: ', ATestName);
  finally
    IOLock.Release;
  end;
  {$ENDIF}
end;

// Jembatan untuk mengirim pesan DARI Worker KE Main Thread
function WorkerNative_PostToMain(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  MsgJSON: string;
  CurrentWorker: TWorkerThread;
  JData: TJSONData; // <-- TAMBAHAN
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('postToMain() butuh 1 argumen string/json.');
  
  if TValue(Args[0]).DataType = dtString then
    MsgJSON := TValue(Args[0]).StrVal
  else
  begin
    JData := ConvertTValueToJSON(TValue(Args[0]));
    try
      // PERBAIKAN LOGIKA (RAWAN ACCESS VIOLATION): JData bisa bernilai nil 
      // jika konversi tipe tidak didukung. Harus divalidasi dengan Assigned.
      if Assigned(JData) then
        MsgJSON := JData.AsJSON
      else
        MsgJSON := '{}'; // Fallback JSON kosong jika gagal
    finally
      // PERBAIKAN LOGIKA: Aman dilepas hanya jika JData berhasil diinstansiasi
      if Assigned(JData) then JData.Free; 
    end;
  end;

  CurrentWorker := TWorkerThread(TThread.CurrentThread);
  CurrentWorker.FOutbox.PushMessage(MsgJSON);
  
  Result := TValue.CreateBool(True);
end;

// Jembatan untuk mengambil pesan dari Inbox Worker (Non-blocking)
function WorkerNative_GetMessage(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  MsgJSON: string;
  CurrentWorker: TWorkerThread;
  JData: TJSONData;
begin
  CurrentWorker := TWorkerThread(TThread.CurrentThread);
  
  if CurrentWorker.FInbox.PopMessage(MsgJSON) then
  begin
    JData := nil;
    try
      JData := GetJSON(MsgJSON); // Hanya tangkap error parsing JSON Text
    except
      JData := nil;
    end;
    
    if Assigned(JData) then
    begin
      // Exception akibat over-limit memori TValue sekarang bebas menembus keluar 
      try 
        Result := ConvertJSONToTValue(JData, 0); 
      finally 
        JData.Free; 
      end;
    end
    else
      Result := TValue.CreateStr(MsgJSON); // Fallback ke teks murni
  end
  else
    Result := TValue.CreateNull;
end;

function Native_WorkerCreate(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ScriptPath, ScriptText: string;
  Worker: TWorkerThread;
  Ctx: TEngineContext;   // ✨ FIX: deklarasi Ctx
begin
  if Args.Count <> 1 then 
    raise EScriptRuntimeError.Create('Worker(scriptPath) butuh 1 argumen path string.');
  
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
    raise EScriptRuntimeError.Create('Engine context tidak tersedia');
  
  ScriptPath := GetSafeSandboxedPath(TValue(Args[0]).StrVal);
  ScriptText := LoadScriptFromFile(ScriptPath);
  
  if ScriptText = '' then 
    raise EScriptRuntimeError.Create('Gagal memuat script untuk Worker: ' + ScriptPath);

  // ✨ PHASE 7: Pass context ke worker
  Worker := TWorkerThread.Create(ScriptText, Ctx);
  try
    Result := TValue.CreateStr(Worker.WorkerID);
    Worker.Start; 
  except
    Worker.Free;
    raise;
  end;
end;

function Native_WorkerPostMessage(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  WorkerID, Payload: string;
  Worker: TWorkerThread;
  JData: TJSONData;
  Idx: Integer;
  Ctx: TEngineContext;   // ✨ FIX: deklarasi Ctx
begin
  if Args.Count <> 2 then 
    raise EScriptRuntimeError.Create('workerPost(workerID, payload) butuh 2 argumen.');
  
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
    raise EScriptRuntimeError.Create('Engine context tidak tersedia');
  
  WorkerID := TValue(Args[0]).StrVal;
  
  // Build payload JSON
  if TValue(Args[1]).DataType = dtString then
  begin
    Payload := TValue(Args[1]).StrVal;
  end else
  begin
    JData := ConvertTValueToJSON(TValue(Args[1]));
    try
      if Assigned(JData) then
        Payload := JData.AsJSON
      else
        Payload := '{}';
    finally
      if Assigned(JData) then JData.Free;
    end;
  end;

  WorkerRegistryLock.Acquire;
  try
    if Assigned(Ctx.Workers) then   // ✨ PHASE 7
    begin
      Idx := Ctx.Workers.IndexOf(WorkerID);
      if Idx <> -1 then
      begin
        Worker := Ctx.Workers.Data[Idx]; 
        Worker.PostToWorker(Payload);
        Exit(TValue.CreateBool(True));
      end;
    end;
    Result := TValue.CreateBool(False);
  finally
    WorkerRegistryLock.Release;
  end;
end;

function Native_WorkerGetMessage(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  WorkerID, MsgStr: string;
  Worker: TWorkerThread;
  JData: TJSONData;
  HasMessage: Boolean;
  Idx: Integer;
  Ctx: TEngineContext;   // ✨ FIX: deklarasi Ctx
begin
  if Args.Count <> 1 then 
    raise EScriptRuntimeError.Create('workerGet(workerID) butuh 1 argumen.');
  
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
    raise EScriptRuntimeError.Create('Engine context tidak tersedia');
  
  WorkerID := TValue(Args[0]).StrVal;
  HasMessage := False;
  Worker := nil;
  
  WorkerRegistryLock.Acquire;
  try
    if Assigned(Ctx.Workers) then
    begin
      Idx := Ctx.Workers.IndexOf(WorkerID);
      if Idx <> -1 then
      begin
        Worker := Ctx.Workers.Data[Idx];
        HasMessage := Worker.ReceiveFromWorker(MsgStr);
      end;
    end;
  finally
    WorkerRegistryLock.Release;
  end;

  if HasMessage then
  begin
    JData := nil;
    try
      try
        JData := GetJSON(MsgStr);
      except
        JData := nil;
      end;
      
      if Assigned(JData) then
      begin
        try 
          Result := ConvertJSONToTValue(JData, 0); 
        finally 
          JData.Free; 
        end;
      end
      else
        Result := TValue.CreateStr(MsgStr);
    except
      // Fallback jika ConvertJSONToTValue throw
      Result := TValue.CreateStr(MsgStr);
    end;
  end
  else
    Result := TValue.CreateNull;
end;

{ ====================================================================
  FFI Stub Implementations
  ==================================================================== }

function Native_HeapProfileEnable(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  // ✨ FIX: Ambil context dari CallEnv
  Ctx := GetContextFromEnv(CallEnv);
  
  if Assigned(Ctx) and Assigned(Ctx.AllocTracker) then
    Ctx.AllocTracker.Enable
  else
    raise EScriptRuntimeError.Create('Allocation tracker tidak tersedia di engine context');
  
  Result := TValue.CreateNull;
end;

function Native_HeapProfileReport(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  // ✨ FIX: Ambil context dari CallEnv
  Ctx := GetContextFromEnv(CallEnv);
  
  if Assigned(Ctx) and Assigned(Ctx.AllocTracker) then
    Result := TValue.CreateStr(Ctx.AllocTracker.GetReport)
  else
    Result := TValue.CreateStr('');
end;

{ v1.11.8: no-op SIGPIPE handler — send() returns EPIPE, not exit 141 }
procedure HandleSigPipeIgnoreCdecl(sig: cint); cdecl;
begin
end;

//A.8 — Request ID Tracking══════════════════════════════════════
//═══════════════════════════════════════════════════════════════ }

function GenerateRequestID: string;
var
  RandBytes: RawByteString;
  RandHex: string;
  Counter: LongInt;
begin
  RandBytes := SecureRandomBytes(4);
  RandHex := BytesToHex(RandBytes);
  Counter := InterlockedIncrement(GHTTPTraceCounter);
  Result := GHTTPTracePrefix + RandHex +
            '-' + IntToHex(Counter, 6);
end;

function Native_HTTP_PoolStats(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var D: TDictValue;
begin
  D := TDictValue.Create;
  try
    D.SetValue('hits', TValue.CreateNum(GHTTPPoolHits));
    D.SetValue('misses', TValue.CreateNum(GHTTPPoolMisses));
    D.SetValue('maxPerHost', TValue.CreateNum(GHTTPPoolMaxPerHost));
    D.SetValue('idleMs', TValue.CreateNum(GHTTPPoolIdleMs));
    D.SetValue('idle', TValue.CreateNum(GetHTTPPoolCount));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function Native_HTTP_PoolConfig(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
  begin
    errMSG.callerror(140, 'http.poolConfig(maxPerHost, [idleMs])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  if TValue(Args[0]).DataType = dtNumeric then
    GHTTPPoolMaxPerHost := Trunc(TValue(Args[0]).NumVal);
  if (Args.Count = 2) and (TValue(Args[1]).DataType = dtNumeric) then
    GHTTPPoolIdleMs := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateBool(True);
end;

function Native_HTTP_PoolClear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  HTTPPoolClearAll;
  Result := TValue.CreateBool(True);
end;//end HTTP Connection Pool

function LogJsonEscape(const S: string): string;
var
  i: Integer; c: Char;
begin
  Result := '';
  for i := 1 to Length(S) do
  begin
    c := S[i];
    case c of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #9:  Result := Result + '\t';
    else
      if c < #32 then
        Result := Result + '\u' + IntToHex(Ord(c), 4)
      else
        Result := Result + c;
    end;
  end;
end;

procedure LogWriteInternal(ALevel: Integer; const AMsg: string);
var
  LevelStr, TimeStr, Line: string;
  FS: TFileStream;
  IsValidTime: Boolean;
begin
  if ALevel < GLogLevel then Exit;

  case ALevel of
    0: LevelStr := 'DEBUG';
    1: LevelStr := 'INFO';
    2: LevelStr := 'WARN';
    3: LevelStr := 'ERROR';
  else
    LevelStr := 'INFO';
  end;

  IsValidTime := True;
  try
    TimeStr := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
  except
    TimeStr := '0000-00-00 00:00:00';
    IsValidTime := False;
  end;

  if GLogFormat = 0 then
    Line := TimeStr + ' [' + LevelStr + '] ' + AMsg
  else
    Line := '{"ts":"' + TimeStr + '","level":"' +
            LowerCase(LevelStr) + '","msg":"' + LogJsonEscape(AMsg) + '"}';

  if not Assigned(GLogLock) then
  begin
    try Writeln(Line); except end;
    Exit;
  end;

  GLogLock.Acquire;
  try
    try
      case GLogOutput of
        0: begin Writeln(Line); Flush(Output); end;
        1: begin Writeln(ErrOutput, Line); Flush(ErrOutput); end;
        2:
          begin
            if GLogFilePath <> '' then
            begin
              try
                if FileExists(GLogFilePath) then
                  FS := TFileStream.Create(GLogFilePath,
                        fmOpenWrite or fmShareDenyNone)
                else
                  FS := TFileStream.Create(GLogFilePath, fmCreate);
                try
                  FS.Position := FS.Size;
                  Line := Line + #10;
                  FS.WriteBuffer(Line[1], Length(Line));
                finally
                  FS.Free;
                end;
              except
                // fail-silent
              end;
            end;
          end;
      end;
    except
      // fail-silent — log error tidak boleh crash engine
    end;
  finally
    GLogLock.Release;
  end;
end;

{ v1.11.0: forward declarations for gui.watch hot-reload asset }
//function HotWatch_IsDir(const Path: string): Boolean; forward;
//procedure HotWatch_AddFile(const Path: string; IsSource: Boolean = True); forward;
//function HotWatch_AddAssetDir(const Dir: string): Boolean; forward;
//procedure EnsureHotWatchThread; forward;
//function Native_GUI_Watch(Args: TObjectList; CallEnv: TSymbolTable): TValue; forward;
{ v1.11.1: static file serving }
//function Native_GUI_ServeDir(Args: TObjectList; CallEnv: TSymbolTable): TValue; forward;

procedure initNativeCode(GEnvv: TSymbolTable);
var
  HardDef, 
  HTTPDef, FSDef,
  DLLDef, TLSDef, NativeLibDef, 
  WSDef, PkgDef, 
  GuiDef, MetricsDef : TTypeDefinition; 
  
  HardInst, 
  HTTPInst, FSInst,
  DLLInst, TLSInst, NativeLibInst, 
  WSInst, PkgInst,
  GuiInst, MetricsInst: TInstanceValue; 

begin
  HardDef := TTypeDefinition.Create('HardwareLib', tkClass);
  HardDef.Methods.Add('peek', TVMFunction.Create);
  HardDef.Methods.Add('poke', TVMFunction.Create);
  HardDef.Methods.Add('alloc', TVMFunction.Create);
  HardDef.Methods.Add('free', TVMFunction.Create);
   
  HardInst := TInstanceValue.Create(HardDef);
  HardInst.Members.DefineVar('peek', TValue.CreateNative(@Native_MemPeek));
  HardInst.Members.DefineVar('poke', TValue.CreateNative(@Native_MemPoke));
  HardInst.Members.DefineVar('alloc', TValue.CreateNative(@Native_MemAlloc));
  HardInst.Members.DefineVar('free', TValue.CreateNative(@Native_MemFree));
  
  FSDef := TTypeDefinition.Create('FSLib', tkClass);
  FSDef.Methods.Add('glob', TVMFunction.Create);
  FSDef.Methods.Add('walkDir', TVMFunction.Create);
  FSDef.Methods.Add('stat', TVMFunction.Create);
  FSDef.Methods.Add('copy', TVMFunction.Create);
  FSDef.Methods.Add('move', TVMFunction.Create);
  FSDef.Methods.Add('chmod', TVMFunction.Create);
  FSDef.Methods.Add('tempFile', TVMFunction.Create);
  FSDef.Methods.Add('rmDir', TVMFunction.Create);
  FSDef.Methods.Add('readAsync',   TVMFunction.Create);
  FSDef.Methods.Add('writeAsync',  TVMFunction.Create);
  FSDef.Methods.Add('appendAsync', TVMFunction.Create);
  FSDef.Methods.Add('pollAsync',   TVMFunction.Create);
  FSDef.Methods.Add('waitAsync',   TVMFunction.Create);
  FSDef.Methods.Add('cancelAsync', TVMFunction.Create);
  FSDef.Methods.Add('freeAsync',   TVMFunction.Create);

  FSInst := TInstanceValue.Create(FSDef);
  FSInst.Members.DefineVar('glob', TValue.CreateNative(@Native_FS_Glob));
  FSInst.Members.DefineVar('walkDir', TValue.CreateNative(@Native_FS_WalkDir));
  FSInst.Members.DefineVar('stat', TValue.CreateNative(@Native_FS_Stat));
  FSInst.Members.DefineVar('copy', TValue.CreateNative(@Native_FS_Copy));
  FSInst.Members.DefineVar('move', TValue.CreateNative(@Native_FS_Move));
  FSInst.Members.DefineVar('chmod', TValue.CreateNative(@Native_FS_Chmod));
  FSInst.Members.DefineVar('tempFile', TValue.CreateNative(@Native_FS_TempFile));
  FSInst.Members.DefineVar('rmDir', TValue.CreateNative(@Native_FS_RmDir));
  if Assigned(RegisterFSAsyncNatives) then      // ← NEW
    RegisterFSAsyncNatives(FSInst);  
  
  HTTPDef := TTypeDefinition.Create('HTTPLib', tkClass);
  HTTPDef.Methods.Add('poolStats', TVMFunction.Create);
  HTTPDef.Methods.Add('poolConfig', TVMFunction.Create);
  HTTPDef.Methods.Add('poolClear', TVMFunction.Create);

  HTTPInst := TInstanceValue.Create(HTTPDef);
  HTTPInst.Members.DefineVar('poolStats', TValue.CreateNative(@Native_HTTP_PoolStats));
  HTTPInst.Members.DefineVar('poolConfig', TValue.CreateNative(@Native_HTTP_PoolConfig));
  HTTPInst.Members.DefineVar('poolClear', TValue.CreateNative(@Native_HTTP_PoolClear));  
  if Assigned(RegisterHttpClientNatives) then
    RegisterHttpClientNatives(HTTPInst);   // ← pass HTTPInst
  if Assigned(RegisterHttpServerNatives) then
    RegisterHttpServerNatives(HTTPInst);    
  if Assigned(RegisterHttpH2Natives) then       
    RegisterHttpH2Natives(HTTPInst);
    
  WSDef := TTypeDefinition.Create('WSLib', tkClass);
  WSInst := TInstanceValue.Create(TTypeDefinition(WSDef));
  if Assigned(RegisterWSNatives) then
    RegisterWSNatives(WSInst);    
  if Assigned(RegisterWSClientNatives) then   
    RegisterWSClientNatives(WSInst);

  PkgDef := TTypeDefinition.Create('PkgLib', tkClass);
  PkgDef.Methods.Add('install', TVMFunction.Create);
  PkgDef.Methods.Add('list', TVMFunction.Create);
  PkgDef.Methods.Add('resolve', TVMFunction.Create);

  PkgInst := TInstanceValue.Create(PkgDef);
  PkgInst.Members.DefineVar('install', TValue.CreateNative(@Native_PkgInstall));
  PkgInst.Members.DefineVar('list', TValue.CreateNative(@Native_PkgList));
  PkgInst.Members.DefineVar('resolve', TValue.CreateNative(@Native_PkgResolve));

  DLLDef := TTypeDefinition.Create('DLLLib', tkClass);
  DLLInst := TInstanceValue.Create(DLLDef);
  if Assigned(RegisterFFICallbackNatives) then         
    RegisterFFICallbackNatives(DLLInst);  
  if Assigned(RegisterFFIDLLNatives) then             
    RegisterFFIDLLNatives(DLLInst, GEnvv);
      
  TLSDef := TTypeDefinition.Create('TLSLib', tkClass);
  TLSDef.Methods.Add('init', TVMFunction.Create);
  TLSDef.Methods.Add('shutdown', TVMFunction.Create);
  TLSDef.Methods.Add('version', TVMFunction.Create);
  TLSDef.Methods.Add('isLoaded', TVMFunction.Create);
  
  TLSInst := TInstanceValue.Create(TLSDef);
  TLSInst.Members.DefineVar('init', TValue.CreateNative(@Native_TLS_Init));
  TLSInst.Members.DefineVar('shutdown', TValue.CreateNative(@Native_TLS_Shutdown));
  TLSInst.Members.DefineVar('version', TValue.CreateNative(@Native_TLS_Version));
  TLSInst.Members.DefineVar('isLoaded', TValue.CreateNative(@Native_TLS_IsLoaded));

  NativeLibDef := TTypeDefinition.Create('NativeLib', tkClass);
  NativeLibInst := TInstanceValue.Create(NativeLibDef);
  if Assigned(RegisterFFIStructNatives) then   
    RegisterFFIStructNatives(NativeLibInst);

  // Daftarkan Objek UI ke Global Environment
  GEnvv.DefineVar('hardware', TValue.CreateObj(HardInst));
  GEnvv.DefineVar('http', TValue.CreateObj(HTTPInst));
  GEnvv.DefineVar('dll', TValue.CreateObj(DLLInst));
  GEnvv.DefineVar('fs', TValue.CreateObj(FSInst));
  GEnvv.DefineVar('tls', TValue.CreateObj(TLSInst));
  GEnvv.DefineVar('native', TValue.CreateObj(NativeLibInst));
  GEnvv.DefineVar('ws', TValue.CreateObj(TInstanceValue(WSInst)));  
  GEnvv.DefineVar('pkg', TValue.CreateObj(PkgInst));

  GEnvv.DefineVar('getTick', TValue.CreateNative(@Native_GetTick),true);
  GEnvv.DefineVar('sleep', TValue.CreateNative(@Native_Sleep),true); 
  GEnvv.DefineVar('print', TValue.CreateNative(@Native_Print),true);
  GEnvv.DefineVar('println', TValue.CreateNative(@Native_Println),true);
  GEnvv.DefineVar('input', TValue.CreateNative(@Native_Input),true);  
  
  GEnvv.DefineVar('thread', TValue.CreateNative(@Native_RunThread),true); 
  GEnvv.DefineVar('poolRun', TValue.CreateNative(@Native_PoolRun), true);

  GEnvv.DefineVar('push', TValue.CreateNative(@Native_Push),true);
  GEnvv.DefineVar('pop', TValue.CreateNative(@Native_Pop),true);
  GEnvv.DefineVar('delete', TValue.CreateNative(@Native_Delete),true);
  GEnvv.DefineVar('clear', TValue.CreateNative(@Native_Clear), true);
  GEnvv.DefineVar('reverse', TValue.CreateNative(@Native_Reverse), true);
  GEnvv.DefineVar('join', TValue.CreateNative(@Native_Join), true);
  GEnvv.DefineVar('indexOf', TValue.CreateNative(@Native_IndexOf), true);
  GEnvv.DefineVar('map', TValue.CreateNative(@Native_Map), true);
  GEnvv.DefineVar('filter', TValue.CreateNative(@Native_Filter), true);
  GEnvv.DefineVar('reduce', TValue.CreateNative(@Native_Reduce), true);
  GEnvv.DefineVar('sort', TValue.CreateNative(@Native_Sort), true);

  GEnvv.DefineVar('isInstance', TValue.CreateNative(@Native_IsInstance), true);
  GEnvv.DefineVar('typeOf', TValue.CreateNative(@Native_TypeOf),true);
  GEnvv.DefineVar('isArray', TValue.CreateNative(@Native_IsArray),true);
  GEnvv.DefineVar('isDict', TValue.CreateNative(@Native_IsDict),true);
  GEnvv.DefineVar('sha1', TValue.CreateNative(@Native_SHA1),true);
  GEnvv.DefineVar('enumerate', TValue.CreateNative(@Native_Enumerate),true);
  GEnvv.DefineVar('gcStep', TValue.CreateNative(@Native_SysGCStep),true);
  GEnvv.DefineVar('eval', TValue.CreateNative(@Native_Eval), true);
  
  GEnvv.DefineVar('coroutine_create', TValue.CreateNative(@Native_CoroutineCreate), true);
  GEnvv.DefineVar('resume', TValue.CreateNative(@Native_CoroutineResume), true);
  GEnvv.DefineVar('coroutine_free', TValue.CreateNative(@Native_CoroutineFree), true);

  GEnvv.DefineVar('on', TValue.CreateNative(@Native_On), true);
  GEnvv.DefineVar('emit', TValue.CreateNative(@Native_Emit), true);

  GEnvv.DefineVar('Worker', TValue.CreateNative(@Native_WorkerCreate), true);
  GEnvv.DefineVar('workerPost', TValue.CreateNative(@Native_WorkerPostMessage), true);
  GEnvv.DefineVar('workerGet', TValue.CreateNative(@Native_WorkerGetMessage), true);

  GEnvv.DefineVar('setTimeout', TValue.CreateNative(@Native_SetTimeout), true);
  GEnvv.DefineVar('setInterval', TValue.CreateNative(@Native_SetInterval), true);
  GEnvv.DefineVar('clearTimeout', TValue.CreateNative(@Native_ClearTimer), true);
  GEnvv.DefineVar('clearInterval', TValue.CreateNative(@Native_ClearTimer), true);

  GEnvv.DefineVar('runtimeStats', TValue.CreateNative(@Native_RuntimeStats), true);

  GEnvv.DefineVar('profilerEnable', TValue.CreateNative(@Native_ProfilerEnable), true);
  GEnvv.DefineVar('profilerDisable', TValue.CreateNative(@Native_ProfilerDisable), true);
  GEnvv.DefineVar('profilerReport', TValue.CreateNative(@Native_ProfilerReport), true);
 
  //hook gui
  if Assigned(RegisterGui2Natives) then
    RegisterGui2Natives(GEnvv);
    
  //hook trading
  if Assigned(RegisterTrading2Natives) then
    RegisterTrading2Natives(GEnvv);

  //hook time
  if Assigned(RegisterTime2Natives) then
    RegisterTime2Natives(GEnvv);
  
  //hook math
  if Assigned(RegisterMath2Natives) then
    RegisterMath2Natives(GEnvv);
  
  //hook cryptography
  if Assigned(RegisterCrypto2Natives) then
    RegisterCrypto2Natives(GEnvv);
  
  if Assigned(RegisterStringNatives) then
    RegisterStringNatives(GEnvv);

  if Assigned(RegisterBitOpsNatives) then
    RegisterBitOpsNatives(GEnvv);

  if Assigned(RegisterFSNatives) then 
    RegisterFSNatives(GEnvv);

  if Assigned(RegisterNetNatives) then 
    RegisterNetNatives(GEnvv);

  if Assigned(RegisterSqliteNatives) then 
    RegisterSqliteNatives(GEnvv);

  if Assigned(RegisterJsonNatives) then 
    RegisterJsonNatives(GEnvv);

  if Assigned(RegisterSysLibNatives) then 
    RegisterSysLibNatives(GEnvv);

  if Assigned(RegisterLoggingNatives) then 
    RegisterLoggingNatives(GEnvv);

  if Assigned(RegisterConfigNatives) then 
    RegisterConfigNatives(GEnvv);

  if Assigned(RegisterMetricsNatives) then 
    RegisterMetricsNatives(GEnvv);

  if Assigned(RegisterHealthNatives) then 
    RegisterHealthNatives(GEnvv);

  if Assigned(RegisterTestFrameworkNatives) then 
    RegisterTestFrameworkNatives(GEnvv);

  if Assigned(RegisterSignalNatives) then
    RegisterSignalNatives(GEnvv);
  
  if Assigned(RegisterCoTaskNatives) then    // ← NEW
    RegisterCoTaskNatives(GEnvv);
  
  if Assigned(RegisterGuiPathCNatives) then
    RegisterGuiPathCNatives(GEnvv);    
    
end; //initNativeCodeEnd

constructor TWorkerThread.Create(const AScriptSource: string; AContext: TEngineContext);
var
  GuidStr: TGUID;
begin
  inherited Create(True);
  FreeOnTerminate := True;
  
  FScriptSource := AScriptSource;
  FInbox := TWorkerMessageQueue.Create;
  FOutbox := TWorkerMessageQueue.Create;
  FOwnerContext := AContext;   // ✨ PHASE 7
  
  CreateGUID(GuidStr);
  FWorkerID := GUIDToString(GuidStr);

  if Assigned(AContext) then
  begin
    WorkerRegistryLock.Acquire;
    try
      if AContext.Workers = nil then 
        AContext.Workers := TWorkerMap.Create;
      AContext.Workers.Add(FWorkerID, Self);
    finally
      WorkerRegistryLock.Release;
    end;
  end;
  
  InterlockedIncrement(ActiveThreads);
end;

destructor TWorkerThread.Destroy;
begin
  // inregister dari context yang benar
  if Assigned(FOwnerContext) then
  begin
    WorkerRegistryLock.Acquire;
    try
      if Assigned(FOwnerContext.Workers) then
        FOwnerContext.Workers.Remove(FWorkerID);
    finally
      WorkerRegistryLock.Release;
    end;
  end;

  FInbox.Free;
  FOutbox.Free;
  
  if InterlockedDecrement(ActiveThreads) = 0 then
  begin
    if Assigned(ThreadEvent) then 
      RTLEventSetEvent(ThreadEvent);
  end;
    
  inherited;
end;

procedure TWorkerThread.PostToWorker(const JSONPayload: string);
begin
  FInbox.PushMessage(JSONPayload); // Validasi ketat akan terjadi di dalam method ini
end;

function TWorkerThread.ReceiveFromWorker(out JSONPayload: string): Boolean;
begin
  Result := FOutbox.PopMessage(JSONPayload);
end;

procedure TWorkerThread.Execute;
var
  WEnv: TSymbolTable;
  WLex: TLexer;
  WPars: TParser;
  WRoot: TBlockNode;
  WComp: TCompiler;
  WVM: TVM;
  ResVal: TValue;
  SavedContext: TEngineContext;
  LocalContext: TEngineContext;   // ✅ FIX P1.4
begin
  if not Assigned(errMSG) then
    errMSG := Terror.Create;
    
  try
    //if FFuncVal = nil then Exit; 
    SavedContext := GCurrentContext;
    
    // ✅ FIX P1.4: Snapshot context di variabel lokal
    LocalContext := FOwnerContext;
    
    if Assigned(LocalContext) then
      GCurrentContext := LocalContext;
    
    WEnv := TSymbolTable.Create(nil);
    WEnv.Retain;
    
    if Assigned(LocalContext) then
      WEnv.Context := LocalContext;
    
    initNativeCode(WEnv); 
    WEnv.DefineVar('postToMain', TValue.CreateNative(@WorkerNative_PostToMain), true);
    WEnv.DefineVar('getMessage', TValue.CreateNative(@WorkerNative_GetMessage), true);
  
    WLex := nil;
    WPars := nil;

    try
      WLex := TLexer.Create(FScriptSource);
      WPars := TParser.Create(WLex);
      WRoot := WPars.ParseMainProgram;
      if WRoot <> nil then
      begin
        WComp := TCompiler.Create;
        WVM := TVM.Create(WEnv);
        try
          WComp.Compile(WRoot, True);
          WComp.Chunk.OptimizeBytecode;
          
          WRoot.Free; 
          WRoot := nil;

          ResVal := WVM.Run(WComp.Chunk);
          if Assigned(ResVal) then ResVal.Free;
        finally
          WVM.Free;
          WComp.Free;
        end;
      end;
    except
      on E: EScriptRuntimeError do
        FOutbox.PushMessage('{"_worker_sys_error": "Runtime Halt", "details": "' + 
                            StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}');
      on E: Exception do
        FOutbox.PushMessage('{"_worker_sys_error": "System Exception", "details": "' + 
                            StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}');
    end;
  finally
    if Assigned(WPars) then WPars.Free;
    if Assigned(WLex) then WLex.Free;
    WEnv.Release; 
    
    if Assigned(errMSG) then
    begin
      errMSG.Free; 
      errMSG := nil; 
    end;
    
    FlushThreadTLAB; 
    GCurrentContext := SavedContext;
  end;
end;

constructor TWorkerPoolThread.Create(APool: TWorkerPool);
begin
  inherited Create(True); // Create suspended
  FreeOnTerminate := False;
  FPool := APool;
  Start; // Start the thread safely after initialization
end;

procedure TWorkerPoolThread.Execute;
var
  SavedContext: TEngineContext;
  LocalContext: TEngineContext;   // ✅ FIX P1.4
begin
  if not Assigned(errMSG) then
    errMSG := Terror.Create;
  
  try
    //if FFuncVal = nil then Exit; 
    SavedContext := GCurrentContext;
    
    // ✅ FIX P1.4: Snapshot context
    if Assigned(FPool) then
      LocalContext := FPool.OwnerContext
    else
      LocalContext := nil;
    
    if Assigned(LocalContext) then
      GCurrentContext := LocalContext;
    
    if Assigned(FPool) then
      FPool.ExecuteWorkerCycle;
  finally
    if Assigned(errMSG) then 
    begin 
      errMSG.Free; 
      errMSG := nil; 
    end;
    
    GCurrentContext := SavedContext;
  end;
end;

constructor TWorkerPool.Create(PoolSize: Integer; AContext: TEngineContext = nil);
var 
  i: Integer;
begin
  FTasks := TList.Create;
  FLock := TCriticalSection.Create;
  FQueueEvent := RTLEventCreate;
  FIsStopping := False;
  FInFlight := 0;
  FOwnerContext := AContext;   // ✨ PHASE 7.5
  SetLength(FWorkers, PoolSize);
  
  // Initialize Thread Pool using the dedicated class
  for i := 0 to PoolSize - 1 do
  begin
    FWorkers[i] := TWorkerPoolThread.Create(Self);
  end;
end;

procedure TWorkerPool.EnqueueTask(AFunc, AArgs, ACallback: TValue);
var
  //Task: PWorkerTask;
  LocalTask: PWorkerTask;
begin
  LocalTask := nil;
  
  FLock.Acquire;
  try
    // ✅ TAHAP A — BUG-4: Cek FIsStopping DI DALAM lock, sebelum alokasi
    //    apa pun. Ini mencegah worker thread yang sudah shutdown menerima
    //    task baru → dangling pointer / AV.
    if FIsStopping then
      raise EScriptRuntimeError.Create(
        'WorkerPool Error: Pool sudah dalam proses shutdown, tidak bisa menerima task baru.');
    
    // Alokasi task hanya jika pool masih hidup
    New(LocalTask);
    LocalTask^.FuncVal := AFunc.Clone;
    
    if Assigned(AArgs) and (AArgs.DataType <> dtNull) then 
      LocalTask^.ArgsVal := AArgs.DeepClone 
    else 
      LocalTask^.ArgsVal := TValue.CreateNull;
      
    if Assigned(ACallback) then 
      LocalTask^.Callback := ACallback.Clone 
    else 
      LocalTask^.Callback := nil;
    
    FTasks.Add(LocalTask);
    LocalTask := nil;   // Ownership transfer ke pool
  finally
    FLock.Release;
  end;
  
  RTLEventSetEvent(FQueueEvent);
  
  // Safety net: jika exception terjadi setelah New() tapi sebelum Add,
  // LocalTask masih terisi. Bersihkan di luar lock.
  if Assigned(LocalTask) then
  begin
    if Assigned(LocalTask^.FuncVal) then LocalTask^.FuncVal.Free;
    if Assigned(LocalTask^.ArgsVal) then LocalTask^.ArgsVal.Free;
    if Assigned(LocalTask^.Callback) then LocalTask^.Callback.Free;
    Dispose(LocalTask);
  end;
end;

function TWorkerPool.HasActiveTasks: Boolean;
begin
  Result := False;
  if FIsStopping then Exit;
  FLock.Acquire;
  try
    if FTasks.Count > 0 then Exit(True);
  finally
    FLock.Release;
  end;
  Result := InterlockedCompareExchange(FInFlight, 0, 0) > 0;
end;

procedure TWorkerPool.ExecuteWorkerCycle;
var 
  Task: PWorkerTask;
  TempVM: TVM;
  TempChunk: TChunk;
  TempEnv: TSymbolTable;
  ResVal: TValue;
  ErrDict: TDictValue; 
begin
  while not FIsStopping do
  begin
    Task := nil;
    FLock.Acquire;
    try
      if FTasks.Count > 0 then
      begin
        Task := PWorkerTask(FTasks[0]);
        FTasks.Delete(0); 
        InterlockedIncrement(FInFlight);   // ✅ T-2b: tandai in-flight
      end;
    finally
      FLock.Release;
    end;
    
    if Task = nil then
    begin
      RTLEventWaitFor(FQueueEvent, 100); 
      RTLEventResetEvent(FQueueEvent);
      Continue;
    end;

    if Assigned(Task^.FuncVal.ClosureEnv) then
      TempEnv := TSymbolTable.Create(Task^.FuncVal.ClosureEnv)
    else
      TempEnv := TSymbolTable.Create(nil); 

    TempVM := TVM.Create(TempEnv); 
    TempChunk := TChunk.Create;
    try
      try
        TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(Task^.FuncVal.Clone));
        TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(Task^.ArgsVal.Clone));
        TempChunk.AddInstruction(opcCall, 1);
        TempChunk.AddInstruction(opcHalt);
        
        ResVal := TempVM.Run(TempChunk);

        try 
          // ✅ T-2b: pakai EventLoop via context, bukan global
          if Assigned(Task^.Callback) and Assigned(FOwnerContext) 
             and Assigned(FOwnerContext.EventLoop) then
          begin
            if Assigned(ResVal) then
              FOwnerContext.EventLoop.PushIOPayload(Task^.Callback.Clone, ResVal.DeepClone)
            else
              FOwnerContext.EventLoop.PushIOPayload(Task^.Callback.Clone, TValue.CreateNull); 
          end;
        finally
          if Assigned(ResVal) then ResVal.Free;
        end;

      except
        on E: Exception do
        begin
          PushThreadError(Format('WorkerPool %s: %s', [E.ClassName, E.Message]));
        
          if Assigned(Task^.Callback) and Assigned(FOwnerContext) 
             and Assigned(FOwnerContext.EventLoop) then
          begin
            // ✅ FASE 1.5: crash-safe error dispatch
            try
              ErrDict := TDictValue.Create;
              try
                ErrDict.SetValue('error', 
                  TValue.CreateStr('Worker Crash: ' + E.Message));
                ErrDict.SetValue('__worker_crash', TValue.CreateBool(True));
                ErrDict.SetValue('__worker_kind', 
                  TValue.CreateStr(E.ClassName));
                ResVal := TValue.CreateDict(ErrDict);
              except
                ErrDict.Free;
                raise;
              end;
              
              try
                FOwnerContext.EventLoop.PushIOPayload(
                  Task^.Callback.Clone, ResVal.Clone);
              finally
                ResVal.Free; 
              end;
            except
              // best-effort — PushThreadError sudah catat
            end;
          end;
        end;
      end;
      
    finally
      // ✅ T-2b-fix-2: decrement DULU, sebelum cleanup apapun.
      // Kalau cleanup crash (SIGSEGV di .Free/.Release), counter
      // sudah benar dan main loop bisa exit normal.
      InterlockedDecrement(FInFlight);
      
      // Cleanup best-effort — kalau ada yang crash, itu bukan
      // masalah kita lagi (proses mau exit).
      try TempChunk.Free; except end;
      try TempVM.Free; except end;
      try TempEnv.Release; except end;
      
      if Assigned(Task) then
      begin
        if Assigned(Task^.FuncVal) then try Task^.FuncVal.Free; except end;
        if Assigned(Task^.ArgsVal) then try Task^.ArgsVal.Free; except end;
        if Assigned(Task^.Callback) then try Task^.Callback.Free; except end;
        try Dispose(Task); except end;
      end;
      
      try FlushThreadTLAB; except end;
    end;
    
  end;
end;

destructor TWorkerPool.Destroy;
var 
  i: Integer;
  Task: PWorkerTask;
begin
  FIsStopping := True;
  
  // ✅ B.2.5 FIX: broadcast + tidur singkat untuk beri worker waktu exit loop
  // sebelum WaitFor join. Tanpa ini, race di heap finalization.
  for i := 0 to High(FWorkers) do
    RTLEventSetEvent(FQueueEvent);
  
  Sleep(200);  // kasih worker ≤200ms untuk lihat FIsStopping dan exit loop
    
  for i := 0 to High(FWorkers) do
  begin
    FWorkers[i].WaitFor;
    FWorkers[i].Free;
  end;

  // PERBAIKAN: Bersihkan sisa antrean yang tidak tereksekusi!
  FLock.Acquire;
  try
    for i := 0 to FTasks.Count - 1 do
    begin
      Task := PWorkerTask(FTasks[i]);
      if Assigned(Task) then
      begin
        if Assigned(Task^.FuncVal) then Task^.FuncVal.Free;
        if Assigned(Task^.ArgsVal) then Task^.ArgsVal.Free;
        if Assigned(Task^.Callback) then Task^.Callback.Free;
        Dispose(Task);
      end;
    end;
    FTasks.Clear;
  finally
    FLock.Release;
  end;

  FLock.Free;
  FTasks.Free;
  RTLEventDestroy(FQueueEvent);
  inherited;
end;

// Apply dict config ke TExecPolicy (existing instance, cleared first)
procedure ApplyExecPolicyDict(Policy: TExecPolicy; Config: TValue);
var
  V, Item: TValue;
  Keys: TStringArray;
  I: Integer;
  ModeStr: string;
  N: Int64;
begin
  if (not Assigned(Policy)) or (not Assigned(Config))
     or (Config.DataType <> dtDict) then Exit;

  // Mode
  V := Config.DictVal.GetValueClone('mode');
  if Assigned(V) then
  begin
    if V.DataType = dtString then
    begin
      ModeStr := LowerCase(Trim(V.StrVal));
      if ModeStr = 'none' then Policy.Mode := epmDenyAll
      else if ModeStr = 'whitelist' then Policy.Mode := epmWhitelist
      else if ModeStr = 'allow-all' then Policy.Mode := epmAllowAll;
    end;
    V.Free;
  end;

  // binaries: array of string
  V := Config.DictVal.GetValueClone('binaries');
  if Assigned(V) and (V.DataType = dtArray) then
  begin
    Policy.Binaries.Clear;
    V.ArrayVal.FLock.Acquire;
    try
      for I := 0 to V.ArrayVal.Count - 1 do
      begin
        Item := V.ArrayVal[I];
        if Assigned(Item) and (Item.DataType = dtString) and
           (Trim(Item.StrVal) <> '') then
          Policy.Binaries.Add(Trim(Item.StrVal));
      end;
    finally
      V.ArrayVal.FLock.Release;
    end;
    V.Free;
  end
  else if Assigned(V) then V.Free;

  // envAllow
  V := Config.DictVal.GetValueClone('envAllow');
  if Assigned(V) and (V.DataType = dtArray) then
  begin
    Policy.EnvAllow.Clear;
    V.ArrayVal.FLock.Acquire;
    try
      for I := 0 to V.ArrayVal.Count - 1 do
      begin
        Item := V.ArrayVal[I];
        if Assigned(Item) and (Item.DataType = dtString) then
          Policy.EnvAllow.Add(Item.StrVal);
      end;
    finally
      V.ArrayVal.FLock.Release;
    end;
    V.Free;
  end
  else if Assigned(V) then V.Free;

  // envDeny
  V := Config.DictVal.GetValueClone('envDeny');
  if Assigned(V) and (V.DataType = dtArray) then
  begin
    Policy.EnvDeny.Clear;
    V.ArrayVal.FLock.Acquire;
    try
      for I := 0 to V.ArrayVal.Count - 1 do
      begin
        Item := V.ArrayVal[I];
        if Assigned(Item) and (Item.DataType = dtString) then
          Policy.EnvDeny.Add(Item.StrVal);
      end;
    finally
      V.ArrayVal.FLock.Release;
    end;
    V.Free;
  end
  else if Assigned(V) then V.Free;

  // envSet: dict "KEY": "VALUE"
  V := Config.DictVal.GetValueClone('envSet');
  if Assigned(V) and (V.DataType = dtDict) then
  begin
    Policy.EnvSet.Clear;
    Keys := V.DictVal.GetKeys;
    for I := 0 to High(Keys) do
    begin
      Item := V.DictVal.GetValueClone(Keys[I]);
      if Assigned(Item) and (Item.DataType = dtString) then
        Policy.EnvSet.Add(Keys[I] + '=' + Item.StrVal);
      if Assigned(Item) then Item.Free;
    end;
    V.Free;
  end
  else if Assigned(V) then V.Free;

  // cwd
  V := Config.DictVal.GetValueClone('cwd');
  if Assigned(V) then
  begin
    if V.DataType = dtString then
      Policy.DefaultCwd := V.StrVal;
    V.Free;
  end;

  // maxConcurrent
  V := Config.DictVal.GetValueClone('maxConcurrent');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then
      Policy.MaxConcurrent := Trunc(V.NumVal);
    V.Free;
  end;

  // maxOutputBytes
  V := Config.DictVal.GetValueClone('maxOutputBytes');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then
    begin
      N := Trunc(V.NumVal);
      Policy.MaxOutputBytes := N;
    end;
    V.Free;
  end;

  // auditLog
  V := Config.DictVal.GetValueClone('auditLog');
  if Assigned(V) then
  begin
    if V.DataType = dtString then
      Policy.AuditLogPath := V.StrVal;
    V.Free;
  end;

  // resolvePath
  V := Config.DictVal.GetValueClone('resolvePath');
  if Assigned(V) then
  begin
    Policy.ResolvePath := V.IsTrue;
    V.Free;
  end;

  // limits sub-dict
  V := Config.DictVal.GetValueClone('limits');
  if Assigned(V) and (V.DataType = dtDict) then
  begin
    Item := V.DictVal.GetValueClone('enabled');
    if Assigned(Item) then
    begin
      Policy.Limits.Enabled := Item.IsTrue;
      Item.Free;
    end;

    Item := V.DictVal.GetValueClone('cpuSec');
    if Assigned(Item) then
    begin
      if Item.DataType = dtNumeric then
        Policy.Limits.CpuSec := Trunc(Item.NumVal);
      Item.Free;
    end;

    Item := V.DictVal.GetValueClone('memoryBytes');
    if Assigned(Item) then
    begin
      if Item.DataType = dtNumeric then
        Policy.Limits.MemoryBytes := Trunc(Item.NumVal);
      Item.Free;
    end;

    Item := V.DictVal.GetValueClone('fileSizeBytes');
    if Assigned(Item) then
    begin
      if Item.DataType = dtNumeric then
        Policy.Limits.FileSizeBytes := Trunc(Item.NumVal);
      Item.Free;
    end;

    Item := V.DictVal.GetValueClone('openFiles');
    if Assigned(Item) then
    begin
      if Item.DataType = dtNumeric then
        Policy.Limits.OpenFiles := Trunc(Item.NumVal);
      Item.Free;
    end;

    Item := V.DictVal.GetValueClone('subprocesses');
    if Assigned(Item) then
    begin
      if Item.DataType = dtNumeric then
        Policy.Limits.Subprocesses := Trunc(Item.NumVal);
      Item.Free;
    end;

    V.Free;
  end
  else if Assigned(V) then V.Free;
end;

function WSRecvRaw(Conn: TWSConnection; MaxBytes, TimeoutMs: Integer;
  out Data: RawByteString): Integer;
begin
  Data := '';
  if not Assigned(Conn) then Exit(-1);
  
  if Assigned(Conn.TLSConn) then
    Result := TLSRecvTimeout(Conn.TLSConn, MaxBytes, TimeoutMs, Data)
  else if Conn.Sock >= 0 then
    Result := NetRecvTimeout(Conn.Sock, MaxBytes, TimeoutMs, Data)
  else
    Result := -1;
end;

//Handshake emission
function WSEmitHandshake(Conn: TWSConnection;
    const ClientKey, Protocol: string): Boolean;
var
  Response: RawByteString;
begin
  Response := BuildWSHandshakeResponse(ClientKey, Protocol);
  Result := WSSendRaw(Conn, Response);
end;

procedure EnsureGlobalsInit;
begin
  if Assigned(IOLock) then Exit;

  IOLock := TCriticalSection.Create;
  MemLock := TCriticalSection.Create;
  ScriptLock := TCriticalSection.Create;
  GCLock := TCriticalSection.Create;
  WorkerRegistryLock := TCriticalSection.Create;
  GCRootLock := TCriticalSection.Create;
  GlobalFreeValueLock := TCriticalSection.Create;
  GlobalArenaLock := TCriticalSection.Create;
  ZombieLock := TCriticalSection.Create;

  Gen0Objects := TList.Create;
  Gen1Objects := TList.Create;
  ZombieQueue := TList.Create;
  GlobalDMAPointers := TList.Create;
  SQLiteConnections := TObjectList.Create(True);
  GlobalLoadedDLLs := TList.Create;

  ThreadEvent := RTLEventCreate;

  GHTTPLogExclude := TStringList.Create;
  GHTTPLogExclude.Sorted := True;
  GHTTPLogExclude.Duplicates := dupIgnore;
  GHealthChecks := TDictValue.Create;
  GHealthLock := TCriticalSection.Create;

  InitThreadErrors;

  InitWSServers;
  GWSWorkers := TList.Create;
  GWSWorkersLock := TCriticalSection.Create;
  
end;

procedure runScript(scr: string; DebugMode: Boolean = False; const SourceName: string = 'test.pas');
var
  Engine: TPascakEngine;
  Res: TValue;
  i: Integer; 
  HasRunawayThreads: Boolean;
  GlobalInit: Boolean;
  Op : TVMOpCode;
  EnvPolicy: string;
  EnvPolicyCfg: TDictValue;
  EnvPolicyBins: string;
  EnvPolicyArr: TValueList;
  EnvPolicyParts: TStringArray;
  EnvPolicyIdx: Integer;
  EnvPolicyVal: TValue;
  ExitCode: integer;
  EnvPolicyTmpPolicy: TExecPolicy;   // ← TAMBAH  
  
begin 
  TimingInit;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  SetLexerFormatSettings(FS);
  ExitCode := 0; 
  
  // ✅ FASE 1.4: env override hanya di-honor bila --dev dipass.
  // Production embedding harus pakai Engine.SetExecPolicy + LockExecPolicy.
  if GDangerousEnvAllowed then
    EnvPolicy := GetEnvironmentVariable('PASCAK_EXEC_POLICY')
  else
    EnvPolicy := '';    
    
  GDebugEnabled := (GetEnvironmentVariable('PASCAK_DEBUG') = '1');
  FillChar(GDebugOpcodeCounts, SizeOf(GDebugOpcodeCounts), 0);  
  
  HasRunawayThreads := False;
  GlobalInit := False;
  GCurrentContext := nil;

  EnsureGlobalsInit;
  GlobalInit := True;
  TimingMark('globals_init');

  Engine := nil;
  NetInit; 
  ProcInit;
  try
    try
      Engine := TPascakEngine.Create;
      Engine.SetMemoryQuota(256 * 1024 * 1024);
      TimingMark('engine_create');
      
      if EnvPolicy <> '' then
      begin
        EnvPolicyCfg := TDictValue.Create;
        try
          if EnvPolicy = 'allow-all' then
            EnvPolicyCfg.SetValue('mode', TValue.CreateStr('allow-all'))
          else if EnvPolicy = 'none' then
            EnvPolicyCfg.SetValue('mode', TValue.CreateStr('none'))
          else if Copy(EnvPolicy, 1, 10) = 'whitelist:' then
          begin
            EnvPolicyCfg.SetValue('mode', TValue.CreateStr('whitelist'));
            EnvPolicyBins := Copy(EnvPolicy, 11, Length(EnvPolicy));
            EnvPolicyArr := TValueList.Create(True);
            try
              EnvPolicyParts := EnvPolicyBins.Split([',']);
              for EnvPolicyIdx := 0 to High(EnvPolicyParts) do
                EnvPolicyArr.Add(TValue.CreateStr(Trim(EnvPolicyParts[EnvPolicyIdx])));
              EnvPolicyCfg.SetValue('binaries', TValue.CreateArray(EnvPolicyArr));
            except
              EnvPolicyArr.Free;
              raise;
            end;
          end;
      
          EnvPolicyVal := TValue.CreateDict(EnvPolicyCfg);
          try
            EnvPolicyTmpPolicy := TExecPolicy.Create;
            try
              ApplyExecPolicyDict(EnvPolicyTmpPolicy, EnvPolicyVal);
              ProcSetExecPolicy(EnvPolicyTmpPolicy);
            finally
              EnvPolicyTmpPolicy.Free;
            end;
          finally
            EnvPolicyVal.Free;
          end;
          
        except
          EnvPolicyCfg.Free;
          raise;
        end;
      
        IOLock.Acquire;
        try
          Writeln('[boot] exec policy = ', EnvPolicy);
        finally
          IOLock.Release;
        end;
      end;
      
      // ✅ TAHAP D-1: aktifkan debug jika flag diset
      if DebugMode then
        Engine.SetDebugEnabled(True);
      
      Res := Engine.ExecuteString(scr, SourceName);      
  TimingMark('exec');
      if Assigned(Res) then Res.Free;

      // v1.9.4 fix: do NOT enter event loop implicitly here. Scripts that
      // want live event processing must call gui.run()/Engine.RunEventLoop
      // explicitly. Prior behavior hung forever for scripts using
      // gui.start() + sleep() because gui.start() sets an interval timer
      // (GUI poll), and RunLoop is repeat..until(IsShuttingDown) — never
      // breaks because shutdown signal is only set AFTER this call.
      //
      // gui.run() pattern still works: it calls FEventLoop.RunLoop directly,
      // bypassing this path, and exits cleanly via IsShuttingDown signal.
      //
      // Async scripts (http.get2Async) still complete: callback fires from
      // worker thread; user waits via sleep/wait loop. Cleanup handles
      // remaining thread join.
  TimingMark('event_loop');
      
      // ✅ FIX: set shutdown flag SEBELUM join thread.
      // Tanpa ini, server threads yang blocked di NetAcceptTimeout
      // tidak akan pernah lihat flag (chicken-and-egg deadlock).
      InterlockedExchange(IsShuttingDown, 1);
      
    except
      on E: EScriptFatalError do
      begin
        IOLock.Acquire;
        try Writeln(#10'=== SCRIPT HALTED ==='#10 + E.Message); 
        finally IOLock.Release; end;
        if E.ExitCode >= 0 then
          ExitCode := E.ExitCode
        else
          ExitCode := 1;
      end;
      
      on E: EScriptRuntimeError do
      begin
        IOLock.Acquire;
        try
          if E.FormattedBanner <> '' then
            Writeln(E.FormattedBanner)
          else if Pos('Interpreter Halted:', E.Message) = 0 then
            Writeln(#10'=== RUNTIME EXCEPTION ==='#10 + E.Message);
        finally 
          IOLock.Release; 
        end;
        ExitCode := 1;
      end;
      on E: Exception do
      begin
        IOLock.Acquire;
        try Writeln(#10'=== RUNTIME EXCEPTION ==='#10 + E.Message); 
        finally IOLock.Release; end;
        ExitCode := 1;
      end;
    end;
    
  finally
    InterlockedExchange(IsShuttingDown, 1);
  
    // v1.9.0: only sleep if HTTP or WS server threads were started.
    if (Assigned(GHTTPServers) and (GHTTPServers.Count > 0)) or
       (Assigned(GWSServers) and (GWSServers.Count > 0)) then
      Sleep(1500);
    
    if Assigned(ScriptThreadList) then
    begin
      // 1. Tunggu semua thread selesai Execute (chunk & env masih valid)
      for i := 0 to ScriptThreadList.Count - 1 do
        if Assigned(ScriptThreadList[i]) then
          try TThread(ScriptThreadList[i]).WaitFor; except end;
        
      // ✅ FIX: cleanup HTTP server SEBELUM Free thread.
      // Saat ini, chunk & env script masih di-hold oleh thread objects.
      // Jika cleanup dijalankan setelah Free thread, HSE^.Handler.Free
      // akan menyentuh dangling pointer (ClosureEnv sudah di-release).
      ShutdownHttpSubsystem;
      
      // 2. Free threads (FThreadVM.Free + FThreadChunk.Free di sini)
      for i := 0 to ScriptThreadList.Count - 1 do
        if Assigned(ScriptThreadList[i]) then
          try TThread(ScriptThreadList[i]).Free; except end;
      ScriptThreadList.Clear;
      ScriptThreadList.Free;
      ScriptThreadList := nil;
    end;    
  
    // ── WS cleanup ──
    if Assigned(GWSWorkersLock) then
    begin
      // Set stop flag dulu
      if Assigned(GWSServers) then
      begin
        GWSServersLock.Acquire;
        try
          for i := 0 to GWSServers.Count - 1 do
            if Assigned(GWSServers[i]) then
              PWSServerEntry(GWSServers[i])^.StopRequested := True;
        finally
          GWSServersLock.Release;
        end;
      end;
      
      // Wait for workers
      GWSWorkersLock.Acquire;
      try
        for i := 0 to GWSWorkers.Count - 1 do
        begin
          if Assigned(GWSWorkers[i]) then
            try TThread(GWSWorkers[i]).WaitFor; except end;
        end;
      finally
        GWSWorkersLock.Release;
      end;
      
      GWSWorkers.Free;     GWSWorkers := nil;
      GWSWorkersLock.Free; GWSWorkersLock := nil;
    
      // WS client cleanup (Step 14b — moved to pascak_ws_client)
      if Assigned(ShutdownWSClientSubsystem) then
        ShutdownWSClientSubsystem;
    end;
    
    FreeWSServers;
    if Assigned(ShutdownAsyncSubsystem) then
      ShutdownAsyncSubsystem;
  
    // F-3a-2 (relocated): free callback context SEBELUM Engine.Free.
    //TCallbackContext menyimpan VMFunc: TValue yang di-alloc dari arena.
    //Engine.Free -> arena freed -> VMFunc dangling -> AV saat .Free.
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
    end;
    if Assigned(GCallbackRegistry) then
    begin
      GCallbackRegistry.Free;
      GCallbackRegistry := nil;
    end;
    
    if Assigned(Engine) then
    begin
      try
        if Assigned(RunShutdownHooksHook) then
          RunShutdownHooksHook(Engine.GlobalEnv);
      except
      end;
      
      try
        if Assigned(ShutdownHttpH2Subsystem) then
          ShutdownHttpH2Subsystem;
        HTTPPoolClearAll;
      except
      end;

      Engine.Shutdown;
  TimingMark('engine_shutdown');
      
      // ✅ FIX: Process zombies SEBELUM Engine.Free.
      // Zombie objects (TValueList, TDictValue, TSymbolTable) mereferensikan
      // TValue yang di-alloc dari arena context. Kalau arena di-free duluan
      // (via Engine.Free → TEngineContext.Destroy), ClearReferences akan
      // dereference dangling pointer → AV di ClearMap.
      while (Assigned(ZombieQueue)) and (ZombieQueue.Count > 0) do 
        ProcessGCZombies;
      
      Engine.Free;
      Engine := nil;
  TimingMark('engine_free');
    end;
  
    { v1.9.2: fast CLI exit. Skip ~200ms of global cleanup (GC sweep,
      module registries, TLS/Net/Proc shutdown, lock frees) for scripts
      with no servers, GUI, or user resources. OS reclaims memory on
      exit. Opt-in full cleanup via PASCAK_FULL_CLEANUP=1. }
    if (GetEnvironmentVariable('PASCAK_FULL_CLEANUP') <> '1') and
       ((not Assigned(GHTTPServers)) or (GHTTPServers.Count = 0)) and
       ((not Assigned(GWSServers)) or (GWSServers.Count = 0)) and
       ((not Assigned(GGuiApps)) or (GGuiApps.Count = 0)) then
    begin
      TimingMark('fast_exit');
      {$IFDEF UNIX}
      Flush(Output);
      Flush(ErrOutput);
      libc__exit(ExitCode);
      {$ELSE}
      Halt(ExitCode);
      {$ENDIF}
    end;

    if Assigned(ShutdownGuiPathC) then
      ShutdownGuiPathC;

    ReleaseSharedTLSContext;
    TLSShutdown;
    if Assigned(GTLSContextLock) then
    begin
      GTLSContextLock.Free;
      GTLSContextLock := nil;
    end;
    
    ProcShutdown; 
    NetShutdown; 
    if InterlockedCompareExchange(ActiveThreads, 0, 0) > 0 then
      HasRunawayThreads := True;
  
    // Cleanup GC & global resources
    if GlobalInit then
    begin
      RunGarbageCollection(nil); 
      
      // Sisa zombie dari global scope (bukan per-context)
      while (Assigned(ZombieQueue)) and (ZombieQueue.Count > 0) do 
        ProcessGCZombies;
        
      // Freeze dan destroy GC lists
      if Assigned(Gen0Objects) then
      begin
        for i := 0 to Gen0Objects.Count - 1 do
          if Assigned(Gen0Objects[i]) then
            TGCManagedObject(Gen0Objects[i]).FRefCount := 9999999;
        for i := Gen0Objects.Count - 1 downto 0 do
        begin
          try TObject(Gen0Objects[i]).Free; except end;
        end;
        Gen0Objects.Free;
      end;
      
      if Assigned(Gen1Objects) then
      begin
        for i := 0 to Gen1Objects.Count - 1 do
          if Assigned(Gen1Objects[i]) then
            TGCManagedObject(Gen1Objects[i]).FRefCount := 9999999;
        for i := Gen1Objects.Count - 1 downto 0 do
        begin
          try TObject(Gen1Objects[i]).Free; except end;
        end;
        Gen1Objects.Free;
      end;
      
      if Assigned(GlobalDMAPointers) then 
      begin
        for i := 0 to GlobalDMAPointers.Count - 1 do
          FreeMem(GlobalDMAPointers[i]);
        GlobalDMAPointers.Free;
      end;
      
      if Assigned(GlobalArenaLock) then
      begin
        CleanupArena;
        GlobalArenaLock.Free;
      end;
      
      FreeThreadErrors;  
      if Assigned(ThreadEvent) then 
        RTLEventDestroy(ThreadEvent);
      
      FreeBuiltInRegistries;
      
      if GDebugEnabled then
      begin
        if Assigned(IOLock) then
          IOLock.Acquire;
        try
          Writeln;
          Writeln('=== OPCODE COUNTS ===');
          for Op := Low(TVMOpCode) to High(TVMOpCode) do
          begin
            if GDebugOpcodeCounts[Op] > 0 then
              Writeln(Format('%-25s : %d', 
                [GetEnumName(TypeInfo(TVMOpCode), Ord(Op)), 
                 GDebugOpcodeCounts[Op]]));
          end;
          Writeln('=====================');
        finally
          if Assigned(IOLock) then
            IOLock.Release;
        end;
      end;

      if not HasRunawayThreads then
      begin
        if Assigned(WorkerRegistryLock) then WorkerRegistryLock.Free;
        if Assigned(ZombieLock) then ZombieLock.Free;
        if Assigned(MemLock) then MemLock.Free;
        if Assigned(ScriptLock) then ScriptLock.Free;
        //if Assigned(SQLiteLock) then SQLiteLock.Free;
        if Assigned(GCLock) then GCLock.Free;
        if Assigned(GCRootLock) then GCRootLock.Free;
        if Assigned(GlobalFreeValueLock) then GlobalFreeValueLock.Free;
       
        // ✅ F-2a: cleanup DLL registry
        if Assigned(ShutdownFFIDLLHook) then
          ShutdownFFIDLLHook;
        
        // B-1: free semua native buffer yang belum di-free
        if Assigned(GBufferLock) then
        begin
          GBufferLock.Acquire;
          try
            if Assigned(GBufferRegistry) then
            begin
              for i := 0 to GBufferRegistry.Count - 1 do
              begin
                if Assigned(GBufferRegistry[i]) then
                begin
                  PNativeBuffer(GBufferRegistry[i])^.Magic := 0;
                  if Assigned(PNativeBuffer(GBufferRegistry[i])^.Data) then
                    FreeMem(PNativeBuffer(GBufferRegistry[i])^.Data);
                  Dispose(PNativeBuffer(GBufferRegistry[i]));
                end;
              end;
              GBufferRegistry.Clear;
            end;
          finally
            GBufferLock.Release;
          end;
        end;
        if Assigned(GBufferRegistry) then
        begin
          GBufferRegistry.Free;
          GBufferRegistry := nil;
        end;
        if Assigned(GBufferLock) then
        begin
          GBufferLock.Free;
          GBufferLock := nil;
        end;        
        
        if Assigned(GCallbackLock) then
        begin
          GCallbackLock.Free;
          GCallbackLock := nil;
        end;     
        
        // F-3a-5a: free struct types & values
        if Assigned(GStructLock) then
        begin
          GStructLock.Acquire;
          try
            // Free semua struct value dulu (mereka refer ke type)
            if Assigned(GStructValueRegistry) then
            begin
              for i := 0 to GStructValueRegistry.Count - 1 do
              begin
                if Assigned(GStructValueRegistry[i]) then
                begin
                  PNativeStructValue(GStructValueRegistry[i])^.Magic := 0;
                  if Assigned(PNativeStructValue(GStructValueRegistry[i])^.Data) then
                    FreeMem(PNativeStructValue(GStructValueRegistry[i])^.Data);
                  Dispose(PNativeStructValue(GStructValueRegistry[i]));
                end;
              end;
              GStructValueRegistry.Clear;
            end;
            
            // Free struct types
            if Assigned(GStructTypeRegistry) then
            begin
              for i := 0 to GStructTypeRegistry.Count - 1 do
              begin
              
                if Assigned(GStructTypeRegistry[i]) then
                begin
                  PNativeStructType(GStructTypeRegistry[i])^.Magic := 0;
                  FreeFFITypeForStruct(PNativeStructType(GStructTypeRegistry[i]));
                  SetLength(PNativeStructType(GStructTypeRegistry[i])^.Fields, 0);
                  Dispose(PNativeStructType(GStructTypeRegistry[i]));
                end;
                
              end;
              GStructTypeRegistry.Clear;
            end;
          finally
            GStructLock.Release;
          end;
        end;
        if Assigned(GStructValueRegistry) then
        begin
          GStructValueRegistry.Free;
          GStructValueRegistry := nil;
        end;
        if Assigned(GStructTypeRegistry) then
        begin
          GStructTypeRegistry.Free;
          GStructTypeRegistry := nil;
        end;
        if Assigned(GStructLock) then
        begin
          GStructLock.Free;
          GStructLock := nil;
        end;
        
        if Assigned(GFFILock) then
        begin
          GFFILock.Acquire;
          try
            if GLibFFI <> NilHandle then
            begin
              // ⚠️ Sama seperti libssl: JANGAN UnloadLibrary.
              // Kalau ada closure yang masih hidup saat shutdown, unload
              // akan menyebabkan dangling pointer saat dispatcher dipanggil.
              // Biarkan OS reclaim saat exit.
              GLibFFI := NilHandle;
            end;
            GFFIAvailable := False;
          finally
            GFFILock.Release;
          end;
          GFFILock.Free;
          GFFILock := nil;
        end;        
        
        if Assigned(IOLock) then 
        begin 
          IOLock.Acquire;
          try 
            if GetEnvironmentVariable('PASCAK_DEBUG') = '1' then
              Writeln('--- Eksekusi Selesai ---'); 
          finally 
            if Assigned(ScriptThreadLock) then 
            begin
              ScriptThreadLock.Free; 
              ScriptThreadLock := nil; 
            end;          
            IOLock.Release; 
          end;
          IOLock.Free; 
          IOLock := nil; 
        end;
      end
      else
      begin
        if Assigned(IOLock) then 
        begin 
          IOLock.Acquire;
          try 
            if GetEnvironmentVariable('PASCAK_DEBUG') = '1' then
              Writeln('--- Eksekusi Selesai (mode terbatas) ---');             
            
          finally IOLock.Release; end;
        end;
      end;
    end;
  end;
  
  {$IFDEF UNIX}
  Flush(Output);
  Flush(ErrOutput);
  TimingMark('total_before_exit');
  libc__exit(ExitCode);
  {$ELSE}
  Halt(ExitCode);
  {$ENDIF}
end;

procedure EnsureEmbedLock; inline;
begin
  if not Assigned(GEmbedLock) then
    GEmbedLock := TCriticalSection.Create;
end;

function ExecuteEngine(const Source: string): TPascakResult;
var
  Res: TValue;
begin
  Result.Success := False;
  Result.ValueType := 'null';
  Result.ValueAsString := '';
  Result.ValueAsNum := 0;
  Result.ValueAsBool := False;
  Result.Error := '';

  EnsureEmbedLock;
  GEmbedLock.Acquire;
  try
    if not Assigned(GEmbedEngine) then
    begin
      EnsureGlobalsInit;
      GEmbedEngine := TPascakEngine.Create;
    end;

    try
      Res := GEmbedEngine.ExecuteString(Source, '<embed>');
      try
        if not Assigned(Res) then
        begin
          Result.Success := True;
          Result.ValueType := 'null';
          Exit;
        end;
        case Res.DataType of
          dtNumeric:
            begin
              Result.Success := True;
              Result.ValueType := 'numeric';
              Result.ValueAsNum := Res.NumVal;
              Result.ValueAsString := FloatToStr(Res.NumVal);
            end;
          dtString:
            begin
              Result.Success := True;
              Result.ValueType := 'string';
              Result.ValueAsString := Res.StrVal;
            end;
          dtBoolean:
            begin
              Result.Success := True;
              Result.ValueType := 'boolean';
              Result.ValueAsBool := Res.BoolVal;
              if Res.BoolVal then Result.ValueAsString := 'true'
              else Result.ValueAsString := 'false';
            end;
          dtNull:
            begin
              Result.Success := True;
              Result.ValueType := 'null';
            end;
        else
          Result.Success := True;
          Result.ValueType := 'other';
          Result.ValueAsString := TValueToString(Res, False);
        end;
      finally
        if Assigned(Res) then Res.Free;
      end;
    except
      on E: Exception do
      begin
        Result.Success := False;
        Result.Error := E.ClassName + ': ' + E.Message;
      end;
    end;
  finally
    GEmbedLock.Release;
  end;
end;

procedure ShutdownEngine;
begin
  if Assigned(GEmbedLock) then
  begin
    GEmbedLock.Acquire;
    try
      if Assigned(GEmbedEngine) then
      begin
        try GEmbedEngine.Free; except end;
        GEmbedEngine := nil;
      end;
    finally
      GEmbedLock.Release;
    end;
  end;
end;

function NVNull: TNativeValue;
begin
  Result := pascak_native_types.NVNull;
end;

function NVNum(V: Double): TNativeValue;
begin
  Result := pascak_native_types.NVNum(V);
end;

function NVStr(const S: string): TNativeValue;
begin
  Result := pascak_native_types.NVStr(S);
end;

function NVBool(B: Boolean): TNativeValue;
begin
  Result := pascak_native_types.NVBool(B);
end;

procedure RegisterNative(const Name: string; Func: TPascakNativeFunc);
var
  D: TDictValue;
begin
  EnsureEmbedLock;
  GEmbedLock.Acquire;
  try
    if not Assigned(GEmbedEngine) then
    begin
      EnsureGlobalsInit;
      GEmbedEngine := TPascakEngine.Create;
    end;

    D := TDictValue.Create;
    try
      D.SetValue('__native_simplified', TValue.CreateBool(True));
      D.SetValue('__native_raw', TValue.CreatePtr(Pointer(Func)));
      D.SetValue('__native_name', TValue.CreateStr(Name));
      GEmbedEngine.GlobalEnv.DefineOrReplaceVar(Name, TValue.CreateDict(D), False);
    except
      D.Free;
      raise;
    end;
  finally
    GEmbedLock.Release;
  end;
end;

function CallNativeSimplified(D: TDictValue; const RawArgs: array of TValue): TValue;
var
  NVArgs: TNativeValueArray;
  NVRes: TNativeValue;
  NVFunc: TPascakNativeFunc;
  RawPtrVal: TValue;
  I: Integer;
  A: TValue;
begin
  RawPtrVal := D.GetValueClone('__native_raw');
  try
    if not Assigned(RawPtrVal) or (RawPtrVal.DataType <> dtPointer) then
      raise EScriptRuntimeError.Create('native: invalid __native_raw');
    NVFunc := TPascakNativeFunc(RawPtrVal.PtrVal);
  finally
    RawPtrVal.Free;
  end;

  SetLength(NVArgs, Length(RawArgs));
  for I := 0 to High(RawArgs) do
  begin
    A := RawArgs[I];
    if not Assigned(A) then
      NVArgs[I] := NVNull
    else
      case A.DataType of
        dtNumeric: NVArgs[I] := NVNum(A.NumVal);
        dtString:  NVArgs[I] := NVStr(A.StrVal);
        dtBoolean: NVArgs[I] := NVBool(A.BoolVal);
        dtNull:    NVArgs[I] := NVNull;
      else
        NVArgs[I] := NVStr(TValueToString(A, False));
      end;
  end;

  NVRes := NVFunc(NVArgs);

  case NVRes.Kind of
    nvkNumber:  Result := TValue.CreateNum(NVRes.Num);
    nvkString:  Result := TValue.CreateStr(NVRes.Str);
    nvkBoolean: Result := TValue.CreateBool(NVRes.Bool);
  else
    Result := TValue.CreateNull;
  end;
end;

procedure RunCLI;
var
  DebugMode: Boolean;
  ScriptArg: string;
  ArgIdx: Integer;
  ReplMode: Boolean;
  LspMode: Boolean;
  TestMode: Boolean;
  FmtMode: Boolean;
  FmtCheck: Boolean;
  LintMode: Boolean;
  LintStrict: Boolean;

begin
  { v1.11.8: install SIGPIPE ignore at CLI entry (all modes).
    Must be before any network I/O so client send() to closed socket
    returns EPIPE instead of killing process with exit 141. }
  {$IFDEF UNIX}
  fpSignal(SIGPIPE, @HandleSigPipeIgnoreCdecl);
  {$ENDIF}

  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  Randomize;
  
  // ✅ TAHAP D-1: parse CLI args
  DebugMode := False;
  ScriptArg := '';
  ReplMode := False;
  LspMode := False;
  TestMode := False;
  FmtMode := False;
  FmtCheck := False;  
  LintMode := False;
  LintStrict := False;
  
  ArgIdx := 1;
  while ArgIdx <= ParamCount do
  begin
    if ParamStr(ArgIdx) = '--allow-hardware' then
      GAllowHardware := True
    else if ParamStr(ArgIdx) = '--debug' then
      DebugMode := True
    else if ParamStr(ArgIdx) = '--watch' then
    begin
      GWatchMode := True;
      Inc(ArgIdx);
      if ArgIdx <= ParamCount then
        GWatchSpec := ParamStr(ArgIdx);
    end
    else if ParamStr(ArgIdx) = '--hot' then
    begin
      GWatchMode := True;
      GHotMode := True;
      Inc(ArgIdx);
      if ArgIdx <= ParamCount then
        GWatchSpec := ParamStr(ArgIdx);
    end
    else if ParamStr(ArgIdx) = '--dev' then
      GDangerousEnvAllowed := True
    else if ParamStr(ArgIdx) = '--repl' then
      ReplMode := True
    else if ParamStr(ArgIdx) = '--lsp' then
      LspMode := True
    else if ParamStr(ArgIdx) = '--test' then
      TestMode := True
    else if ParamStr(ArgIdx) = '--dump-bytecode' then
      GDumpBytecode := True
    else if ParamStr(ArgIdx) = '--profile' then
      GProfileEnabled := True    
    else if ParamStr(ArgIdx) = '--fmt' then
      FmtMode := True
    else if ParamStr(ArgIdx) = '--check' then
      FmtCheck := True    
    else if ParamStr(ArgIdx) = '--lint' then
      LintMode := True
    else if ParamStr(ArgIdx) = '--strict' then
      LintStrict := True    
    else if ScriptArg = '' then
      ScriptArg := ParamStr(ArgIdx);
    Inc(ArgIdx);
  end;

  // v1.4.1: hot-reload watcher (spec + script separation)
  if GWatchMode then
  begin
    // Backward compat: --watch app.pas (no explicit script) -> use spec as script
    if (ScriptArg = '') and (GWatchSpec <> '') and
       (Pos(',', GWatchSpec) = 0) and
       (not HotWatch_IsDir(GWatchSpec)) and FileExists(GWatchSpec) then
      ScriptArg := GWatchSpec;

    // Validate BEFORE starting watcher thread
    if ScriptArg = '' then
    begin
      WriteLn('[hot-reload] ERROR: --watch requires script argument');
      WriteLn('[hot-reload] Usage: pascak --watch SPEC script.pas');
      WriteLn('[hot-reload] Example: pascak --watch . app.pas');
      WriteLn('[hot-reload] Example: pascak --watch "app.pas,lib.pas" app.pas');
      Flush(Output);
      Halt(1);
    end;

    if GWatchSpec = '' then
      GWatchSpec := ScriptArg;
    if Assigned(EnableHotWatchHook) then
      EnableHotWatchHook(GWatchSpec);    
    
  end;
  
  if GDangerousEnvAllowed and (GetEnvironmentVariable('PASCAK_DEBUG') = '1') then
  begin
    Writeln('[boot] DEV MODE — env overrides enabled ' +
            '(PASCAK_EXEC_POLICY, PASCAK_TLS_NO_VERIFY)');
  end;

  // E.2 — Linter mode
  if LintMode then
  begin
    if ScriptArg = '' then
    begin
      Writeln('Usage: pascak --lint <file|dir> [--strict]');
      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;
    if Assigned(RunLintHook) then
      RunLintHook(ScriptArg, LintStrict)
    else
    begin
      Writeln('ERROR: dev tools not linked (pascak_dev_tools missing)');
      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;
    Flush(Output); Flush(ErrOutput);
    {$IFDEF UNIX} libc__exit(0); {$ELSE} Halt(0); {$ENDIF}
  end;

  // E.1 — Formatter mode
  if FmtMode then
  begin
    if ScriptArg = '' then
    begin
      Writeln('Usage: pascak --fmt <file|dir> [--check]');
      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;
    if Assigned(RunFormatHook) then
      RunFormatHook(ScriptArg, FmtCheck)
    else
    begin
      Writeln('ERROR: Formatter not available (pascak_dev_tools missing)');
      Flush(Output);
    end;
    Flush(Output); Flush(ErrOutput);
    {$IFDEF UNIX} libc__exit(0); {$ELSE} Halt(0); {$ENDIF}
  end;
  
  // E.5 — Test mode
  if TestMode then
  begin
    NetInit;
    ProcInit;
    try
      if Assigned(RunTestHook) then
        RunTestHook(ScriptArg)
      else
      begin
        Writeln('ERROR: Test runner not available (pascak_dev_tools missing)');
        Flush(Output);
      end;
    finally
      ProcShutdown;
      NetShutdown;
    end;
    Flush(Output); Flush(ErrOutput);
    {$IFDEF UNIX}
    libc__exit(0);
    {$ELSE}
    Halt(0);
    {$ENDIF}
  end;
  
  // E.4 Phase 2a — LSP mode
  if LspMode then
  begin
    if Assigned(RunLspHook) then
      RunLspHook
    else
    begin
      Writeln('ERROR: LSP not available (pascak_dev_tools missing)');
      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;
    Flush(Output);
    Flush(ErrOutput);
    {$IFDEF UNIX}
    libc__exit(0);
    {$ELSE}
    Halt(0);
    {$ENDIF}
  end;

  // B.3 — REPL mode
  if ReplMode then
  begin
    NetInit;
    ProcInit;
    try
      if Assigned(RunReplHook) then
        RunReplHook
      else
      begin
        Writeln('ERROR: REPL not available (pascak_dev_tools missing)');
        Flush(Output);
      end;
    finally
      ProcShutdown;
      NetShutdown;
    end;
    Flush(Output); Flush(ErrOutput);
    {$IFDEF UNIX}
    libc__exit(0);
    {$ELSE}
    Halt(0);
    {$ENDIF}
  end;
  
  if ScriptArg <> '' then
    FileName := ScriptArg
  else
    FileName := '';

  if (FileName <> '') and SysUtils.FileExists(FileName) then
    Script := LoadScriptFromFile(FileName)
  else
    Script := '';

  if Script = '' then
  begin
    Writeln('Usage: pascak [flags] <script.pas>');
    Writeln('Example: pascak hello.pas');
  end
  else
    runScript(Script, DebugMode, FileName);
end;


initialization
  SetLexerErrorHandler(@PascakLexerError);

finalization
  ShutdownEngine;
  if Assigned(GEmbedLock) then
  begin
    try GEmbedLock.Free; except end;
    GEmbedLock := nil;
  end;

end.
