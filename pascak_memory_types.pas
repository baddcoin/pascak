unit pascak_memory_types;

{$MODE OBJFPC}{$H+}

interface

type
  PInlineCache = ^TInlineCache;
  TInlineCache = record
    ShapeID: PtrUInt;     // ID Unik dari Struktur Objek (Pointer ke TClassDef / TDict)
    PropIndex: Integer;   // Posisi persis (offset) properti di dalam memori/array
  end;

  PArenaBlock = ^TArenaBlock;
  TArenaBlock = record
    Next: PArenaBlock;
    Data: PByte; // Alamat awal blok arena untuk alokasi memori mentah
  end;

implementation

end.
