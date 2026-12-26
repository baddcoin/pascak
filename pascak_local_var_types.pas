unit pascak_local_var_types;

{$MODE OBJFPC}{$H+}

interface

type
  TLocalVar = record
    Name: string;
    Depth: Integer;
    IsConst: Boolean;
  end;

implementation

end.
