unit pascak_ast_function;

{$MODE OBJFPC}{$H+}

interface

uses
  pascak_ast_base,
  pascak_ast_function_types;

type
  { Function declaration node. Owns its default expressions and body. }
  TFunctionNode = class(TNode)
  public
    Name: string;
    Params: array of TParamDef;
    Body: TNode;
    IsReferenced: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

implementation

constructor TFunctionNode.Create;
begin
  inherited Create;
  IsReferenced := True;
end;

destructor TFunctionNode.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(Params) do
    if Assigned(Params[I].DefaultExpr) then
      Params[I].DefaultExpr.Free;

  if Assigned(Body) then
    Body.Free;
  inherited Destroy;
end;

end.
