unit pascak_struct_call_context;

{$MODE OBJFPC}{$H+}

interface

uses
  pascak_runtime_types,        // TFFIArgTypeArray, TFFIRetType
  pascak_native_struct_types;  // PNativeStructType

type
  { Context untuk FFI call yang melibatkan struct by-value.
    Dipakai oleh Native_DLL_FuncStruct / CallFFIStruct.
    Destructor membebaskan CifPtr (libffi prep_cif allocation). }
  TStructCallContext = class
  public
    RawFunc: Pointer;
    CifPtr: Pointer;
    RetTypeFFI: Pointer;
    ArgTypesFFI: array of Pointer;
    ArgKinds: TFFIArgTypeArray;
    RetKind: TFFIRetType;
    StructTypes: array of PNativeStructType;
    ReturnStructType: PNativeStructType;
    destructor Destroy; override;
  end;

implementation

destructor TStructCallContext.Destroy;
begin
  if Assigned(CifPtr) then
  begin
    FreeMem(CifPtr);
    CifPtr := nil;
  end;
  SetLength(ArgTypesFFI, 0);
  SetLength(ArgKinds, 0);
  SetLength(StructTypes, 0);
  inherited;
end;

end.