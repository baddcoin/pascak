unit pascak_test_framework;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_vm_instruction_types,
  pascak_test_context,
  pascak_test_types;

{ Registrasi native test framework (assert*/test*) ke environment engine.
  Di-wire otomatis via initialization di bawah. }
procedure InitTestFrameworkNatives(Env: TSymbolTable);

implementation

threadvar
  GTestContext: TTestContext;

var
  GTestIOLock: TCriticalSection = nil;

function EnsureTestContext: TTestContext;
begin
  if not Assigned(GTestContext) then
    GTestContext := TTestContext.Create;
  Result := GTestContext;
end;

procedure FormatAssertionError(const ATestName, AMessage: string);
begin
  if Assigned(GTestIOLock) then GTestIOLock.Acquire;
  try
    Writeln('  ✗ FAIL: ', ATestName);
    if AMessage <> '' then
      Writeln('    ', AMessage);
  finally
    if Assigned(GTestIOLock) then GTestIOLock.Release;
  end;
end;

procedure FormatAssertionPass(const ATestName: string);
begin
  // Silent pass — aktifkan dengan -dVERBOSE_TESTS untuk debug
  {$IFDEF VERBOSE_TESTS}
  if Assigned(GTestIOLock) then GTestIOLock.Acquire;
  try
    Writeln('  ✓ PASS: ', ATestName);
  finally
    if Assigned(GTestIOLock) then GTestIOLock.Release;
  end;
  {$ENDIF}
end;

