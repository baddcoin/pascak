unit pascak_debug_types;

{$MODE OBJFPC}{$H+}

interface

type
  TDebugBreakpoint = record
    FileName: string;
    Line: Integer;
    Verified: Boolean;
  end;

implementation

end.
