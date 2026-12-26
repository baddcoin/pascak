unit pascak_ast_nodes;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, Contnrs,
  pascak_ast_base;

type
  TOpKind = (
    opAdd, opSub, opMul, opDiv, opMod, 
    opEq, opNotEq, opLess, opGreater, opLessEq, opGreaterEq,
    opAnd, opOr, opIn, opAssign, opNullCoalesce
  );
  
  TCaseBranch = record
    MatchExpr: TNode;
    Body: TNode;
  end;
  
  TDeferNode = class(TNode)
  public
    Body: TNode;
    constructor Create(ABody: TNode);
    destructor Destroy; override;
  end;

  TDictLiteralNode = class(TNode)
  public
    FKeys: TStringList;
    FValues: TNodeList;
  
    constructor Create;
    destructor Destroy; override;
    procedure AddPair(const AKey: string; AVal: TNode);
  end;

  TImportExprNode = class(TNode)
  public
    PathExpr: TNode;
    constructor Create(APathExpr: TNode);
    destructor Destroy; override;
  end;

  TTryCatchNode = class(TNode)
  public
    TryBlock: TNode;
    CatchVar: string;
    CatchTypeName: string;   // ✅ C-4: '' = wildcard
    CatchBlock: TNode;
    FinallyBlock: TNode;
    constructor Create(ATry: TNode; ACatchVar, ACatchType: string; 
                       ACatch: TNode; AFinally: TNode);
    destructor Destroy; override;
  end;

  TUnaryOpNode = class(TNode)
  public
    Op: string;  
    Expr: TNode; 
    constructor Create(AOp: string; AExpr: TNode);
    destructor Destroy; override;
  end;

  TThrowNode = class(TNode)
  public
    Expr: TNode;
    constructor Create(AExpr: TNode);
    destructor Destroy; override;
  end;

  TReturnNode = class(TNode)
    Expr: TNode; 
    constructor Create(AExpr: TNode);
    destructor Destroy; override;
  end;

  TBreakNode = class(TNode)
  end;

  TContinueNode = class(TNode)
  end;

  TArrayLiteralNode = class(TNode)
  public
    FElements: TNodeList;
    constructor Create;
    destructor Destroy; override;
    procedure AddElement(ENode: TNode);
  end;

  TArraySliceNode = class(TNode)
  public
    Target: TNode;
    StartExpr, EndExpr, StepExpr: TNode;
    constructor Create(ATarget, AStart, AEnd, AStep: TNode);
    destructor Destroy; override;
  end;

  TArrayAccessNode = class(TNode)
  public
    FTarget: TNode;      
    FIndexExpr: TNode;
    IsOptional: Boolean;
    constructor Create(ATarget, AIndex: TNode; AIsOptional: Boolean = False);
    destructor Destroy; override;
  end;

  TArrayAssignNode = class(TNode)
  public
    FTarget: TNode; 
    FIndexExpr: TNode;
    FValueExpr: TNode;
  
    FAssignOp: string;
    IsOptional: Boolean;
    constructor Create(ATarget: TNode; AIndex, AValue: TNode; AIsOptional: Boolean = False);
    destructor Destroy; override;
  end;

  TListComprehensionNode = class(TNode)
  public
    OutputExpr: TNode;     // Ekspresi yang dievaluasi dan dimasukkan ke array baru (misal: x * 2)
    VarName: string;       // Nama variabel iterator (misal: x)
    CollectionExpr: TNode; // Target yang diiterasi (Array/Dict/String)
    ConditionExpr: TNode;  // Ekspresi kondisi opsional (misal: if x > 0), bisa nil
    constructor Create(AOutput: TNode; AVarName: string; ACollection, ACond: TNode);
    destructor Destroy; override;
  end;

  TBlockNode = class(TNode)
  public
    Statements: TObjectList;
    IsScope: Boolean; // <-- WAJIB ADA
    constructor Create(AIsScope: Boolean = True); // <-- TAMBAHKAN PARAMETER INI
    destructor Destroy; override;
  end;

  TVariableNode = class(TNode)
  public
    VarName: string;
    constructor Create(AName: string);
  end;

  TVarDeclNode = class(TNode)
  public
    VarName: string;
    Expr: TNode;
    IsConst: Boolean;
    IsReferenced: Boolean;
    IsCaptured: Boolean;
    constructor Create(AName: string; AExpr: TNode; AIsConst: Boolean = False);
    destructor Destroy; override;
  end;

  TAssignmentNode = class(TNode)
  public
    TargetName: string;
    Expr: TNode;
    OpAssign: string;
    constructor Create(AName: string; AExpr: TNode);
    destructor Destroy; override; 
  end;

  TMultiAssignNode = class(TNode)
  public
    Targets: TStringList; // Menyimpan daftar variabel target (contoh: 'a', 'b')
    Expr: TNode;          // Ekspresi yang mengembalikan Array (RHS)
    constructor Create(AExpr: TNode);
    destructor Destroy; override;
  end;

  TBinaryOpNode = class(TNode)
  public
    Left, Right: TNode;
    Op: TOpKind;
    constructor Create(L: TNode; AOp: TOpKind; R: TNode);
    destructor Destroy; override; 
  end;

  TTernaryNode = class(TNode)
  public
    Condition: TNode;
    TrueBranch: TNode;
    FalseBranch: TNode;
    constructor Create(ACond, ATrue, AFalse: TNode);
    destructor Destroy; override;
  end;

  TFunctionCallNode = class(TNode)
  public
    FuncExpr: TNode; 
    Args: TObjectList;
    constructor Create(AExpr: TNode);
    destructor Destroy; override;
  end;

  TMethodCallNode = class(TNode)
  public
    Target: TNode;       
    sMethodName: string;
    Args: TObjectList;
    IsOptional: Boolean;
    constructor Create(ATarget: TNode; AMethod: string; AIsOptional: Boolean = False);
    destructor Destroy; override;
  end;

  TClassDeclNode = class(TNode)
  public
    sClassName: string;
    IsRecordType: Boolean;
    Parents: TStringList; 
    Fields: TStringList;
    Methods: TObjectList;
    IsReferenced: Boolean;
    constructor Create(AName: string; AIsRecord: Boolean = False); 
    destructor Destroy; override;
  end;

  TNewNode = class(TNode)
  public
    sClassName: string;
    Args: TObjectList; 
    constructor Create(AName: string);
    destructor Destroy; override; // Tambahan: Mencegah memory leak
  end;

  TMemberAccessNode = class(TNode)
  public
    Target: TNode;       
    MemberName: string;
    IsOptional: Boolean;
    constructor Create(ATarget: TNode; AMem: string; AIsOptional: Boolean = False);
    destructor Destroy; override;
  end;

  TMemberAssignNode = class(TNode)
  public
    Target: TNode; 
    MemberName: string;
    Expr: TNode;
    OpAssign: string;
    IsOptional: Boolean;
    constructor Create(ATarget: TNode; AMem: string; AExpr: TNode; AIsOptional: Boolean = False);
    destructor Destroy; override; 
  end;

  TForEachNode = class(TNode)
  public
    VarName: string;
    CollectionExpr, Body: TNode;
    constructor Create(AVarName: string; ACollection, ABody: TNode);
    destructor Destroy; override;
  end;

  TForNode = class(TNode)
  public
    VarName: string;
    StartExpr, EndExpr, StepExpr, Body: TNode;   // ✅ C-1: StepExpr
    IsDownto: Boolean;                            // ✅ C-1: arah
    constructor Create(AVarName: string; AStart, AEnd, AStep, ABody: TNode;
                       AIsDownto: Boolean);
    destructor Destroy; override;
  end;

  TCaseNode = class(TNode)
  public
    TargetExpr: TNode;
    Branches: array of TCaseBranch;
    ElseBranch: TNode;
    
    constructor Create(ATarget: TNode);
    destructor Destroy; override;
  end;

  TIfNode = class(TNode)
  public
    Condition: TNode;
    ThenBranch: TNode;
    ElseBranch: TNode;
    constructor Create(ACond, AThen, AElse: TNode);
    destructor Destroy; override;
  end;

  TNoOpNode = class(TNode)
  public
  end;

  TRepeatNode = class(TNode)
  public
    Condition: TNode;
    Body: TBlockNode;
    constructor Create(ABody: TBlockNode; ACond: TNode);
    destructor Destroy; override;
  end;

  TWhileNode = class(TNode)
  public
    Condition: TNode;
    Body: TNode;
    constructor Create(ACond, ABody: TNode);
    destructor Destroy; override; 
  end;

  TLockNode = class(TNode)
  public
    Body: TNode;
    constructor Create(ABody: TNode);
    destructor Destroy; override;
  end;

  TYieldNode = class(TNode)
  public
    Expr: TNode;
    constructor Create(AExpr: TNode);
    destructor Destroy; override;
  end;    
  