function Native_AssertEqual(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Expected, Actual: TValue;
  Msg, Name: string;
  Ctx: TTestContext;
  IsEqual: Boolean;
begin
  if (Args.Count < 2) or (Args.Count > 3) then
    raise EScriptRuntimeError.Create('assertEqual(expected, actual, [msg]) butuh 2-3 argumen');

  Ctx := EnsureTestContext;
  Inc(Ctx.TotalTests);

  Expected := TValue(Args[0]);
  Actual := TValue(Args[1]);
  if Args.Count = 3 then
    Msg := TValueToString(TValue(Args[2]), False)
  else
    Msg := '';

  IsEqual := ValuesAreEqual(Expected, Actual);

  if IsEqual then
  begin
    Inc(Ctx.PassedTests);
    FormatAssertionPass('assertEqual');
  end
  else
  begin
    Inc(Ctx.FailedTests);
    Name := Format('assertEqual: expected %s, got %s',
      [TValueToString(Expected, False), TValueToString(Actual, False)]);
    if Msg <> '' then Name := Msg + ' — ' + Name;
    Ctx.LastFailure := Name;
    FormatAssertionError('assertEqual', Name);
  end;

  Result := TValue.CreateBool(IsEqual);
end;

function Native_AssertTrue(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: TValue;
  Msg: string;
  Ctx: TTestContext;
  IsTruthy: Boolean;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('assertTrue(value, [msg]) butuh 1-2 argumen');

  Ctx := EnsureTestContext;
  Inc(Ctx.TotalTests);

  V := TValue(Args[0]);
  IsTruthy := V.IsTrue;
  if Args.Count = 2 then
    Msg := TValueToString(TValue(Args[1]), False)
  else
    Msg := '';

  if IsTruthy then
  begin
    Inc(Ctx.PassedTests);
    FormatAssertionPass('assertTrue');
  end
  else
  begin
    Inc(Ctx.FailedTests);
    if Msg = '' then Msg := 'assertTrue: nilai bukan truthy';
    Ctx.LastFailure := Msg;
    FormatAssertionError('assertTrue', Msg);
  end;

  Result := TValue.CreateBool(IsTruthy);
end;

function Native_AssertFalse(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: TValue;
  Msg: string;
  Ctx: TTestContext;
  IsFalsy: Boolean;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('assertFalse(value, [msg]) butuh 1-2 argumen');

  Ctx := EnsureTestContext;
  Inc(Ctx.TotalTests);

  V := TValue(Args[0]);
  IsFalsy := not V.IsTrue;
  if Args.Count = 2 then
    Msg := TValueToString(TValue(Args[1]), False)
  else
    Msg := '';

  if IsFalsy then
  begin
    Inc(Ctx.PassedTests);
    FormatAssertionPass('assertFalse');
  end
  else
  begin
    Inc(Ctx.FailedTests);
    if Msg = '' then Msg := 'assertFalse: nilai bukan falsy';
    Ctx.LastFailure := Msg;
    FormatAssertionError('assertFalse', Msg);
  end;

  Result := TValue.CreateBool(IsFalsy);
end;

function Native_AssertThrows(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Func: TValue;
  Msg: string;
  Ctx: TTestContext;
  Threw: Boolean;
  MiniVM: TVM;
  TempChunk: TChunk;
  Res: TValue;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
    raise EScriptRuntimeError.Create('assertThrows(func, [msg]) butuh 1-2 argumen');

  Ctx := EnsureTestContext;
  Inc(Ctx.TotalTests);

  Func := TValue(Args[0]);
  if Func.DataType <> dtFunction then
    raise EScriptRuntimeError.Create('assertThrows: argumen pertama harus fungsi');

  if Args.Count = 2 then
    Msg := TValueToString(TValue(Args[1]), False)
  else
    Msg := '';

  Threw := False;
  Res := nil;

  MiniVM := TVM.Create(CallEnv.GetGlobal);
  TempChunk := TChunk.Create;
  try
    TempChunk.AddInstruction(opcConstant, TempChunk.AddConstant(Func.Clone));
    TempChunk.AddInstruction(opcCall, 0);
    TempChunk.AddInstruction(opcHalt);

    try
      Res := MiniVM.Run(TempChunk);
    except
      on E: Exception do
      begin
        Threw := True;
      end;
    end;
  finally
    if Assigned(Res) then Res.Free;
    TempChunk.Free;
    MiniVM.Free;
  end;

  if Threw then
  begin
    Inc(Ctx.PassedTests);
    FormatAssertionPass('assertThrows');
  end
  else
  begin
    Inc(Ctx.FailedTests);
    if Msg = '' then Msg := 'assertThrows: fungsi tidak throw exception';
    Ctx.LastFailure := Msg;
    FormatAssertionError('assertThrows', Msg);
  end;

  Result := TValue.CreateBool(Threw);
end;

function Native_TestBegin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TTestContext;
  SuiteName: string;
begin
  Ctx := EnsureTestContext;

  if (Args.Count >= 1) and (TValue(Args[0]).DataType = dtString) then
    SuiteName := TValue(Args[0]).StrVal
  else
    SuiteName := '<unnamed>';

  Ctx.CurrentSuite := SuiteName;
  if Assigned(GTestIOLock) then GTestIOLock.Acquire;
  try
    Writeln;
    Writeln('>>> Test Suite: ', SuiteName);
  finally
    if Assigned(GTestIOLock) then GTestIOLock.Release;
  end;

  Result := TValue.CreateNull;
end;

function Native_TestEnd(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TTestContext;
  Summary: string;
begin
  Ctx := EnsureTestContext;

  Summary := Format('<<< Suite [%s] — %d/%d passed, %d failed',
    [Ctx.CurrentSuite, Ctx.PassedTests, Ctx.TotalTests, Ctx.FailedTests]);

  if Assigned(GTestIOLock) then GTestIOLock.Acquire;
  try
    Writeln(Summary);
  finally
    if Assigned(GTestIOLock) then GTestIOLock.Release;
  end;

  Result := TValue.CreateNum(Ctx.FailedTests);
end;

function Native_TestSummary(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TTestContext;
begin
  Ctx := EnsureTestContext;
  Result := TValue.CreateNum(Ctx.FailedTests);
end;

procedure InitTestFrameworkNatives(Env: TSymbolTable);
begin
  if not Assigned(GTestIOLock) then
    GTestIOLock := TCriticalSection.Create;

  Env.DefineVar('assertEqual',  TValue.CreateNative(@Native_AssertEqual), true);
  Env.DefineVar('assertTrue',   TValue.CreateNative(@Native_AssertTrue), true);
  Env.DefineVar('assertFalse',  TValue.CreateNative(@Native_AssertFalse), true);
  Env.DefineVar('assertThrows', TValue.CreateNative(@Native_AssertThrows), true);
  Env.DefineVar('testBegin',    TValue.CreateNative(@Native_TestBegin), true);
  Env.DefineVar('testEnd',      TValue.CreateNative(@Native_TestEnd), true);
  Env.DefineVar('testSummary',  TValue.CreateNative(@Native_TestSummary), true);
end;

initialization
  pascak_engine.RegisterTestFrameworkNatives := @InitTestFrameworkNatives;

finalization
  if Assigned(GTestIOLock) then
  begin
    try GTestIOLock.Free; except end;
    GTestIOLock := nil;
  end;
  // GTestContext adalah threadvar — tidak perlu free di sini
end.