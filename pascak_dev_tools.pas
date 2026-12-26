unit pascak_dev_tools;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, contnrs, syncobjs,
  StrUtils,
  {$IFDEF UNIX} BaseUnix, {$ENDIF}
  {$IFDEF WINDOWS} Windows, {$ENDIF}
  fpjson, jsonparser, 
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_lexer,
  pascak_lint_types,
  pascak_formatter,
  pascak_ast_base,
  pascak_ast_nodes,
  pascak_ast_function,
  pascak_file_io_helpers,
  pascak_proc,
  pascak_test_types;

type
  TLinter = class
  public
    FIssues: TStringList;
    FScopes: TList;
    FFileName: string;
    FWarningCount: Integer;
    FErrorCount: Integer;

    procedure AddWarn(Line, Col: Integer; const Code, Msg: string);
    procedure AddErr(Line, Col: Integer; const Code, Msg: string);
    procedure PushScope;
    procedure PopScope;
    procedure DeclareVar(const Name: string; Line, Col: Integer;
      IsParam, IsConst: Boolean; AIsFunction: Boolean = False);
    procedure MarkUsed(const Name: string);
    function FindVar(const Name: string): TLintVar;

    procedure WalkStmt(Node: TNode);
    procedure WalkBlock(B: TBlockNode; IsScope: Boolean);
    procedure WalkExprList(List: TNodeList); overload;
    procedure WalkExprList(List: TObjectList); overload;

    constructor Create;
    destructor Destroy; override;
    procedure Lint(Node: TNode; const AFileName: string);
    function HasIssues: Boolean;
    function HasErrors: Boolean;
    function FormatReport: string;
  end;

  TLspServer = class
  private
    FInput: THandleStream;
    FOutput: THandleStream;
    FSequence: Integer;
    FShutdownRequested: Boolean;
    FExitRequested: Boolean;
    FDocumentURI: string;
    FDocumentText: string;
    FLock: TCriticalSection;
  
    function ReadMessage(out Msg: TJSONObject): Boolean;
    procedure WriteMessage(const JSONStr: string);
    procedure SendResponse(ReqId: TJSONData; Result: TJSONData);
    procedure SendError(ReqId: TJSONData; ErrCode: Integer; const Msg: string);
    procedure SendNotification(const Method: string; Params: TJSONObject);
  
    procedure HandleRequest(const Method: string; ReqId: TJSONData; Params: TJSONObject);
    procedure HandleInitialize(ReqId: TJSONData);
    procedure HandleShutdown(ReqId: TJSONData);
    procedure HandleDidOpen(Params: TJSONObject);
    procedure HandleDidChange(Params: TJSONObject);
    procedure HandleDidClose(Params: TJSONObject);
    procedure HandleHover(ReqId: TJSONData; Params: TJSONObject);
    procedure HandleCompletion(ReqId: TJSONData; Params: TJSONObject);
    procedure HandleSignatureHelp(ReqId: TJSONData; Params: TJSONObject);
    procedure HandleDefinition(ReqId: TJSONData; Params: TJSONObject);
    procedure RunDiagnostics;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Run;
  end;

{ CLI hook — called from RunCLI }
procedure RunLintMode(const Target: string; Strict: Boolean);
procedure RunReplHook; 
procedure RunTestHook(ScriptArg: string);   
procedure RunFormatHook(Target: string; CheckOnly: Boolean);   

implementation
const
  LSP_KEYWORDS: array[0..44] of string = (
    'begin', 'end', 'var', 'const', 'function', 'class', 'record', 'new',
    'if', 'then', 'else', 'while', 'do', 'for', 'to', 'downto', 'step',
    'in', 'repeat', 'until', 'break', 'continue', 'return', 'try', 'catch',
    'finally', 'true', 'false', 'null', 'nil', 'import', 'lambda', 'lock',
    'yield', 'defer', 'case', 'of', 'throw', 'and', 'or', 'not', 'mod',
    'elif', 'elseif', 'self'
  );

  LSP_MODULES: array[0..11] of string = (
    'sys', 'math', 'crypto', 'time', 'net', 'http',
    'ws', 'fs', 'dll', 'tls', 'native', 'hardware'
  );

  LSP_BUILTINS: array[0..37] of string = (
    'println', 'print', 'input', 'len', 'str',
    'typeOf', 'toInteger', 'toFloat', 'toString', 'isInstance', 'isArray', 'isDict',
    'push', 'pop', 'clear', 'sort', 'map', 'filter', 'reduce',
    'join', 'split', 'indexOf', 'replace', 'upper', 'lower', 'trim',
    'jsonParse', 'jsonStringify', 'jsonPath',
    'fileRead', 'fileWrite', 'fileAppend', 'fileExists', 'fileDelete',
    'eval', 'range', 'sleep',
    'runtimeStats'
  );


constructor TLinter.Create;
begin
  inherited Create;
  FIssues := TStringList.Create;
  FScopes := TList.Create;
  FFileName := '';
  FWarningCount := 0;
  FErrorCount := 0;
end;

destructor TLinter.Destroy;
var i: Integer;
begin
  for i := 0 to FScopes.Count - 1 do
  begin
    if Assigned(FScopes[i]) then
      TList(FScopes[i]).Free;
  end;
  FScopes.Free;
  FIssues.Free;
  inherited;
end; //end TLinter

constructor TLspServer.Create;
{$IFDEF WINDOWS}
var
  InHandle, OutHandle: THandle;
{$ENDIF}
begin
  inherited Create;
  {$IFDEF WINDOWS}
  InHandle := GetStdHandle(STD_INPUT_HANDLE);
  OutHandle := GetStdHandle(STD_OUTPUT_HANDLE);
  if (InHandle <> INVALID_HANDLE_VALUE) and (InHandle <> 0) then
    FInput := THandleStream.Create(InHandle);
  if (OutHandle <> INVALID_HANDLE_VALUE) and (OutHandle <> 0) then
    FOutput := THandleStream.Create(OutHandle);
  {$ELSE}
  FInput := THandleStream.Create(0);
  FOutput := THandleStream.Create(1);
  {$ENDIF}
  FSequence := 0;
  FShutdownRequested := False;
  FExitRequested := False;
  FDocumentURI := '';
  FDocumentText := '';
  FLock := TCriticalSection.Create;
end;

destructor TLspServer.Destroy;
begin
  if Assigned(FInput) then FInput.Free;
  if Assigned(FOutput) then FOutput.Free;
  if Assigned(FLock) then FLock.Free;
  inherited;
end;

function TLspServer.ReadMessage(out Msg: TJSONObject): Boolean;
var
  Header, Content: string;
  B: Byte;
  ContentLen, P, LineEnd: Integer;
  JSONData: TJSONData;