implementation

constructor TImportExprNode.Create(APathExpr: TNode);
begin
  PathExpr := APathExpr;
end;

destructor TImportExprNode.Destroy;
begin
  PathExpr.Free;
  inherited;
end;

constructor TDeferNode.Create(ABody: TNode);
begin
  Body := ABody;
end;

destructor TDeferNode.Destroy;
begin
  if Assigned(Body) then Body.Free;
  inherited;
end;

constructor TTryCatchNode.Create(ATry: TNode; ACatchVar, ACatchType: string;
    ACatch: TNode; AFinally: TNode);
begin
  TryBlock := ATry;
  CatchVar := ACatchVar;
  CatchTypeName := ACatchType;
  CatchBlock := ACatch;
  FinallyBlock := AFinally;
end;

destructor TTryCatchNode.Destroy; 
begin
  if Assigned(TryBlock) then TryBlock.Free;
  if Assigned(CatchBlock) then CatchBlock.Free;
  if Assigned(FinallyBlock) then FinallyBlock.Free;
  inherited; 
end;

constructor TDictLiteralNode.Create;
begin
  FKeys := TStringList.Create;
  FValues := TNodeList.Create(True); // True = memori dikelola otomatis
end;

destructor TDictLiteralNode.Destroy;
begin
  FKeys.Free;
  FValues.Free;
  inherited;
