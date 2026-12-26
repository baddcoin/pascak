unit pascak_test_context;

{$MODE OBJFPC}{$H+}

interface

type
  TTestContext = class
  public
    TotalTests: Integer;
    PassedTests: Integer;
    FailedTests: Integer;
    CurrentSuite: string;
    LastFailure: string;
  end;

implementation

end.
