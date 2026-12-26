unit pascak_lint_types;

{$MODE OBJFPC}{$H+}

interface

type
  TLintVar = class
  public
    Name: string;
    Line, Col: Integer;
    Used: Boolean;
    IsParam: Boolean;
    IsConst: Boolean;
    IsFunction: Boolean;
  end;

implementation

end.
