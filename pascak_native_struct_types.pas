unit pascak_native_struct_types;

{$MODE OBJFPC}{$H+}

interface

uses
  pascak_runtime_types;

type
  PNativeBuffer = ^TNativeBuffer;
  TNativeBuffer = record
    Magic: Cardinal;
    Data: PInt64;
    Count: Integer;
    Capacity: Integer;
  end;

  TStructField = record
    Name: string;
    Kind: TStructFieldKind;
    Offset: Integer;
    Size: Integer;
    Alignment: Integer;
  end;

  PNativeStructType = ^TNativeStructType;
  TNativeStructType = record
    Magic: Cardinal;
    Name: string;
    Fields: array of TStructField;
    TotalSize: Integer;
    MaxAlignment: Integer;
    // F-3a-5b: ffi_type yang dibangun dari Fields[]
    // FFIType menunjuk ke struct ffi_type (24 byte di heap)
    // FFITypeElements menunjuk ke array ffi_type* (n+1 pointer, terminated NULL)
    FFIType: Pointer;
    FFITypeElements: Pointer;
  end;

  PNativeStructValue = ^TNativeStructValue;
  TNativeStructValue = record
    Magic: Cardinal;
    StructType: PNativeStructType;
    Data: Pointer;
  end;

implementation

end.
