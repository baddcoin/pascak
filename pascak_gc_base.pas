unit pascak_gc_base;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  pascak_runtime_types;

type
  { Base class untuk semua objek yang dikelola GC.
    Semua method abstract — implementasi konkret ada di subclass
    masing-masing (TValueList, TDictValue, TSymbolTable, TInstanceValue). }
  TGCManagedObject = class
  public
    FGCState: TGCState;
    FGCGeneration: Byte;
    FAge: Byte;
    FGCIndex: Integer;
    FRefCount: Integer;

    procedure Retain; virtual; abstract;
    procedure Release; virtual; abstract;
    procedure Mark; virtual; abstract;
    procedure ClearReferences; virtual; abstract;
  end;

implementation

end.