unit pascak_exception_types;

{$MODE OBJFPC}{$H+}

interface

type
  TExceptionHandler = record
    CatchIP: Integer;
    FrameIdx: Integer;
    BaseTop: Integer;
    BaseLockDepth: Integer;
    TypeName: string;
  end;

implementation

end.
