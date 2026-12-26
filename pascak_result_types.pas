unit pascak_result_types;

{$MODE OBJFPC}{$H+}

interface

type
  TPascakResult = record
    Success: Boolean;
    ValueType: string;
    ValueAsString: string;
    ValueAsNum: Double;
    ValueAsBool: Boolean;
    Error: string;
  end;

implementation

end.
