unit pascak_ast_function_types;

{$MODE OBJFPC}{$H+}

interface

uses
  pascak_ast_base,
  pascak_runtime_types;

type
  { Shared semantic type tags used by AST and runtime declarations. }
  { Canonical TDataType lives in pascak_runtime_types. Alias here to keep
    single source of truth — ast_function_types.TDataType and
    runtime_types.TDataType are now the same type. }
  TDataType = pascak_runtime_types.TDataType;

  { Function parameter descriptor. DefaultExpr is owned by its TFunctionNode. }
  TParamDef = record
    Name: string;
    DataType: TDataType;
    DefaultExpr: TNode;
  end;

implementation

end.