end;

procedure TDictLiteralNode.AddPair(const AKey: string; AVal: TNode);
begin
  FKeys.Add(AKey);
  FValues.Add(AVal);
end;

constructor TUnaryOpNode.Create(AOp: string; AExpr: TNode); 
begin 
    Op   := AOp; 
    Expr := AExpr; 
end;

destructor TUnaryOpNode.Destroy; 
begin 
    Expr.Free; inherited; 
end;

constructor TThrowNode.Create(AExpr: TNode);
begin
  Expr := AExpr;
end;

destructor TThrowNode.Destroy;
begin
  if Assigned(Expr) then Expr.Free;
  inherited;
end;

constructor TReturnNode.Create(AExpr: TNode);
begin
    Expr := AExpr;
end;

destructor TReturnNode.Destroy;
begin
    if Assigned(Expr) then Expr.Free; // <-- BERSIHKAN NODE ANAK
    inherited;
end;

constructor TArrayLiteralNode.Create; 
begin 
    FElements := TNodeList.Create(True); 
end;

destructor TArrayLiteralNode.Destroy; 
begin 
    FElements.Free; inherited; 
end;

procedure TArrayLiteralNode.AddElement(ENode: TNode); 
begin 
    FElements.Add(ENode); 
end;

constructor TArraySliceNode.Create(ATarget, AStart, AEnd, AStep: TNode);
begin
  Target := ATarget;
  StartExpr := AStart;
  EndExpr := AEnd;
  StepExpr := AStep;
end;

destructor TArraySliceNode.Destroy;
begin
  if Assigned(Target) then Target.Free;
  if Assigned(StartExpr) then StartExpr.Free;
  if Assigned(EndExpr) then EndExpr.Free;
  if Assigned(StepExpr) then StepExpr.Free;
  inherited;
end;

constructor TArrayAccessNode.Create(ATarget, AIndex: TNode; AIsOptional: Boolean = False);
begin 
    FTarget := ATarget; 
    FIndexExpr := AIndex; 
    IsOptional := AIsOptional;
end;

destructor TArrayAccessNode.Destroy; 
begin 
    FTarget.Free;      
    FIndexExpr.Free; 
    inherited; 
end;