begin
  Result := False;
  Msg := nil;
  if not Assigned(FInput) then Exit;

  Header := '';
  ContentLen := 0;

  try
    while FInput.Read(B, 1) = 1 do
    begin
      Header := Header + Char(B);
      if (Length(Header) >= 4) and
         (Copy(Header, Length(Header) - 3, 4) = #13#10#13#10) then
        Break;
      if Length(Header) > 8192 then Exit;
    end;
  except
    Exit;
  end;

  if Header = '' then Exit;

  P := Pos('Content-Length:', Header);
  if P = 0 then Exit;
  Inc(P, Length('Content-Length:'));
  LineEnd := P;
  while (LineEnd <= Length(Header)) and
        (Header[LineEnd] <> #13) and
        (Header[LineEnd] <> #10) do
    Inc(LineEnd);
  ContentLen := StrToIntDef(Trim(Copy(Header, P, LineEnd - P)), 0);
  if ContentLen <= 0 then Exit;

  SetLength(Content, ContentLen);
  try
    if FInput.Read(Content[1], ContentLen) <> ContentLen then Exit;
  except
    Exit;
  end;

  JSONData := nil;
  try
    JSONData := GetJSON(Content);
  except
    Exit;
  end;

  if Assigned(JSONData) and (JSONData.JSONType = jtObject) then
  begin
    Msg := TJSONObject(JSONData);
    Result := True;
  end
  else if Assigned(JSONData) then
    JSONData.Free;
end;

procedure TLspServer.WriteMessage(const JSONStr: string);
var
  Header: string;
begin
  if not Assigned(FOutput) then Exit;
  Header := Format('Content-Length: %d'#13#10#13#10, [Length(JSONStr)]);
  FLock.Acquire;
  try
    try
      FOutput.WriteBuffer(Header[1], Length(Header));
      if JSONStr <> '' then
        FOutput.WriteBuffer(JSONStr[1], Length(JSONStr));
    except
    end;
  finally
    FLock.Release;
  end;
end;

procedure TLspServer.SendResponse(ReqId: TJSONData; Result: TJSONData);
var
  Root: TJSONObject;
  J: string;
begin
  Inc(FSequence);
  Root := TJSONObject.Create;
  try
    Root.Add('jsonrpc', '2.0');
    if Assigned(ReqId) then
      Root.Add('id', ReqId.Clone)
    else
      Root.Add('id', TJSONNull.Create);
    if Assigned(Result) then
      Root.Add('result', Result.Clone)
    else
      Root.Add('result', TJSONNull.Create);
    J := Root.AsJSON;
  finally
    Root.Free;
  end;
  WriteMessage(J);
end;

procedure TLspServer.SendError(ReqId: TJSONData; ErrCode: Integer; const Msg: string);
var
  Root, ErrObj: TJSONObject;
  J: string;
begin
  Inc(FSequence);
  Root := TJSONObject.Create;
  try
    Root.Add('jsonrpc', '2.0');
    if Assigned(ReqId) then
      Root.Add('id', ReqId.Clone)
    else
      Root.Add('id', TJSONNull.Create);
    ErrObj := TJSONObject.Create;
    ErrObj.Add('code', ErrCode);
    ErrObj.Add('message', Msg);
    Root.Add('error', ErrObj);
    J := Root.AsJSON;
  finally
    Root.Free;
  end;
  WriteMessage(J);
end;

procedure TLspServer.SendNotification(const Method: string; Params: TJSONObject);
var
  Root: TJSONObject;
  J: string;
begin
  Inc(FSequence);
  Root := TJSONObject.Create;
  try
    Root.Add('jsonrpc', '2.0');
    Root.Add('method', Method);
    if Assigned(Params) then
      Root.Add('params', Params.Clone)
    else
      Root.Add('params', TJSONNull.Create);
    J := Root.AsJSON;
  finally
    Root.Free;
  end;
  WriteMessage(J);
end;

procedure TLspServer.HandleRequest(const Method: string; ReqId: TJSONData; Params: TJSONObject);
begin
  if Method = 'initialize' then
    HandleInitialize(ReqId)
  else if Method = 'shutdown' then
    HandleShutdown(ReqId)
  else if Method = 'textDocument/hover' then
    HandleHover(ReqId, Params)
  else if Method = 'textDocument/completion' then
    HandleCompletion(ReqId, Params)
  else if Method = 'textDocument/signatureHelp' then
    HandleSignatureHelp(ReqId, Params)
  else if Method = 'textDocument/definition' then
    HandleDefinition(ReqId, Params)
  else if Method = 'textDocument/didOpen' then
    HandleDidOpen(Params)
  else if Method = 'textDocument/didChange' then
    HandleDidChange(Params)
  else if Method = 'textDocument/didClose' then
    HandleDidClose(Params)
  else if Method = 'exit' then
    FExitRequested := True
  else if (Pos('$/cancelRequest', Method) <> 1) and Assigned(ReqId) then
    SendError(ReqId, -32601, 'Method not found: ' + Method);
  // notifications (ReqId=nil) — ignore if unknown
end;

procedure TLspServer.HandleInitialize(ReqId: TJSONData);
var
  Result, Caps, ServerInfo, SyncOpts: TJSONObject;
  OffsetEnc: TJSONArray;
begin
  Result := TJSONObject.Create;
  try
    Caps := TJSONObject.Create;
    try
      // textDocumentSync = 2 (Incremental)
      Caps.Add('textDocumentSync', 2);
      Caps.Add('hoverProvider', True);
      Caps.Add('completionProvider', TJSONObject.Create(['triggerCharacters', TJSONArray.Create(['.', ':'])]));
      Caps.Add('signatureHelpProvider', TJSONObject.Create(['triggerCharacters', TJSONArray.Create(['(', ','])]));
      Caps.Add('definitionProvider', True);
      ServerInfo := TJSONObject.Create;
      ServerInfo.Add('name', 'pascak-lsp');
      ServerInfo.Add('version', '0.1.0');
      Caps.Add('serverInfo', ServerInfo);
    except
      Caps.Free;
      raise;
    end;
    Result.Add('capabilities', Caps);

    SyncOpts := TJSONObject.Create;
    SyncOpts.Add('openClose', True);
    SyncOpts.Add('change', 2);
    Result.Add('textDocumentSyncOptions', SyncOpts);

    OffsetEnc := TJSONArray.Create;
    OffsetEnc.Add('utf-16');
    Result.Add('positionEncoding', OffsetEnc);

    SendResponse(ReqId, Result);
  finally
    Result.Free;
  end;
end;

procedure TLspServer.HandleShutdown(ReqId: TJSONData);
begin
  FShutdownRequested := True;
  SendResponse(ReqId, nil);
end;

procedure TLspServer.HandleDidOpen(Params: TJSONObject);
var
  Doc: TJSONData;
  URI, Text: string;
begin
  if not Assigned(Params) then Exit;
  Doc := Params.Find('textDocument');
  if not Assigned(Doc) or (Doc.JSONType <> jtObject) then Exit;

  URI := TJSONObject(Doc).Get('uri', '');
  Text := TJSONObject(Doc).Get('text', '');
  FDocumentURI := URI;
  FDocumentText := Text;
  WriteLn(ErrOutput, '[lsp-open] URI=', URI, ' textlen=', Length(Text)); Flush(ErrOutput);
  RunDiagnostics;
end;

procedure TLspServer.HandleDidChange(Params: TJSONObject);
var
  Doc, Changes: TJSONData;
  ChangesArr: TJSONArray;
  ChangeObj: TJSONObject;
  I: Integer;
begin
  if not Assigned(Params) then Exit;
  Doc := Params.Find('textDocument');
  if Assigned(Doc) and (Doc.JSONType = jtObject) then
    FDocumentURI := TJSONObject(Doc).Get('uri', FDocumentURI);

  Changes := Params.Find('contentChanges');
  if not Assigned(Changes) or (Changes.JSONType <> jtArray) then Exit;

  ChangesArr := TJSONArray(Changes);
  for I := 0 to ChangesArr.Count - 1 do
  begin
    if ChangesArr.Items[I].JSONType = jtObject then
    begin
      ChangeObj := TJSONObject(ChangesArr.Items[I]);
      FDocumentText := ChangeObj.Get('text', FDocumentText);
    end;
  end;
  RunDiagnostics;
end;

procedure TLspServer.HandleDidClose(Params: TJSONObject);
var
  URI: string;
  N, P, DiagsArr: TJSONObject;
begin
  URI := FDocumentURI;
  N := TJSONObject.Create;
  try
    N.Add('uri', URI);
    DiagsArr := TJSONObject.Create;
    DiagsArr.Add('diagnostics', TJSONArray.Create);
    N.Add('diagnostics', TJSONArray.Create);
  except
    N.Free;
    raise;
  end;
  // Build proper notification params: {uri, diagnostics: []}
  P := TJSONObject.Create;
  try
    P.Add('uri', URI);
    P.Add('diagnostics', TJSONArray.Create);
    SendNotification('textDocument/publishDiagnostics', P);
  finally
    P.Free;
    N.Free;
  end;
  FDocumentURI := '';
  FDocumentText := '';
end;

function LspExtractWordAtPos(const Text: string; Line, Character: Integer): string;
var
  Lines: TStringArray;
  TargetLine: string;
  LineLen, StartIdx, EndIdx: Integer;
begin
  Result := '';
  Lines := Text.Split([#10]);
  if (Line < 0) or (Line >= Length(Lines)) then Exit;
  TargetLine := Lines[Line];
  // strip \r
  if (Length(TargetLine) > 0) and (TargetLine[Length(TargetLine)] = #13) then
    SetLength(TargetLine, Length(TargetLine) - 1);
  LineLen := Length(TargetLine);
  if LineLen = 0 then Exit;
  if Character < 0 then Character := 0;
  if Character >= LineLen then Character := LineLen - 1;

  // expand from character pos to word boundary
  StartIdx := Character;
  while (StartIdx > 0) and
        (TargetLine[StartIdx] in ['a'..'z','A'..'Z','0'..'9','_']) do
    Dec(StartIdx);
  if not (TargetLine[StartIdx + 1] in ['a'..'z','A'..'Z','0'..'9','_']) then
    if StartIdx + 1 <= LineLen then StartIdx := StartIdx + 1;
  EndIdx := Character;
  while (EndIdx + 1 <= LineLen) and
        (TargetLine[EndIdx + 1] in ['a'..'z','A'..'Z','0'..'9','_']) do
    Inc(EndIdx);
  if EndIdx >= StartIdx then
    Result := Copy(TargetLine, StartIdx + 1, EndIdx - StartIdx);
end;

function LspFindVarInBlock(Block: TBlockNode; const Word: string): string;
var
  I: Integer;
  Stmt: TNode;
begin
  Result := '';
  if not Assigned(Block) then Exit;
  for I := 0 to Block.Statements.Count - 1 do
  begin
    Stmt := TNode(Block.Statements[I]);
    if Stmt is TVarDeclNode then
    begin
      if TVarDeclNode(Stmt).VarName = Word then
      begin
        if TVarDeclNode(Stmt).IsConst then Exit('const')
        else Exit('variable');
      end;
    end
    else if Stmt is TFunctionNode then
    begin
      if TFunctionNode(Stmt).Name = Word then Exit('function');
    end
    else if Stmt is TClassDeclNode then
    begin
      if TClassDeclNode(Stmt).sClassName = Word then Exit('class');
    end
    else if Stmt is TBlockNode then
    begin
      Result := LspFindVarInBlock(TBlockNode(Stmt), Word);
      if Result <> '' then Exit;
    end;
  end;
end;

procedure TLspServer.HandleHover(ReqId: TJSONData; Params: TJSONObject);
var
  Doc, PosObj, Result, Contents: TJSONObject;
  RangeObj, StartPos, EndPos: TJSONObject;
  LineVal, CharVal: Integer;
  Word, TypeHint, Markdown: string;
  Lex: TLexer;
  Pars: TParser;
  Root: TBlockNode;
begin
  if not Assigned(Params) then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  Doc := TJSONObject(Params.Find('textDocument'));
  if not Assigned(Doc) then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  PosObj := TJSONObject(Params.Find('position'));
  if not Assigned(PosObj) then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  LineVal := PosObj.Get('line', 0);
  CharVal := PosObj.Get('character', 0);
  Word := LspExtractWordAtPos(FDocumentText, LineVal, CharVal);

  if Word = '' then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  TypeHint := 'identifier';
  try
    Lex := TLexer.Create(FDocumentText);
    Pars := TParser.Create(Lex);
    Root := nil;
    try
      try
        Root := Pars.ParseMainProgram;
        if Assigned(Root) and (Root is TBlockNode) then
        begin
          Word := LspFindVarInBlock(TBlockNode(Root), Word);
          if Word <> '' then
            TypeHint := Word
          else
            TypeHint := 'identifier';
          Word := LspExtractWordAtPos(FDocumentText, LineVal, CharVal);
        end;
      except
      end;
    finally
      if Assigned(Root) then Root.Free;
      if Assigned(Pars) then Pars.Free;
      if Assigned(Lex) then Lex.Free;
    end;
  except
  end;

  Markdown := '`' + Word + '` — *' + TypeHint + '*';
  Contents := TJSONObject.Create;
  try
    Contents.Add('kind', 'markdown');
    Contents.Add('value', Markdown);
  except
    Contents.Free;
    raise;
  end;

  Result := TJSONObject.Create;
  try
    Result.Add('contents', Contents);

    RangeObj := TJSONObject.Create;
    StartPos := TJSONObject.Create;
    StartPos.Add('line', LineVal);
    StartPos.Add('character', CharVal);
    EndPos := TJSONObject.Create;
    EndPos.Add('line', LineVal);
    EndPos.Add('character', CharVal + Length(Word));
    RangeObj.Add('start', StartPos);
    RangeObj.Add('end', EndPos);
    Result.Add('range', RangeObj);

    SendResponse(ReqId, Result);
  finally
    Result.Free;
  end;
end;

function LspArrayContains(const Arr: array of string; const S: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Arr) do
    if Arr[I] = S then Exit(True);
  Result := False;
end;

procedure TLspServer.HandleCompletion(ReqId: TJSONData; Params: TJSONObject);
var
  Doc, PosObj, Result: TJSONObject;
  ItemsArr: TJSONArray;
  ItemObj: TJSONObject;
  DocURI: string;
  LineVal, CharVal, I: Integer;
  Prefix, Kind: string;
  Lex: TLexer;
  Pars: TParser;
  Root: TBlockNode;
begin
  if not Assigned(Params) then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  Doc := TJSONObject(Params.Find('textDocument'));
  PosObj := TJSONObject(Params.Find('position'));
  DocURI := FDocumentURI;
  if Assigned(Doc) then
    DocURI := Doc.Get('uri', DocURI);
  LineVal := 0; CharVal := 0;
  if Assigned(PosObj) then
  begin
    LineVal := PosObj.Get('line', 0);
    CharVal := PosObj.Get('character', 0);
  end;

  Prefix := LspExtractWordAtPos(FDocumentText, LineVal, CharVal);

  ItemsArr := TJSONArray.Create;
  try
    // 1. Keywords
    for I := 0 to High(LSP_KEYWORDS) do
    begin
      if (Prefix <> '') and
         (Copy(LSP_KEYWORDS[I], 1, Length(Prefix)) <> Prefix) then Continue;
      ItemObj := TJSONObject.Create;
      ItemObj.Add('label', LSP_KEYWORDS[I]);
      ItemObj.Add('kind', 14); // Keyword
      ItemsArr.Add(ItemObj);
    end;

    // 2. Modules
    for I := 0 to High(LSP_MODULES) do
    begin
      if (Prefix <> '') and
         (Copy(LSP_MODULES[I], 1, Length(Prefix)) <> Prefix) then Continue;
      ItemObj := TJSONObject.Create;
      ItemObj.Add('label', LSP_MODULES[I]);
      ItemObj.Add('kind', 9); // Module
      ItemsArr.Add(ItemObj);
    end;

    // 3. Builtin functions
    for I := 0 to High(LSP_BUILTINS) do
    begin
      if (Prefix <> '') and
         (Copy(LSP_BUILTINS[I], 1, Length(Prefix)) <> Prefix) then Continue;
      ItemObj := TJSONObject.Create;
      ItemObj.Add('label', LSP_BUILTINS[I]);
      ItemObj.Add('kind', 3); // Function
      ItemsArr.Add(ItemObj);
    end;

    // 4. Local vars from current AST
    try
      Lex := TLexer.Create(FDocumentText);
      Pars := TParser.Create(Lex);
      Root := nil;
      try
        try
          Root := Pars.ParseMainProgram;
          if Assigned(Root) then
          begin
            // iterate top-level statements (var decl, function, class)
            for I := 0 to TBlockNode(Root).Statements.Count - 1 do
            begin
              if TNode(TBlockNode(Root).Statements[I]) is TVarDeclNode then
              begin
                Kind := TVarDeclNode(TNode(TBlockNode(Root).Statements[I])).VarName;
                if (Prefix = '') or (Copy(Kind, 1, Length(Prefix)) = Prefix) then
                begin
                  ItemObj := TJSONObject.Create;
                  ItemObj.Add('label', Kind);
                  ItemObj.Add('kind', 6); // Variable
                  if TVarDeclNode(TNode(TBlockNode(Root).Statements[I])).IsConst then
                    ItemObj.Add('detail', 'const')
                  else
                    ItemObj.Add('detail', 'var');
                  ItemsArr.Add(ItemObj);
                end;
              end
              else if TNode(TBlockNode(Root).Statements[I]) is TFunctionNode then
              begin
                Kind := TFunctionNode(TNode(TBlockNode(Root).Statements[I])).Name;
                if (Kind = '') then Continue;
                if (Prefix <> '') and (Copy(Kind, 1, Length(Prefix)) <> Prefix) then Continue;
                ItemObj := TJSONObject.Create;
                ItemObj.Add('label', Kind);
                ItemObj.Add('kind', 3); // Function
                ItemObj.Add('detail', 'function');
                ItemsArr.Add(ItemObj);
              end
              else if TNode(TBlockNode(Root).Statements[I]) is TClassDeclNode then
              begin
                Kind := TClassDeclNode(TNode(TBlockNode(Root).Statements[I])).sClassName;
                if (Prefix <> '') and (Copy(Kind, 1, Length(Prefix)) <> Prefix) then Continue;
                ItemObj := TJSONObject.Create;
                ItemObj.Add('label', Kind);
                ItemObj.Add('kind', 7); // Class
                ItemObj.Add('detail', 'class');
                ItemsArr.Add(ItemObj);
              end;
            end;
          end;
        except
        end;
      finally
        if Assigned(Root) then Root.Free;
        if Assigned(Pars) then Pars.Free;
        if Assigned(Lex) then Lex.Free;
      end;
    except
    end;

    Result := TJSONObject.Create;
    try
      Result.Add('isIncomplete', False);
      Result.Add('items', ItemsArr);
      SendResponse(ReqId, Result);
    except
      Result.Free;
      raise;
    end;
  except
    ItemsArr.Free;
    raise;
  end;
end;

function LspFindDeclLocation(Block: TBlockNode; const Word: string;
  out DeclLine, DeclCol: Integer): Boolean;
var
  I: Integer;
  Stmt: TNode;
  Line, Col: Integer;
begin
  Result := False;
  DeclLine := 0;
  DeclCol := 0;
  if not Assigned(Block) then Exit;

  for I := 0 to Block.Statements.Count - 1 do
  begin
    Stmt := TNode(Block.Statements[I]);
    if Stmt is TVarDeclNode then
    begin
      if TVarDeclNode(Stmt).VarName = Word then
      begin
        Line := TVarDeclNode(Stmt).Line;
        Col := TVarDeclNode(Stmt).Col;
        if Line > 0 then Dec(Line);
        if Col > 0 then Dec(Col) else Col := 0;
        DeclLine := Line;
        DeclCol := Col;
        Exit(True);
      end;
    end
    else if Stmt is TFunctionNode then
    begin
      if TFunctionNode(Stmt).Name = Word then
      begin
        Line := TFunctionNode(Stmt).Line;
        Col := TFunctionNode(Stmt).Col;
        if Line > 0 then Dec(Line);
        if Col > 0 then Dec(Col) else Col := 0;
        DeclLine := Line;
        DeclCol := Col;
        Exit(True);
      end;
    end
    else if Stmt is TClassDeclNode then
    begin
      if TClassDeclNode(Stmt).sClassName = Word then
      begin
        Line := TClassDeclNode(Stmt).Line;
        Col := TClassDeclNode(Stmt).Col;
        if Line > 0 then Dec(Line);
        if Col > 0 then Dec(Col) else Col := 0;
        DeclLine := Line;
        DeclCol := Col;
        Exit(True);
      end;
    end
    else if Stmt is TBlockNode then
    begin
      if LspFindDeclLocation(TBlockNode(Stmt), Word, DeclLine, DeclCol) then
        Exit(True);
    end;
  end;
end;

procedure TLspServer.HandleDefinition(ReqId: TJSONData; Params: TJSONObject);
var
  Doc, PosObj, Result, RangeObj, StartPos, EndPos: TJSONObject;
  DocURI: string;
  LineVal, CharVal, DeclLine, DeclCol: Integer;
  Word: string;
  Lex: TLexer;
  Pars: TParser;
  Root: TBlockNode;
  Found: Boolean;
begin
  if not Assigned(Params) then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  Doc := TJSONObject(Params.Find('textDocument'));
  PosObj := TJSONObject(Params.Find('position'));
  DocURI := FDocumentURI;
  if Assigned(Doc) then
    DocURI := Doc.Get('uri', DocURI);
  LineVal := 0;
  CharVal := 0;
  if Assigned(PosObj) then
  begin
    LineVal := PosObj.Get('line', 0);
    CharVal := PosObj.Get('character', 0);
  end;

  Word := LspExtractWordAtPos(FDocumentText, LineVal, CharVal);
  if Word = '' then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  Found := False;
  DeclLine := 0;
  DeclCol := 0;
  Lex := nil; Pars := nil; Root := nil;
  try
    try
      Lex := TLexer.Create(FDocumentText);
      Pars := TParser.Create(Lex);
      Root := Pars.ParseMainProgram;
      if Assigned(Root) and (Root is TBlockNode) then
        Found := LspFindDeclLocation(TBlockNode(Root), Word, DeclLine, DeclCol);
    except
    end;
  finally
    if Assigned(Root) then Root.Free;
    if Assigned(Pars) then Pars.Free;
    if Assigned(Lex) then Lex.Free;
  end;

  if not Found then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;

  Result := TJSONObject.Create;
  try
    Result.Add('uri', DocURI);
    RangeObj := TJSONObject.Create;
    StartPos := TJSONObject.Create;
    StartPos.Add('line', DeclLine);
    StartPos.Add('character', DeclCol);
    EndPos := TJSONObject.Create;
    EndPos.Add('line', DeclLine);
    EndPos.Add('character', DeclCol + Length(Word));
    RangeObj.Add('start', StartPos);
    RangeObj.Add('end', EndPos);
    Result.Add('range', RangeObj);
    SendResponse(ReqId, Result);
  finally
    Result.Free;
  end;
end;

procedure TLspServer.HandleSignatureHelp(ReqId: TJSONData; Params: TJSONObject);
var
  PosObj, Result, SigObj, ParamObj: TJSONObject;
  SigsArr, ParamsArr: TJSONArray;
  LineVal, CharVal, I, J, ParenPos, CommaCount, Depth: Integer;
  FuncName, SigLabel, ParamStr, Param, Cur: string;
  Lines: TStringList;
  P1, P2: Integer;
begin
  if not Assigned(Params) then
  begin
    SendResponse(ReqId, nil);
    Exit;
  end;
  PosObj := TJSONObject(Params.Find('position'));
  LineVal := 0; CharVal := 0;
  if Assigned(PosObj) then
  begin
    LineVal := PosObj.Get('line', 0);
    CharVal := PosObj.Get('character', 0);
  end;

  Lines := TStringList.Create;
  try
    Lines.Text := FDocumentText;
    if (LineVal < 0) or (LineVal >= Lines.Count) then
    begin
      SendResponse(ReqId, nil);
      Exit;
    end;
    Cur := Lines[LineVal];
    if CharVal > Length(Cur) then CharVal := Length(Cur);
    Cur := Copy(Cur, 1, CharVal);

    ParenPos := 0;
    Depth := 0;
    I := Length(Cur);
    while I >= 1 do
    begin
      if Cur[I] = ')' then Inc(Depth)
      else if Cur[I] = '(' then
      begin
        if Depth = 0 then
        begin
          ParenPos := I;
          Break;
        end
        else
          Dec(Depth);
      end;
      Dec(I);
    end;

    if ParenPos = 0 then
    begin
      SendResponse(ReqId, nil);
      Exit;
    end;

    I := ParenPos - 1;
    while (I >= 1) and (Cur[I] = ' ') do Dec(I);
    J := I;
    while (J >= 1) and (Cur[J] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) do Dec(J);
    FuncName := Copy(Cur, J + 1, I - J);

    if FuncName = '' then
    begin
      SendResponse(ReqId, nil);
      Exit;
    end;

    CommaCount := 0;
    Depth := 0;
    for I := ParenPos + 1 to Length(Cur) do
    begin
      if Cur[I] = '(' then Inc(Depth)
      else if Cur[I] = ')' then
      begin
        if Depth > 0 then Dec(Depth);
      end
      else if (Cur[I] = ',') and (Depth = 0) then
        Inc(CommaCount);
    end;

    SigLabel := '';
    for I := 0 to Lines.Count - 1 do
    begin
      P1 := Pos('function ' + FuncName + '(', Lines[I]);
      if P1 = 0 then P1 := Pos('function ' + FuncName + ' (', Lines[I]);
      if P1 = 0 then Continue;
      P2 := Pos('(', Copy(Lines[I], P1, Length(Lines[I])));
      if P2 = 0 then Continue;
      P2 := P1 + P2 - 1;
      J := P2 + 1;
      Depth := 1;
      while (J <= Length(Lines[I])) and (Depth > 0) do
      begin
        if Lines[I][J] = '(' then Inc(Depth)
        else if Lines[I][J] = ')' then Dec(Depth);
        if Depth > 0 then Inc(J);
      end;
      if Depth = 0 then
      begin
        SigLabel := 'function ' + FuncName + Copy(Lines[I], P2, J - P2 + 1);
        Break;
      end;
    end;

    if SigLabel = '' then
    begin
      if FuncName = 'println' then SigLabel := 'println(value, ...)'
      else if FuncName = 'print' then SigLabel := 'print(value, ...)'
      else if FuncName = 'len' then SigLabel := 'len(x)'
      else if FuncName = 'type_of' then SigLabel := 'type_of(x)'
      else if FuncName = 'str' then SigLabel := 'str(x)'
      else if FuncName = 'int' then SigLabel := 'int(x)'
      else if FuncName = 'bool' then SigLabel := 'bool(x)'
      else if FuncName = 'range' then SigLabel := 'range(start, end, step)'
      else if FuncName = 'sort' then SigLabel := 'sort(arr)'
      else if FuncName = 'sleep' then SigLabel := 'sleep(ms)'
      else
        SigLabel := FuncName + '(...)';
    end;

    P1 := Pos('(', SigLabel);
    P2 := Length(SigLabel);
    while (P2 > P1) and (SigLabel[P2] <> ')') do Dec(P2);
    if (P1 > 0) and (P2 > P1) then
      ParamStr := Copy(SigLabel, P1 + 1, P2 - P1 - 1)
    else
      ParamStr := '';

    Result := TJSONObject.Create;
    try
      SigsArr := TJSONArray.Create;
      SigObj := TJSONObject.Create;
      SigObj.Add('label', SigLabel);

      ParamsArr := TJSONArray.Create;
      if ParamStr <> '' then
      begin
        I := 1;
        while I <= Length(ParamStr) do
        begin
          J := I;
          while (J <= Length(ParamStr)) and (ParamStr[J] <> ',') do Inc(J);
          Param := Trim(Copy(ParamStr, I, J - I));
          if Param <> '' then
          begin
            ParamObj := TJSONObject.Create;
            ParamObj.Add('label', Param);
            ParamsArr.Add(ParamObj);
          end;
          I := J + 1;
        end;
      end;

      SigObj.Add('parameters', ParamsArr);
      SigsArr.Add(SigObj);

      Result.Add('signatures', SigsArr);
      Result.Add('activeSignature', 0);
      Result.Add('activeParameter', CommaCount);

      SendResponse(ReqId, Result);
    finally
      Result.Free;
    end;
  finally
    Lines.Free;
  end;
end;

procedure TLspServer.RunDiagnostics;
var
  Lex: TLexer;
  Pars: TParser;
  Root: TBlockNode;
  Linter: TLinter;
  DiagsArr: TJSONArray;
  Params, D, RangeObj, StartPos, EndPos: TJSONObject;
  I: Integer;
  Line, Col, MsgStart: Integer;
  Code, Lvl, Msg, RawLine: string;
  ColonPos, SecondColonPos: Integer;
begin
  WriteLn(ErrOutput, '[lsp-diag] uri=', FDocumentURI, ' textlen=', Length(FDocumentText));
  Flush(ErrOutput);

  if FDocumentURI = '' then Exit;

  DiagsArr := TJSONArray.Create;
  Lex := nil; Pars := nil; Root := nil; Linter := nil;
  try
    try
      Lex := TLexer.Create(FDocumentText);
      Pars := TParser.Create(Lex);
      Root := Pars.ParseMainProgram;
      WriteLn(ErrOutput, '[lsp-diag] Root assigned=', Assigned(Root));
      Flush(ErrOutput);
      
      if not Assigned(Root) then
      begin
        WriteLn(ErrOutput, '[lsp-diag] Root nil');
        Flush(ErrOutput);
      end
      else
      begin
        Linter := TLinter.Create;
        try
          Linter.Lint(Root, FDocumentURI);
          WriteLn(ErrOutput, '[lsp-diag] FIssues.Count=', Linter.FIssues.Count);
          Flush(ErrOutput);
          
          for I := 0 to Linter.FIssues.Count - 1 do
          begin
            RawLine := Linter.FIssues[I];
            WriteLn(ErrOutput, '[lsp-diag] raw[', I, ']=', RawLine);
            Flush(ErrOutput);
            
            if Trim(RawLine) = '' then Continue;

            ColonPos := Pos(':', RawLine);
            if ColonPos <= 0 then Continue;
            SecondColonPos := PosEx(':', RawLine, ColonPos + 1);
            if SecondColonPos <= 0 then Continue;

            Code := Copy(RawLine, 1, ColonPos - 1);
            Line := StrToIntDef(Copy(RawLine, ColonPos + 1, SecondColonPos - ColonPos - 1), 1) - 1;

            MsgStart := SecondColonPos + 1;
            while (MsgStart <= Length(RawLine)) and (RawLine[MsgStart] in ['0'..'9']) do
              Inc(MsgStart);
            Col := StrToIntDef(Copy(RawLine, SecondColonPos + 1, MsgStart - SecondColonPos - 1), 1) - 1;

            if Pos('warning', RawLine) > 0 then Lvl := 'warning' else Lvl := 'error';
            Msg := Trim(Copy(RawLine, MsgStart, Length(RawLine)));
            // Strip leading "warning " / "error " prefix
            if Copy(Msg, 1, 8) = 'warning ' then
              Msg := Trim(Copy(Msg, 9, Length(Msg)))
            else if Copy(Msg, 1, 6) = 'error ' then
              Msg := Trim(Copy(Msg, 7, Length(Msg)));

            D := TJSONObject.Create;
            try
              RangeObj := TJSONObject.Create;
              StartPos := TJSONObject.Create;
              StartPos.Add('line', Line);
              StartPos.Add('character', Col);
              EndPos := TJSONObject.Create;
              EndPos.Add('line', Line);
              EndPos.Add('character', Col + 1);
              RangeObj.Add('start', StartPos);
              RangeObj.Add('end', EndPos);
              D.Add('range', RangeObj);
              if Lvl = 'error' then
                D.Add('severity', 1)
              else
                D.Add('severity', 2);
              D.Add('code', Code);
              D.Add('source', 'pascak');
              D.Add('message', Msg);
              DiagsArr.Add(D);
            except
              D.Free;
              raise;
            end;
          end;
        finally
          Linter.Free;
        end;
      end;
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, '[lsp-diag] EXCEPTION: ', E.ClassName, ': ', E.Message);
        Flush(ErrOutput);
      end;
    end;
  finally
    if Assigned(Root) then Root.Free;
    if Assigned(Pars) then Pars.Free;
    if Assigned(Lex) then Lex.Free;
  end;

  WriteLn(ErrOutput, '[lsp-diag] SendNotification diags=', DiagsArr.Count);
  Flush(ErrOutput);
  
  Params := TJSONObject.Create;
  try
    Params.Add('uri', FDocumentURI);
    Params.Add('diagnostics', DiagsArr);
    SendNotification('textDocument/publishDiagnostics', Params);
  finally
    Params.Free;
  end;
end;

procedure TLspServer.Run;
var
  Msg: TJSONObject;
  Method: string;
  ReqId: TJSONData;
  Params: TJSONData;
begin
  // Ensure global state initialized (errMSG, GC lists, locks)
  EnsureGlobalsInit;
  if not Assigned(errMSG) then
    errMSG := Terror.Create;

  while (not FExitRequested) and ReadMessage(Msg) do
  begin
    try
      Method := Msg.Get('method', '');
      ReqId := Msg.Find('id');
      Params := Msg.Find('params');
      if Params is TJSONObject then
        HandleRequest(Method, ReqId, TJSONObject(Params))
      else
        HandleRequest(Method, ReqId, nil);
    finally
      Msg.Free;
    end;
    if FShutdownRequested and FExitRequested then Break;
  end;
end; //end TLspServer

procedure TLinter.AddWarn(Line, Col: Integer; const Code, Msg: string);
begin
  FIssues.Add(Code + ':' + IntToStr(Line) + ':' + IntToStr(Col) +
              ' warning ' + Msg);
  Inc(FWarningCount);
end;

procedure TLinter.AddErr(Line, Col: Integer; const Code, Msg: string);
begin
  FIssues.Add(Code + ':' + IntToStr(Line) + ':' + IntToStr(Col) +
              ' error   ' + Msg);
  Inc(FErrorCount);
end;

procedure TLinter.PushScope;
begin
  FScopes.Add(TList.Create);
end;

procedure TLinter.PopScope;
var
  i: Integer;
  Scope: TList;
  V: TLintVar;
begin
  if FScopes.Count = 0 then Exit;
  Scope := TList(FScopes[FScopes.Count - 1]);
  for i := 0 to Scope.Count - 1 do
  begin
    V := TLintVar(Scope[i]);
    if (not V.Used) and (not V.IsParam) and (not V.IsConst) then
      if V.IsFunction then
        AddWarn(V.Line, V.Col, 'W003', 'unused function ''' + V.Name + '''')
      else
        AddWarn(V.Line, V.Col, 'W001', 'unused variable ''' + V.Name + '''');
    V.Free;
  end;
  Scope.Free;
  FScopes.Delete(FScopes.Count - 1);
end;

procedure TLinter.DeclareVar(const Name: string; Line, Col: Integer;
  IsParam, IsConst: Boolean; AIsFunction: Boolean = False);
var
  Scope: TList;
  V, Existing: TLintVar;
  i: Integer;
begin
  if (Name = '') or (FScopes.Count = 0) then Exit;
  Scope := TList(FScopes[FScopes.Count - 1]);

  for i := 0 to Scope.Count - 1 do
  begin
    Existing := TLintVar(Scope[i]);
    if Existing.Name = Name then
    begin
      AddErr(Line, Col, 'E001',
        'duplicate declaration of ''' + Name + ''' ' +
        '(first at line ' + IntToStr(Existing.Line) + ')');
      Exit;
    end;
  end;

  V := TLintVar.Create;
  V.Name := Name;
  V.Line := Line;
  V.Col := Col;
  V.Used := False;
  V.IsParam := IsParam;
  V.IsConst := IsConst;
  V.IsFunction := AIsFunction;
  Scope.Add(V);
end;

function TLinter.FindVar(const Name: string): TLintVar;
var
  i, j: Integer;
  Scope: TList;
  V: TLintVar;
begin
  for i := FScopes.Count - 1 downto 0 do
  begin
    Scope := TList(FScopes[i]);
    for j := 0 to Scope.Count - 1 do
    begin
      V := TLintVar(Scope[j]);
      if V.Name = Name then Exit(V);
    end;
  end;
  Result := nil;
end;

procedure TLinter.MarkUsed(const Name: string);
var V: TLintVar;
begin
  V := FindVar(Name);
  if Assigned(V) then V.Used := True;
end;

procedure TLinter.WalkExprList(List: TNodeList);
var i: Integer;
begin
  if not Assigned(List) then Exit;
  for i := 0 to List.Count - 1 do
    WalkStmt(TNode(List[i]));
end;

procedure TLinter.WalkExprList(List: TObjectList);
var i: Integer;
begin
  if not Assigned(List) then Exit;
  for i := 0 to List.Count - 1 do
    WalkStmt(TNode(List[i]));
end;

procedure TLinter.WalkBlock(B: TBlockNode; IsScope: Boolean);
var
  i: Integer;
  Stmt: TNode;
  Reachable: Boolean;
begin
  if not Assigned(B) then Exit;
  if IsScope then PushScope;
  try
    Reachable := True;
    for i := 0 to B.Statements.Count - 1 do
    begin
      Stmt := TNode(B.Statements[i]);

      if (not Reachable) and (not (Stmt is TNoOpNode)) and
         (not (Stmt is TFunctionNode)) and (not (Stmt is TClassDeclNode)) then
        AddWarn(Stmt.Line, Stmt.Col, 'W002',
          'unreachable code after terminator');

      WalkStmt(Stmt);

      if (Stmt is TReturnNode) or (Stmt is TThrowNode) or
         (Stmt is TBreakNode) or (Stmt is TContinueNode) then
        Reachable := False;
    end;
  finally
    if IsScope then PopScope;
  end;
end;

procedure TLinter.WalkStmt(Node: TNode);
var
  i: Integer;
  Fn: TFunctionNode;
  CD: TClassDeclNode;
begin
  if Node = nil then Exit;

  // ─── Declarations ───
  if Node is TVarDeclNode then
  begin
    if Assigned(TVarDeclNode(Node).Expr) then
      WalkStmt(TVarDeclNode(Node).Expr);
    DeclareVar(TVarDeclNode(Node).VarName, Node.Line, Node.Col,
      False, TVarDeclNode(Node).IsConst);
  end
  else if Node is TFunctionNode then
  begin
    Fn := TFunctionNode(Node);
    PushScope;
    try
      for i := 0 to High(Fn.Params) do
      begin
        DeclareVar(Fn.Params[i].Name, Fn.Line, Fn.Col, True, False);
        if Assigned(Fn.Params[i].DefaultExpr) then
          WalkStmt(Fn.Params[i].DefaultExpr);
      end;
      if Assigned(Fn.Body) then
        WalkStmt(Fn.Body);
    finally
      PopScope;
    end;
    if Fn.Name <> '' then
      DeclareVar(Fn.Name, Node.Line, Node.Col, False, False, True);
  end
  else if Node is TClassDeclNode then
  begin
    CD := TClassDeclNode(Node);
    DeclareVar(CD.sClassName, Node.Line, Node.Col, False, False);
    PushScope;
    try
      DeclareVar('self', Node.Line, Node.Col, True, False);
      for i := 0 to CD.Methods.Count - 1 do
        WalkStmt(TNode(CD.Methods[i]));
    finally
      PopScope;
    end;
  end

  // ─── Block ───
  else if Node is TBlockNode then
    WalkBlock(TBlockNode(Node), TBlockNode(Node).IsScope)

  // ─── Statement types ───
  else if Node is TVariableNode then
    MarkUsed(TVariableNode(Node).VarName)

  else if Node is TAssignmentNode then
  begin
    MarkUsed(TAssignmentNode(Node).TargetName);
    WalkStmt(TAssignmentNode(Node).Expr);
  end

  else if Node is TMultiAssignNode then
  begin
    for i := 0 to TMultiAssignNode(Node).Targets.Count - 1 do
      MarkUsed(TMultiAssignNode(Node).Targets[i]);
    WalkStmt(TMultiAssignNode(Node).Expr);
  end

  else if Node is TReturnNode then
  begin
    if Assigned(TReturnNode(Node).Expr) then
      WalkStmt(TReturnNode(Node).Expr);
  end

  else if Node is TThrowNode then
  begin
    if Assigned(TThrowNode(Node).Expr) then
      WalkStmt(TThrowNode(Node).Expr);
  end

  else if Node is TIfNode then
  begin
    WalkStmt(TIfNode(Node).Condition);
    if Assigned(TIfNode(Node).ThenBranch) then
      WalkStmt(TIfNode(Node).ThenBranch);
    if Assigned(TIfNode(Node).ElseBranch) then
      WalkStmt(TIfNode(Node).ElseBranch);
  end

  else if Node is TWhileNode then
  begin
    WalkStmt(TWhileNode(Node).Condition);
    if Assigned(TWhileNode(Node).Body) then
      WalkStmt(TWhileNode(Node).Body);
  end

  else if Node is TRepeatNode then
  begin
    if Assigned(TRepeatNode(Node).Body) then
      WalkStmt(TRepeatNode(Node).Body);
    WalkStmt(TRepeatNode(Node).Condition);
  end

  else if Node is TForNode then
  begin
    WalkStmt(TForNode(Node).StartExpr);
    WalkStmt(TForNode(Node).EndExpr);
    if Assigned(TForNode(Node).StepExpr) then
      WalkStmt(TForNode(Node).StepExpr);
    PushScope;
    try
      DeclareVar(TForNode(Node).VarName, Node.Line, Node.Col, False, False);
      if Assigned(TForNode(Node).Body) then
        WalkStmt(TForNode(Node).Body);
    finally
      PopScope;
    end;
  end

  else if Node is TForEachNode then
  begin
    WalkStmt(TForEachNode(Node).CollectionExpr);
    PushScope;
    try
      DeclareVar(TForEachNode(Node).VarName, Node.Line, Node.Col, False, False);
      if Assigned(TForEachNode(Node).Body) then
        WalkStmt(TForEachNode(Node).Body);
    finally
      PopScope;
    end;
  end

  else if Node is TTryCatchNode then
  begin
    if Assigned(TTryCatchNode(Node).TryBlock) then
      WalkStmt(TTryCatchNode(Node).TryBlock);
    if Assigned(TTryCatchNode(Node).CatchBlock) then
    begin
      PushScope;
      try
        if TTryCatchNode(Node).CatchVar <> '' then
          DeclareVar(TTryCatchNode(Node).CatchVar, Node.Line, Node.Col,
            False, False);
        WalkStmt(TTryCatchNode(Node).CatchBlock);
      finally
        PopScope;
      end;
    end;
    if Assigned(TTryCatchNode(Node).FinallyBlock) then
      WalkStmt(TTryCatchNode(Node).FinallyBlock);
  end

  else if Node is TCaseNode then
  begin
    WalkStmt(TCaseNode(Node).TargetExpr);
    for i := 0 to High(TCaseNode(Node).Branches) do
    begin
      if Assigned(TCaseNode(Node).Branches[i].MatchExpr) then
        WalkStmt(TCaseNode(Node).Branches[i].MatchExpr);
      if Assigned(TCaseNode(Node).Branches[i].Body) then
        WalkStmt(TCaseNode(Node).Branches[i].Body);
    end;
    if Assigned(TCaseNode(Node).ElseBranch) then
      WalkStmt(TCaseNode(Node).ElseBranch);
  end

  else if Node is TLockNode then
  begin
    if Assigned(TLockNode(Node).Body) then
      WalkStmt(TLockNode(Node).Body);
  end

  else if Node is TDeferNode then
  begin
    if Assigned(TDeferNode(Node).Body) then
      WalkStmt(TDeferNode(Node).Body);
  end

  else if Node is TYieldNode then
  begin
    if Assigned(TYieldNode(Node).Expr) then
      WalkStmt(TYieldNode(Node).Expr);
  end

  // ─── Expressions ───
  else if Node is TBinaryOpNode then
  begin
    WalkStmt(TBinaryOpNode(Node).Left);
    WalkStmt(TBinaryOpNode(Node).Right);
  end

  else if Node is TUnaryOpNode then
  begin
    if Assigned(TUnaryOpNode(Node).Expr) then
      WalkStmt(TUnaryOpNode(Node).Expr);
  end

  else if Node is TTernaryNode then
  begin
    WalkStmt(TTernaryNode(Node).Condition);
    WalkStmt(TTernaryNode(Node).TrueBranch);
    WalkStmt(TTernaryNode(Node).FalseBranch);
  end

  else if Node is TFunctionCallNode then
  begin
    WalkStmt(TFunctionCallNode(Node).FuncExpr);
    WalkExprList(TFunctionCallNode(Node).Args);
  end

  else if Node is TMethodCallNode then
  begin
    WalkStmt(TMethodCallNode(Node).Target);
    WalkExprList(TMethodCallNode(Node).Args);
  end

  else if Node is TNewNode then
  begin
    MarkUsed(TNewNode(Node).sClassName);
    WalkExprList(TNewNode(Node).Args);
  end

  else if Node is TMemberAccessNode then
    WalkStmt(TMemberAccessNode(Node).Target)

  else if Node is TMemberAssignNode then
  begin
    WalkStmt(TMemberAssignNode(Node).Target);
    WalkStmt(TMemberAssignNode(Node).Expr);
  end

  else if Node is TArrayAccessNode then
  begin
    WalkStmt(TArrayAccessNode(Node).FTarget);
    WalkStmt(TArrayAccessNode(Node).FIndexExpr);
  end

  else if Node is TArrayAssignNode then
  begin
    WalkStmt(TArrayAssignNode(Node).FTarget);
    WalkStmt(TArrayAssignNode(Node).FIndexExpr);
    WalkStmt(TArrayAssignNode(Node).FValueExpr);
  end

  else if Node is TArrayLiteralNode then
    WalkExprList(TArrayLiteralNode(Node).FElements)

  else if Node is TArraySliceNode then
  begin
    WalkStmt(TArraySliceNode(Node).Target);
    WalkStmt(TArraySliceNode(Node).StartExpr);
    WalkStmt(TArraySliceNode(Node).EndExpr);
    WalkStmt(TArraySliceNode(Node).StepExpr);
  end

  else if Node is TDictLiteralNode then
    WalkExprList(TDictLiteralNode(Node).FValues)

  else if Node is TListComprehensionNode then
  begin
    PushScope;
    try
      DeclareVar(TListComprehensionNode(Node).VarName, Node.Line, Node.Col,
        False, False);
      WalkStmt(TListComprehensionNode(Node).CollectionExpr);
      if Assigned(TListComprehensionNode(Node).ConditionExpr) then
        WalkStmt(TListComprehensionNode(Node).ConditionExpr);
      WalkStmt(TListComprehensionNode(Node).OutputExpr);
    finally
      PopScope;
    end;
  end

  else if Node is TImportExprNode then
    WalkStmt(TImportExprNode(Node).PathExpr)

  else if Node is TLiteralNode then
  begin
    // no-op
  end
  else if Node is TNoOpNode then
  begin
    // no-op
  end;
end;

procedure TLinter.Lint(Node: TNode; const AFileName: string);
begin
  FFileName := AFileName;
  if not Assigned(Node) then Exit;
  PushScope;
  try
    WalkStmt(Node);
  finally
    PopScope;
  end;
end;

function TLinter.HasIssues: Boolean;
begin
  Result := FIssues.Count > 0;
end;

function TLinter.HasErrors: Boolean;
begin
  Result := FErrorCount > 0;
end;

function TLinter.FormatReport: string;
begin
  Result := FIssues.Text;
end;

function LintSingleFile(const Path: string; out Issues: string;
  out WarningCount, ErrorCount: Integer): Boolean;
var
  Source: string;
  Lex: TLexer;
  Pars: TParser;
  Root: TBlockNode;
  Linter: TLinter;
begin
  Result := False;
  Issues := '';
  WarningCount := 0;
  ErrorCount := 0;

  if not FmtReadFile(Path, Source) then
  begin
    Issues := 'error 0:0 cannot read file';
    Exit;
  end;

  Lex := nil; Pars := nil; Root := nil; Linter := nil;
  try
    try
      Lex := TLexer.Create(Source);
      Pars := TParser.Create(Lex);
      Root := Pars.ParseMainProgram;
    except
      on E: Exception do
      begin
        Issues := 'error 0:0 parse: ' + E.Message;
        Exit;
      end;
    end;

    if not Assigned(Root) then
    begin
      Issues := 'error 0:0 empty AST';
      Exit;
    end;

    Linter := TLinter.Create;
    try
      Linter.Lint(Root, Path);
      Issues := Linter.FormatReport;
      WarningCount := Linter.FWarningCount;
      ErrorCount := Linter.FErrorCount;
      Result := True;
    finally
      Linter.Free;
    end;
  finally
    if Assigned(Root) then Root.Free;
    if Assigned(Pars) then Pars.Free;
    if Assigned(Lex) then Lex.Free;
  end;
end;

procedure RunLintMode(const Target: string; Strict: Boolean);
var
  SR: TSearchRec;
  Files: TStringList;
  i, j: Integer;
  Issues: string;
  TotalWarn, TotalErr, FilesWithIssues: Integer;
  W, E: Integer;
  TargetPath: string;
  Lines: TStringArray;
  Ln: string;

  procedure ScanDir(const Dir: string);
  begin
    if not DirectoryExists(Dir) then Exit;
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.pas', faAnyFile, SR) = 0 then
    begin
      try
        repeat
          if (SR.Name = '.') or (SR.Name = '..') then Continue;
          if (SR.Attr and faDirectory) <> 0 then Continue;
          Files.Add(IncludeTrailingPathDelimiter(Dir) + SR.Name);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    end;
  end;

begin
  EnsureGlobalsInit;
  SetEnvVar('PASCAK_EXEC_POLICY', 'allow-all');
  if not Assigned(errMSG) then
    errMSG := Terror.Create;

  Writeln('═══ Pascak Linter ═══');
  
  if Strict then
    Writeln('Mode: --strict (warnings sebagai error)')
  else
    Writeln('Mode: lint');
  Writeln;

  Files := TStringList.Create;
  try
    TargetPath := ExpandFileName(Target);
    if DirectoryExists(TargetPath) then
      ScanDir(TargetPath)
    else if FileExists(TargetPath) then
      Files.Add(TargetPath)
    else
    begin
      Writeln('ERROR: target tidak ditemukan: ', TargetPath);
      Flush(Output);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;

    Files.Sort;

    if Files.Count = 0 then
    begin
      Writeln('Tidak ada file *.pas ditemukan.');
      Flush(Output);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;

    TotalWarn := 0; TotalErr := 0; FilesWithIssues := 0;

    for i := 0 to Files.Count - 1 do
    begin
      if not LintSingleFile(Files[i], Issues, W, E) then
      begin
        Writeln(Files[i]);
        Writeln('  ', Issues);
        Inc(TotalErr);
        Continue;
      end;

      if Issues = '' then Continue;

      Inc(FilesWithIssues);
      Inc(TotalWarn, W);
      Inc(TotalErr, E);

      Writeln(Files[i]);
      Lines := Issues.Split([#10]);
      for j := 0 to High(Lines) do
      begin
        Ln := Lines[j];
        if Ln = '' then Continue;
        Writeln('  ', Ln);
      end;
      Writeln;
    end;

    Writeln('═══ Summary ═══');
    Writeln('  Files checked   : ', Files.Count);
    Writeln('  Files w/issues  : ', FilesWithIssues);
    Writeln('  Warnings        : ', TotalWarn);
    Writeln('  Errors          : ', TotalErr);
    Writeln;

    Flush(Output);
    Flush(ErrOutput);
  
    if TotalErr > 0 then
    begin
      {$IFDEF UNIX} libc__exit(1); {$ELSE} Halt(1); {$ENDIF}
    end
    else if Strict and (TotalWarn > 0) then
    begin
      {$IFDEF UNIX} libc__exit(1); {$ELSE} Halt(1); {$ENDIF}
    end
    else if TotalWarn > 0 then
    begin
      Writeln('RESULT: warnings present (no errors)');
      {$IFDEF UNIX} libc__exit(0); {$ELSE} Halt(0); {$ENDIF}
    end
    else
    begin
      Writeln('RESULT: clean');
      {$IFDEF UNIX} libc__exit(0); {$ELSE} Halt(0); {$ENDIF}
    end;
  finally
    Files.Free;
  end;
  
end;

procedure RunLspHook;
var
  LspServer: TLspServer;
begin
  LspServer := TLspServer.Create;
  try
    LspServer.Run;
  finally
    LspServer.Free;
  end;
end;

{$IFDEF UNIX}
function StdinHasData(TimeoutMs: Integer): Boolean;
var
  FDS: TFDSet;
  TV: TTimeVal;
begin
  fpFD_ZERO(FDS);
  fpFD_SET(0, FDS);
  TV.tv_sec := TimeoutMs div 1000;
  TV.tv_usec := (TimeoutMs mod 1000) * 1000;
  Result := fpSelect(1, @FDS, nil, nil, @TV) > 0;
end;
{$ENDIF}

function ReadLineWithTick(AEngine: TPascakEngine; out ALine: string): Boolean;
begin
  ALine := '';
  while True do
  begin
    {$IFDEF UNIX}
    if StdinHasData(50) then
    {$ENDIF}
    begin
      if EOF(Input) then Exit(False);
      Readln(ALine);
      Exit(True);
    end;

    {$IFDEF UNIX}
    if Assigned(AEngine) and Assigned(AEngine.Context) and
       Assigned(AEngine.Context.EventLoop) then
    begin
      try
        AEngine.Context.EventLoop.TickOnce(AEngine.GlobalEnv);
      except
        // fail-silent — callback error tidak boleh bunuh REPL
      end;
    end;
    {$ENDIF}
  end;
end;

procedure RunReplHook;
var
  Engine: TPascakEngine;
  Line: string;
  Res: TValue;
  IsStatement: Boolean;
  Code: string;

  function IsStatementInput(const S: string): Boolean;
  var
    L, FW: string;
    j: Integer;
  begin
    L := LowerCase(S);
    if (Length(L) > 0) and (L[Length(L)] = ';') then
      Exit(True);

    j := 1;
    while (j <= Length(L)) and (L[j] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) do
      Inc(j);
    FW := Copy(L, 1, j - 1);

    Result := (FW = 'var') or (FW = 'const') or (FW = 'function') or
              (FW = 'class') or (FW = 'record') or (FW = 'if') or
              (FW = 'while') or (FW = 'for') or (FW = 'repeat') or
              (FW = 'try') or (FW = 'lock') or (FW = 'case') or
              (FW = 'begin') or (FW = 'print') or (FW = 'println') or
              (FW = 'return') or (FW = 'throw') or (FW = 'import');
  end;

begin
  Writeln('Pascak REPL v1.0 — .help for commands, .exit to quit');
  Writeln;

  EnsureGlobalsInit;

  Engine := TPascakEngine.Create;
  try
    while True do
    begin
      Write('pascak> ');
      Flush(Output);

      if not ReadLineWithTick(Engine, Line) then
      begin
        Writeln;
        Break;
      end;

      Line := Trim(Line);

      if Line = '' then Continue;

      // Special commands
      if (Line = '.exit') or (Line = '.quit') then Break;

      if Line = '.help' then
      begin
        Writeln('Commands:');
        Writeln('  .exit, .quit   — exit REPL');
        Writeln('  .help          — this message');
        Writeln('  .clear         — clear screen');
        Writeln;
        Writeln('Everything else is evaluated as Pascak code.');
        Writeln('Multi-line: put entire script on one line (use ; separator).');
        Continue;
      end;

      if Line = '.clear' then
      begin
        Write(#27'[2J'#27'[H');
        Flush(Output);
        Continue;
      end;

      // Detect statement vs expression
      IsStatement := IsStatementInput(Line);

      // Build code
      if IsStatement then
        Code := 'begin ' + Line + #10'end.'
      else
        Code := 'begin return ' + Line + '; end.';

      // Execute
      Res := nil;
      try
        try
          Res := Engine.ExecuteString(Code, '<repl>');
          if Assigned(Res) and (Res.DataType <> dtNull) then
            Writeln('=> ', TValueToString(Res, False));
        except
          on E: EScriptRuntimeError do
            Writeln('Error: ', E.Message);
          on E: EScriptFatalError do
            Writeln('Fatal: ', E.Message);
          on E: Exception do
            Writeln('Error: ', E.ClassName, ': ', E.Message);
        end;
      finally
        if Assigned(Res) then Res.Free;
      end;

      Writeln;
    end;
  finally
    Engine.Free;
  end;

  Writeln('Bye.');
end;

procedure ReadTestWhitelist(const ManifestPath: string;
  Results, SoftList: TStringList);
var
  SL: TStringList;
  i, P1, P2: Integer;
  Line, Fname: string;
begin
  if not FileExists(ManifestPath) then Exit;

  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(ManifestPath);
    except
      Exit;
    end;

    for i := 0 to SL.Count - 1 do
    begin
      Line := SL[i];

      // Check runScriptTestEx first (soft — network dependent)
      P1 := Pos('runScriptTestEx("', Line);
      if P1 > 0 then
      begin
        P1 := P1 + Length('runScriptTestEx("');
        P2 := Pos('"', Copy(Line, P1, Length(Line)));
        if P2 > 0 then
        begin
          Fname := Copy(Line, P1, P2 - 1);
          if Fname <> '' then
          begin
            Results.Add(Fname);
            SoftList.Add(Fname);
          end;
        end;
        Continue;
      end;

      // Hard test (runScriptTest)
      P1 := Pos('runScriptTest("', Line);
      if P1 > 0 then
      begin
        P1 := P1 + Length('runScriptTest("');
        P2 := Pos('"', Copy(Line, P1, Length(Line)));
        if P2 > 0 then
        begin
          Fname := Copy(Line, P1, P2 - 1);
          if Fname <> '' then
            Results.Add(Fname);
        end;
      end;
    end;
  finally
    SL.Free;
  end;
end;

procedure DiscoverTestFiles(const Dir: string;
  Results, SoftList: TStringList);
var
  ManifestPath, TestPath: string;
  Names: TStringList;
  i: Integer;
  TestDir: string;
  SR: TSearchRec;
begin
  TestDir := IncludeTrailingPathDelimiter(Dir) + 'test';
  if not DirectoryExists(TestDir) then
    TestDir := Dir;

  ManifestPath := IncludeTrailingPathDelimiter(TestDir) + 'test_all.pas';
  if FileExists(ManifestPath) then
  begin
    Names := TStringList.Create;
    try
      ReadTestWhitelist(ManifestPath, Names, SoftList);
      for i := 0 to Names.Count - 1 do
      begin
        TestPath := IncludeTrailingPathDelimiter(TestDir) + Names[i];
        if FileExists(TestPath) and IsPascakScript(TestPath) then
          Results.Add(TestPath);
      end;
    finally
      Names.Free;
    end;
    Exit;
  end;

  // Fallback flat scan
  if FindFirst(IncludeTrailingPathDelimiter(TestDir) + 'test_*.pas',
               faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then Continue;
        if (SR.Attr and faDirectory) <> 0 then Continue;
        if SameText(SR.Name, 'test_all.pas') then Continue;
        TestPath := IncludeTrailingPathDelimiter(TestDir) + SR.Name;
        if IsPascakScript(TestPath) then
          Results.Add(TestPath);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
end;

procedure RunSingleTest(const EnginePath, TestPath: string;
  out TRes: TTestResult);
var
  Stdout, Stderr: RawByteString;
  ExitCode: Integer;
  Start: QWord;
  Args: array of string;
  Tail: RawByteString;
begin
  Start := GetTickCount64;

  TRes.Path := TestPath;
  TRes.Status := 1;
  TRes.Duration := 0;
  TRes.Output := '';

  SetLength(Args, 2);
  Args[0] := '--dev';
  Args[1] := TestPath;

  if not ProcExec(EnginePath, Args, Stdout, Stderr, ExitCode, 60000) then
  begin
    TRes.Duration := GetTickCount64 - Start;
    TRes.Output := RawByteString('ProcExec failed: ' + ProcLastError);
    Exit;
  end;

  TRes.Duration := GetTickCount64 - Start;

  if Length(Stdout) > 2000 then
    Tail := Copy(Stdout, Length(Stdout) - 2000, 2000)
  else
    Tail := Stdout;
  TRes.Output := Tail;

  if ExitCode = 0 then
  begin
    if (Pos('FAIL:', Tail) > 0) or
       (Pos('SOME TESTS FAILED', Tail) > 0) then
      TRes.Status := 1
    else
      TRes.Status := 0;
    Exit;
  end;

  if (Pos('SKIP', Tail) > 0) and (Pos('FAIL:', Tail) = 0) then
  begin
    TRes.Status := 2;
    Exit;
  end;

  TRes.Status := 1;
end;

procedure RunTestHook(ScriptArg: string);
var
  BaseDir, EnginePath: string;
  Files: TStringList;
  SoftList: TStringList;
  Results: TTestResultArray;
  Passed, Failed, Skipped, i, j: Integer;
  FailedList: TStringList;
  TargetPath, FileName: string;
  Policy: TExecPolicy;
begin
  // E.5: runner butuh spawn subprocess → set policy allow-all
  SetEnvVar('PASCAK_EXEC_POLICY', 'allow-all');

  Policy := TExecPolicy.Create;
  Policy.Mode := epmAllowAll;
  ProcSetExecPolicy(Policy);
  Policy.Free;

  BaseDir := GetCurrentDir;
  EnginePath := ExpandFileName(ParamStr(0));
  if not FileExists(EnginePath) then
  begin
    Writeln('ERROR: engine binary tidak ditemukan: ', EnginePath);
    Flush(Output); Flush(ErrOutput);
    {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    Exit;
  end;

  Writeln('═══ Pascak Test Runner ═══');
  Writeln('Engine : ', EnginePath);
  Writeln;

  Files := TStringList.Create;
  SoftList := TStringList.Create;
  FailedList := TStringList.Create;
  try
    if ScriptArg <> '' then
    begin
      TargetPath := ExpandFileName(ScriptArg);
      if DirectoryExists(TargetPath) then
        DiscoverTestFiles(TargetPath, Files, SoftList)
      else if FileExists(TargetPath) then
        Files.Add(TargetPath)
      else
      begin
        Writeln('ERROR: target tidak ditemukan: ', TargetPath);
        Flush(Output);
        {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
      end;
    end
    else
    begin
      TargetPath := IncludeTrailingPathDelimiter(BaseDir) + 'test';
      if DirectoryExists(TargetPath) then
        DiscoverTestFiles(TargetPath, Files, SoftList)
      else
        DiscoverTestFiles(BaseDir, Files, SoftList);
    end;

    Files.Sort;

    if Files.Count = 0 then
    begin
      Writeln('Tidak ada file test_*.pas ditemukan.');
      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;

    Writeln('Ditemukan ', Files.Count, ' file test');
    Writeln;

    SetLength(Results, Files.Count);
    Passed := 0; Failed := 0; Skipped := 0;

    for i := 0 to Files.Count - 1 do
    begin
      FileName := ExtractFileName(Files[i]);
      Write('[', i + 1, '/', Files.Count, '] ', FileName, ' ... ');
      Flush(Output);

      RunSingleTest(EnginePath, Files[i], Results[i]);

      case Results[i].Status of
        0: begin
             Inc(Passed);
             Writeln('PASS (', Results[i].Duration, 'ms)');
           end;
        1: begin
             // Check if soft (network) — mark as skip instead of fail
             if SoftList.IndexOf(ExtractFileName(Files[i])) >= 0 then
             begin
               Inc(Skipped);
               Writeln('SOFT-SKIP (network)');
             end
             else
             begin
               Inc(Failed);
               Writeln('FAIL (', Results[i].Duration, 'ms)');
               FailedList.Add(Files[i]);
             end;
           end;
        2: begin
             Inc(Skipped);
             Writeln('SKIP');
           end;
      end;
    end;

    Writeln;
    Writeln('═══ Summary ═══');
    Writeln('  Passed  : ', Passed);
    Writeln('  Failed  : ', Failed);
    Writeln('  Skipped : ', Skipped);
    Writeln;

    if Failed > 0 then
    begin
      Writeln('Failed tests:');
      for i := 0 to FailedList.Count - 1 do
      begin
        Writeln('  x ', ExtractFileName(FailedList[i]));
        for j := 0 to Files.Count - 1 do
        begin
          if Files[j] = FailedList[i] then
          begin
            Writeln('    --- last output ---');
            Writeln('    ', StringReplace(
              string(Results[j].Output), #10, #10'    ', [rfReplaceAll]));
            Writeln('    -------------------');
            Break;
          end;
        end;
      end;
      Writeln;
      Writeln('RESULT: FAIL');

      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(1); {$ELSE} Halt(1); {$ENDIF}
    end
    else
    begin
      Writeln('RESULT: PASS');

      Flush(Output); Flush(ErrOutput);
      {$IFDEF UNIX} libc__exit(0); {$ELSE} Halt(0); {$ENDIF}
    end;
  finally
    Files.Free;
    SoftList.Free;
    FailedList.Free;
  end;
end;

procedure RunFormatHook(Target: string; CheckOnly: Boolean);
var
  SR: TSearchRec;
  Files: TStringList;
  i, Changed, Checked, Errors: Integer;
  TargetPath: string;

  procedure ScanDir(const Dir: string);
  begin
    if not DirectoryExists(Dir) then Exit;
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.pas', faAnyFile, SR) = 0 then
    begin
      try
        repeat
          if (SR.Name = '.') or (SR.Name = '..') then Continue;
          if (SR.Attr and faDirectory) <> 0 then Continue;
          Files.Add(IncludeTrailingPathDelimiter(Dir) + SR.Name);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    end;
  end;

begin
  EnsureGlobalsInit;
  SetEnvVar('PASCAK_EXEC_POLICY', 'allow-all');
  if not Assigned(errMSG) then
    errMSG := Terror.Create;

  Writeln('═══ Pascak Formatter ═══');
  if CheckOnly then
    Writeln('Mode: --check (dry-run, tidak ubah file)')
  else
    Writeln('Mode: format (in-place)');
  Writeln;

  Files := TStringList.Create;
  try
    TargetPath := ExpandFileName(Target);
    if TargetPath = '' then
      TargetPath := GetCurrentDir;

    if DirectoryExists(TargetPath) then
      ScanDir(TargetPath)
    else if FileExists(TargetPath) then
      Files.Add(TargetPath)
    else
    begin
      Writeln('ERROR: target tidak ditemukan: ', TargetPath);
      Flush(Output);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;

    Files.Sort;

    if Files.Count = 0 then
    begin
      Writeln('Tidak ada file *.pas ditemukan.');
      Flush(Output);
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;

    Changed := 0; Checked := 0; Errors := 0;

    for i := 0 to Files.Count - 1 do
      FmtProcessFile(Files[i], CheckOnly, Changed, Checked, Errors);

    Writeln;
    Writeln('═══ Summary ═══');
    Writeln('  Checked  : ', Checked);
    Writeln('  Changed  : ', Changed);
    Writeln('  Errors   : ', Errors);
    Writeln;

    Flush(Output);
    Flush(ErrOutput);

    if Errors > 0 then
    begin
      {$IFDEF UNIX} libc__exit(2); {$ELSE} Halt(2); {$ENDIF}
    end;
    if CheckOnly and (Changed > 0) then
    begin
      {$IFDEF UNIX} libc__exit(1); {$ELSE} Halt(1); {$ENDIF}
    end;
    {$IFDEF UNIX} libc__exit(0); {$ELSE} Halt(0); {$ENDIF}
  finally
    Files.Free;
  end;
end;

initialization
  pascak_engine.RunLintHook := @RunLintMode;
  pascak_engine.RunLspHook := @RunLspHook;
  pascak_engine.RunReplHook := @RunReplHook;
  pascak_engine.RunTestHook := @RunTestHook;      
  pascak_engine.RunFormatHook := @RunFormatHook;
  
finalization
  // Nothing — TLinter instances are freed by callers
end.