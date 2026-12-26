unit pascak_ast_base;

{$MODE OBJFPC}{$H+}

interface

uses
  fgl;

type
  { Base class for every Pascak syntax-tree node. }
  TNode = class
  public
    Line, Col: Integer;
    destructor Destroy; override;
  end;

  { Owned list of AST nodes. }
  TNodeList = specialize TFPGObjectList<TNode>;

implementation

destructor TNode.Destroy;
begin
  inherited Destroy;
end;

end.
