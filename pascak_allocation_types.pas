unit pascak_allocation_types;

{$MODE OBJFPC}{$H+}

interface

type
  TAllocationRecord = record
    Ptr: Pointer;
    Size: Int64;
    TypeName: string;
    SourceLine: Integer;
    Timestamp: QWord;
  end;

implementation

end.
