unit pascak_dll_context;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, dynlibs;

type
  { Handle terbuka dari LoadLibrary. Field TempPath dipertahankan
    untuk kompatibilitas, tapi cleanup-nya pindah ke TDLLRegistryEntry
    (lihat komentar di destructor). }
  TDLLContext = class
  private
    FRefCount: Integer;
  public
    Handle: TLibHandle;
    Path: string;
    LoadedAt: QWord;
    TempPath: string;
    constructor Create(AHandle: TLibHandle; const APath: string);
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;

  { Entri di GDLLRegistry — satu per canonical path. Memegang
    ownership atas TempCopyPath (kalau DLL diload dari salinan
    private dir). Cleanup temp copy dilakukan di destructor. }
  TDLLRegistryEntry = class
  public
    Handle: TLibHandle;
    CanonicalPath: string;
    TempCopyPath: string;
    RefCount: Integer;
    LoadedAt: QWord;
    constructor Create(AHandle: TLibHandle;
                       const APath, ATempPath: string);
    destructor Destroy; override;
  end;

implementation

constructor TDLLContext.Create(AHandle: TLibHandle; const APath: string);
begin
  inherited Create;
  FRefCount := 1;
  Handle := AHandle;
  Path := APath;
  LoadedAt := GetTickCount64;
end;

destructor TDLLContext.Destroy;
begin
  // TempPath cleanup dilakukan oleh TDLLRegistryEntry — jangan di sini,
  // karena bisa double-delete kalau library di-share antar instance.
  inherited;
end;

procedure TDLLContext.Retain;
begin
  InterlockedIncrement(FRefCount);
end;

procedure TDLLContext.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

constructor TDLLRegistryEntry.Create(AHandle: TLibHandle;
  const APath, ATempPath: string);
begin
  inherited Create;
  Handle := AHandle;
  CanonicalPath := APath;
  TempCopyPath := ATempPath;
  RefCount := 1;
  LoadedAt := GetTickCount64;
end;

destructor TDLLRegistryEntry.Destroy;
begin
  // Hapus temp copy — ini satu-satunya tempat cleanup temp copy terjadi.
  if (TempCopyPath <> '') and FileExists(TempCopyPath) then
  begin
    try DeleteFile(TempCopyPath); except end;
  end;
  // ⚠️ JANGAN UnloadLibrary di sini — dlclose tidak reliable di Termux,
  // dan race-prone di Linux/macOS kalau masih ada callback aktif.
  // Biarkan OS reclaim saat process exit.
  inherited;
end;

end.