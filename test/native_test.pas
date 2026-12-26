program native_test;

{$MODE OBJFPC}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, pascak_engine;

var
  Failed: Integer;

function NativeAdd(const Args: TNativeValueArray): TNativeValue;
begin
  if Length(Args) < 2 then Exit(NVNull);
  Result := NVNum(Args[0].Num + Args[1].Num);
end;

function NativeGreet(const Args: TNativeValueArray): TNativeValue;
begin
  if Length(Args) < 1 then Exit(NVStr(''));
  Result := NVStr('Hello, ' + Args[0].Str + '!');
end;

function NativeIsPositive(const Args: TNativeValueArray): TNativeValue;
begin
  if Length(Args) < 1 then Exit(NVBool(False));
  Result := NVBool(Args[0].Num > 0);
end;

function NativeEcho(const Args: TNativeValueArray): TNativeValue;
begin
  if Length(Args) < 1 then Exit(NVNull);
  Result := Args[0];
end;

var
  R: TPascakResult;
begin
  Failed := 0;

  WriteLn('--- Register natives ---');
  RegisterNative('add', @NativeAdd);
  RegisterNative('greet', @NativeGreet);
  RegisterNative('isPositive', @NativeIsPositive);
  RegisterNative('echo', @NativeEcho);
  WriteLn('  done');
  WriteLn;

  WriteLn('=== Test 1: add(10, 20) ===');
  R := ExecuteEngine('begin return add(10, 20); end.');
  if R.Success and (R.ValueType = 'numeric') and (Abs(R.ValueAsNum - 30) < 0.001) then
    WriteLn('  PASS: ', R.ValueAsString)
  else
  begin
    WriteLn('  FAIL: type=', R.ValueType, ' num=', R.ValueAsNum, ' err=', R.Error);
    Inc(Failed);
  end;

  WriteLn('=== Test 2: greet("World") ===');
  R := ExecuteEngine('begin return greet("World"); end.');
  if R.Success and (R.ValueType = 'string') and (R.ValueAsString = 'Hello, World!') then
    WriteLn('  PASS: ', R.ValueAsString)
  else
  begin
    WriteLn('  FAIL: type=', R.ValueType, ' str=', R.ValueAsString, ' err=', R.Error);
    Inc(Failed);
  end;

  WriteLn('=== Test 3: isPositive(42) ===');
  R := ExecuteEngine('begin return isPositive(42); end.');
  if R.Success and (R.ValueType = 'boolean') and R.ValueAsBool then
    WriteLn('  PASS: true')
  else
  begin
    WriteLn('  FAIL: type=', R.ValueType, ' err=', R.Error);
    Inc(Failed);
  end;

  WriteLn('=== Test 4: echo("roundtrip") ===');
  R := ExecuteEngine('begin return echo("roundtrip"); end.');
  if R.Success and (R.ValueType = 'string') and (R.ValueAsString = 'roundtrip') then
    WriteLn('  PASS: ', R.ValueAsString)
  else
  begin
    WriteLn('  FAIL: type=', R.ValueType, ' str=', R.ValueAsString, ' err=', R.Error);
    Inc(Failed);
  end;

  WriteLn('=== Test 5: script-side loop calling native ===');
  R := ExecuteEngine(
    'begin' + #10 +
    '  var total := 0;' + #10 +
    '  var i := 0;' + #10 +
    '  for i := 1 to 5 do' + #10 +
    '    total := total + add(i, i);' + #10 +
    '  return total;' + #10 +
    'end.');
  if R.Success and (Abs(R.ValueAsNum - 30) < 0.001) then
    WriteLn('  PASS: ', R.ValueAsString)
  else
  begin
    WriteLn('  FAIL: type=', R.ValueType, ' num=', R.ValueAsNum, ' err=', R.Error);
    Inc(Failed);
  end;

  WriteLn('=== Test 6: existing tests still pass ===');
  R := ExecuteEngine('begin return 6 * 7; end.');
  if R.Success and (Abs(R.ValueAsNum - 42) < 0.001) then
    WriteLn('  PASS: 42')
  else
  begin
    WriteLn('  FAIL: ', R.Error);
    Inc(Failed);
  end;

  WriteLn;
  if Failed = 0 then
  begin
    WriteLn('=== ALL PASS ===');
    Halt(0);
  end
  else
  begin
    WriteLn('=== ', Failed, ' FAILED ===');
    Halt(1);
  end;
end.