constructor TArrayAssignNode.Create(ATarget: TNode; AIndex, AValue: TNode; AIsOptional: Boolean = False);
begin 
    FTarget := ATarget; 
    FIndexExpr := AIndex; 
    FValueExpr := AValue; 
    IsOptional := AIsOptional;
end;

destructor TArrayAssignNode.Destroy; 
begin 
  if Assigned(FTarget) then FTarget.Free;
  if Assigned(FIndexExpr) then FIndexExpr.Free; 
  if Assigned(FValueExpr) then FValueExpr.Free; 
  inherited; 
end;

constructor TListComprehensionNode.Create(AOutput: TNode; AVarName: string; ACollection, ACond: TNode);
begin
  OutputExpr := AOutput;
  VarName := AVarName;
  CollectionExpr := ACollection;
  ConditionExpr := ACond;
end;

destructor TListComprehensionNode.Destroy;
begin
  if Assigned(OutputExpr) then OutputExpr.Free;
  if Assigned(CollectionExpr) then CollectionExpr.Free;
  if Assigned(ConditionExpr) then ConditionExpr.Free;
  inherited;
end;

{ TConstSet — Hybrid const set O(1)/O(log n) }

constructor TBlockNode.Create(AIsScope: Boolean = True); 
begin 
    Statements := TObjectList.Create(True); 
    IsScope := AIsScope; // <-- SEKARANG COMPILER AKAN MENGENALI INI
end;

destructor TBlockNode.Destroy; 
begin 
    Statements.Free; inherited; 
end;

constructor TVariableNode.Create(AName: string); 
begin 
    VarName := AName; 
end;

constructor TVarDeclNode.Create(AName: string; AExpr: TNode; AIsConst: Boolean = False);
begin
    VarName := AName;
    Expr := AExpr;
    IsConst := AIsConst;
    IsReferenced := True;
    IsCaptured := False;
end;

destructor TVarDeclNode.Destroy; 
begin 
    Expr.Free; inherited; 
end;

constructor TAssignmentNode.Create(AName: string; AExpr: TNode); 
begin 
    TargetName := AName; 
    Expr := AExpr; 
end;

destructor TAssignmentNode.Destroy; 
begin 
    Expr.Free; inherited; 
end;

constructor TMultiAssignNode.Create(AExpr: TNode);
begin
  Targets := TStringList.Create;
  Expr := AExpr;
end;

destructor TMultiAssignNode.Destroy;
begin
  Targets.Free;
  if Assigned(Expr) then Expr.Free;
  inherited;
end;

constructor TBinaryOpNode.Create(L: TNode; AOp: TOpKind; R: TNode); 
begin 
    Left := L; 
    Op := AOp; 
    Right := R; 
end;

destructor TBinaryOpNode.Destroy; 
begin 
    Left.Free; 
    Right.Free; inherited; 
end;

constructor TTernaryNode.Create(ACond, ATrue, AFalse: TNode);
begin
  Condition := ACond;
  TrueBranch := ATrue;
  FalseBranch := AFalse;
end;

destructor TTernaryNode.Destroy;
begin
  Condition.Free;
  TrueBranch.Free;
  FalseBranch.Free;
  inherited;
end;

constructor TFunctionCallNode.Create(AExpr: TNode); 
begin 
    FuncExpr := AExpr; 
    Args := TObjectList.Create(True); 
end;

destructor TFunctionCallNode.Destroy; 
begin 
    FuncExpr.Free; // Cegah leak ekspresi
    Args.Free; 
    inherited; 
end;

constructor TMethodCallNode.Create(ATarget: TNode; AMethod: string; AIsOptional: Boolean = False);
begin
    Target := ATarget;
    sMethodName := AMethod;
    Args := TObjectList.Create(True);
    IsOptional := AIsOptional;
end;

destructor TMethodCallNode.Destroy; 
begin 
    Target.Free;       // Pembersihan
    Args.Free; 
    inherited; 
end;

constructor TClassDeclNode.Create(AName: string; AIsRecord: Boolean = False);
begin
  sClassName := AName;
  IsRecordType := AIsRecord; // Simpan pembeda
  Parents := TStringList.Create; 
  Fields := TStringList.Create;
  Methods := TObjectList.Create(true); 
  IsReferenced := True;
