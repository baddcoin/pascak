unit pascak_runtime_globals;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, syncobjs,
  pascak_error,
  pascak_memory_types,
  pascak_engine_constants;

var
  IsShuttingDown: LongInt = 0;
  IsGCRunning:    LongInt = 0;

  MemLock:              TCriticalSection = nil;
  GCLock:               TCriticalSection = nil;
  ZombieLock:           TCriticalSection = nil;
  GCRootLock:           TCriticalSection = nil;
  ScriptLock:           TCriticalSection = nil;
  SQLiteLock:           TCriticalSection = nil;
  IOLock:               TCriticalSection = nil;
  GlobalArenaLock:      TCriticalSection = nil;
  GlobalFreeValueLock:  TCriticalSection = nil;
  WorkerRegistryLock:   TCriticalSection = nil;
  GTLSContextLock:      TCriticalSection = nil;
  GTLSInitLockGuard:    TCriticalSection = nil;

  GlobalMemUsage: Int64 = 0;
  GlobalMemQuota: Int64 = 104857600;

  GlobalArenaBlocks: Pointer = nil;
  GlobalFreeValueList: Pointer = nil; // head free-list TValue
  AlignedValueSize: Integer = 0;
  TotalAllocations: Integer = 0;

  FS: TFormatSettings; 
  
threadvar
  ThreadBumpPtr:      PByte;       // 
  ThreadBumpEnd:      PByte;       // 
  ThreadFreeValueList: Pointer;    // 


procedure InitRuntimeLocks;
procedure FreeRuntimeLocks;

function  GlobalHashString(const S: string): Cardinal; inline;
procedure WriteBinaryString(S: TStream; const Str: string);
function  ReadBinaryString(S: TStream): string;

implementation

{ ── Lock init/free ─────────────────────────────────────────── }

procedure InitRuntimeLocks;
begin
  if MemLock             = nil then MemLock             := TCriticalSection.Create;
  if GCLock              = nil then GCLock              := TCriticalSection.Create;
  if ZombieLock          = nil then ZombieLock          := TCriticalSection.Create;
  if GCRootLock          = nil then GCRootLock          := TCriticalSection.Create;
  if ScriptLock          = nil then ScriptLock          := TCriticalSection.Create;
  if SQLiteLock          = nil then SQLiteLock          := TCriticalSection.Create;
  if IOLock              = nil then IOLock              := TCriticalSection.Create;
  if GlobalArenaLock     = nil then GlobalArenaLock     := TCriticalSection.Create;
  if GlobalFreeValueLock = nil then GlobalFreeValueLock := TCriticalSection.Create;
  if WorkerRegistryLock  = nil then WorkerRegistryLock  := TCriticalSection.Create;
  if GTLSContextLock     = nil then GTLSContextLock     := TCriticalSection.Create;
  if GTLSInitLockGuard   = nil then GTLSInitLockGuard   := TCriticalSection.Create;
end;

procedure FreeRuntimeLocks;
begin
  FreeAndNil(MemLock);
  FreeAndNil(GCLock);
  FreeAndNil(ZombieLock);
  FreeAndNil(GCRootLock);
  FreeAndNil(ScriptLock);
  FreeAndNil(SQLiteLock);
  FreeAndNil(IOLock);
  FreeAndNil(GlobalArenaLock);
  FreeAndNil(GlobalFreeValueLock);
  FreeAndNil(WorkerRegistryLock);
  FreeAndNil(GTLSContextLock);
  FreeAndNil(GTLSInitLockGuard);
end;

{ ── Hash string (FNV-1a) ───────────────────────────────────── }

function GlobalHashString(const S: string): Cardinal; inline;
var
  i: Integer;
begin
  Result := 2166136261;
  for i := 1 to Length(S) do
    Result := Cardinal((Result xor Ord(S[i])) * Cardinal(16777619)); // <-- PERBAIKAN: Cast eksplisit ke Cardinal untuk wrap-around aman tanpa memicu Overflow Exception
end;

{ ── Stream binary helpers ──────────────────────────────────── }

procedure WriteBinaryString(S: TStream; const Str: string);
var 
  Len: Integer;
begin
  Len := Length(Str);
  S.WriteBuffer(Len, SizeOf(Integer)); // Tulis panjang karakter
  if Len > 0 then 
    S.WriteBuffer(Str[1], Len);        // Tulis byte karakter
end;

function ReadBinaryString(S: TStream): string;
var 
  Len: Integer;
  MaxSafeLen: Int64;
  MaxAllowed: Int64;
begin
  S.ReadBuffer(Len, SizeOf(Integer));
  
  MaxSafeLen := S.Size - S.Position;
  MaxAllowed := strMax; // <-- PERBAIKAN: Menggunakan konstanta global, bukan Hardcode (1048576)
  
  if (Len < 0) or (Len > MaxSafeLen) or (Len > MaxAllowed) then
  begin
    if Assigned(errMSG) then
      errMSG.callerror(47, 'ReadBinaryString (String OOM/Korupsi Terdeteksi)', errMSG.xrow, errMSG.xcol)
    else
      raise EScriptFatalError.Create('ReadBinaryString: String OOM/Korupsi Terdeteksi (Fatal/Halted)'); 
  end;

  SetLength(Result, Len);
  if Len > 0 then 
    S.ReadBuffer(Result[1], Len);
end;

initialization
  // Format settings: locale-neutral, decimal point = '.'
  // (konsisten dengan default pascak_engine.pas asli)
  FS := DefaultFormatSettings;

  InitRuntimeLocks;

finalization
  FreeRuntimeLocks;

end.