unit pascak_ast_function_types;

{$MODE OBJFPC}{$H+}

interface

uses
  pascak_ast_base;

type
  { Shared semantic type tags used by AST and runtime declarations. }
  TDataType = (dtNumeric, dtString, dtBoolean, dtObject, dtArray, dtFunction,
               dtNative, dtClassDef, dtNull, dtDict, dtPointer, dtDLLHandle);

  { Function parameter descriptor. DefaultExpr is owned by its TFunctionNode. }
  TParamDef = record
    Name: string;
    DataType: TDataType;
    DefaultExpr: TNode;
  end;

implementation

end.