end;

destructor TClassDeclNode.Destroy; 
begin 
  Parents.Free; 
  Fields.Free; 
  Methods.Free; 
  inherited; 
end;

constructor TNewNode.Create(AName: string); 
begin 
    sClassName := AName; 
    Args := TObjectList.Create(True); // Kepemilikan (True) agar otomatis Free
end;

destructor TNewNode.Destroy;
begin
    Args.Free; 
    inherited;
end;

constructor TMemberAccessNode.Create(ATarget: TNode; AMem: string; AIsOptional: Boolean = False); 
begin 
    Target := ATarget; 
    MemberName := AMem; 
    IsOptional := AIsOptional;
end;

destructor TMemberAccessNode.Destroy; 
begin 
    Target.Free;       // Pembersihan
    inherited; 
end;

constructor TMemberAssignNode.Create(ATarget: TNode; AMem: string; AExpr: TNode; AIsOptional: Boolean = False);
begin
    Target := ATarget;
    MemberName := AMem;
    Expr := AExpr;
    IsOptional := AIsOptional;
end;

destructor TMemberAssignNode.Destroy; 
begin 
  if Assigned(Target) then Target.Free;
  if Assigned(Expr) then Expr.Free; 
  inherited; 
end;

constructor TForEachNode.Create(AVarName: string; ACollection, ABody: TNode);
begin
  VarName := AVarName;
  CollectionExpr := ACollection;
  Body := ABody;
end;

destructor TForEachNode.Destroy;
begin
  CollectionExpr.Free;
  Body.Free;
  inherited;
end;

constructor TForNode.Create(AVarName: string; AStart, AEnd, AStep, ABody: TNode;
  AIsDownto: Boolean);
begin
  VarName := AVarName;
  StartExpr := AStart;
  EndExpr := AEnd;
  StepExpr := AStep;
  Body := ABody;
  IsDownto := AIsDownto;
end;

destructor TForNode.Destroy;
begin
  if Assigned(StartExpr) then StartExpr.Free;
  if Assigned(EndExpr) then EndExpr.Free;
  if Assigned(StepExpr) then StepExpr.Free;
  if Assigned(Body) then Body.Free;
  inherited;
end;

constructor TWhileNode.Create(ACond, ABody: TNode); 
begin 
    Condition := ACond; 
    Body := ABody; 
end;

destructor TWhileNode.Destroy; 
begin 
    Condition.Free; 
    Body.Free; inherited; 
end;

constructor TLockNode.Create(ABody: TNode);
begin
  Body := ABody;
end;

destructor TLockNode.Destroy;
begin
  if Assigned(Body) then Body.Free; // Bersihkan node anak untuk mencegah memory leak
  inherited;
end;

constructor TRepeatNode.Create(ABody: TBlockNode; ACond: TNode);
begin
  Body := ABody;
  Condition := ACond;
end;

destructor TRepeatNode.Destroy;
begin
  Body.Free;
  Condition.Free;
  inherited;
end;

constructor TCaseNode.Create(ATarget: TNode);
begin
  TargetExpr := ATarget;
  ElseBranch := nil;
end;

destructor TCaseNode.Destroy;
var i: Integer;
begin
  TargetExpr.Free;
  for i := 0 to High(Branches) do
  begin
    Branches[i].MatchExpr.Free;
    if Assigned(Branches[i].Body) then Branches[i].Body.Free;
  end;
  if Assigned(ElseBranch) then ElseBranch.Free;
  inherited;
end;

constructor TIfNode.Create(ACond, AThen, AElse: TNode); 
begin 
    Condition := ACond; 
    ThenBranch := AThen; 
    ElseBranch := AElse; 
end;

destructor TIfNode.Destroy; 
begin 
    Condition.Free; 
    ThenBranch.Free; 
    if Assigned(ElseBranch) then 
    ElseBranch.Free; inherited; 
end;

constructor TYieldNode.Create(AExpr: TNode);
begin
  Expr := AExpr;
end;

destructor TYieldNode.Destroy;
begin
  if Assigned(Expr) then Expr.Free;
  inherited;
end;

end.
