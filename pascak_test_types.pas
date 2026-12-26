unit pascak_test_types;

{$MODE OBJFPC}{$H+}

interface

type
  TTestResult = record
    Path: string;
    Status: Integer;   // 0=pass, 1=fail, 2=skip
    Duration: QWord;
    Output: RawByteString;
  end;

  TTestResultArray = array of TTestResult;

implementation

end.
