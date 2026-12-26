unit pascak_string;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, Classes, Contnrs, StrUtils,
  regexpr,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_engine_constants;

{ Registrasi string natives (len, str, copy, pos, val, upper, lower,
  trim, replace, toInteger, toFloat, toString, regExMatch, regExReplace)
  ke environment engine. Di-wire via initialization di bawah. }
procedure InitStringNatives(Env: TSymbolTable);

implementation

function Native_Copy(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  S, ResStr: string;
  Idx, Cnt: Integer;
begin
  if (Args.Count <> 3) or (TValue(Args[0]).DataType <> dtString) or 
     (TValue(Args[1]).DataType <> dtNumeric) or (TValue(Args[2]).DataType <> dtNumeric) then
    raise Exception.Create('Error: "copy" membutuhkan argumen (String, Angka, Angka).');
    
  S := TValue(Args[0]).StrVal;
  Idx := Trunc(TValue(Args[1]).NumVal) + 1; 
  Cnt := Trunc(TValue(Args[2]).NumVal);
  
  if Cnt > strMax then
    raise EScriptRuntimeError.Create('VM Security Error: Jumlah karakter pada "copy" melampaui batas!');
  
  if Cnt < 0 then Cnt := 0;
  if Idx < 1 then Idx := 1;
  
  ResStr := Copy(S, Idx, Cnt);
  Result := TValue.CreateStr(ResStr);
end;

function Native_Pos(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or (TValue(Args[1]).DataType <> dtString) then
    raise Exception.Create('Error: "pos" membutuhkan argumen (String_Dicari, String_Target).');
  Result := TValue.CreateNum(Pos(TValue(Args[0]).StrVal, TValue(Args[1]).StrVal));
end;

function Native_Val(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Num: Double;
  Code: Integer;
begin
  if (Args.Count <> 1) then
    raise Exception.Create('Error: "val" membutuhkan tepat 1 argumen String.');
    
  if TValue(Args[0]).DataType = dtNumeric then Exit(TValue(Args[0]).Clone); 
  
  try
    Val(TValue(Args[0]).StrVal, Num, Code);
    if Code <> 0 then Result := TValue.CreateNull 
    else Result := TValue.CreateNum(Num);
  except
    on E: EMathError do Result := TValue.CreateNull; 
  end;
end;

function Native_Upper(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise Exception.Create('Error: "upper" membutuhkan 1 argumen String.');
  Result := TValue.CreateStr(UpperCase(TValue(Args[0]).StrVal));
end;

function Native_Lower(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise Exception.Create('Error: "lower" membutuhkan 1 argumen String.');
  Result := TValue.CreateStr(LowerCase(TValue(Args[0]).StrVal));
end;

function Native_Trim(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise Exception.Create('Error: "trim" membutuhkan 1 argumen String.');
  Result := TValue.CreateStr(Trim(TValue(Args[0]).StrVal));
end;

function Native_Replace(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Source, OldStr, NewStr, ResStr: string;
  EstLength, DiffLen, MatchCount: Int64;
  ScanIdx: Integer;
begin
  if (Args.Count <> 3) or (TValue(Args[0]).DataType <> dtString) or 
       (TValue(Args[1]).DataType <> dtString) or (TValue(Args[2]).DataType <> dtString) then
      raise Exception.Create('Error: "replace" membutuhkan 3 argumen (Source, Old, New).');
  
  Source := TValue(Args[0]).StrVal;
  OldStr := TValue(Args[1]).StrVal;
  NewStr := TValue(Args[2]).StrVal;
  
  if Length(OldStr) = 0 then Exit(TValue.CreateStr(Source));

  if Length(NewStr) > Length(OldStr) then
  begin
    MatchCount := 0;
    ScanIdx := Pos(OldStr, Source);
    while ScanIdx > 0 do
    begin
      Inc(MatchCount);
      ScanIdx := PosEx(OldStr, Source, ScanIdx + Length(OldStr));
    end;

    DiffLen := Int64(Length(NewStr)) - Int64(Length(OldStr));
    EstLength := Int64(Length(Source)) + (MatchCount * DiffLen);
                 
    if EstLength > strMax then
    begin
      errMSG.callerror(40, 'Security Halt: Operasi replace melampaui batas string maksimal!', errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
  end;

  ResStr := StringReplace(Source, OldStr, NewStr, [rfReplaceAll]);
  Result := TValue.CreateStr(ResStr);
end;

function Native_Len(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Target: TValue;
  Count: Integer;
  i: Integer;
begin
  if Args.Count <> 1 then 
  begin
    errMSG.callerror(22,'Native_Len',errMSG.xrow,errMSG.xcol); 
    Exit(TValue.CreateNull);
  end;

  Target := TValue(Args[0]);
  if Target.DataType = dtString then
  begin
    { Count UTF-8 characters }
    Count := 0;
    i := 1;
    while i <= Length(Target.StrVal) do
    begin
      Inc(Count);
      if Ord(Target.StrVal[i]) < $80 then Inc(i)
      else if (Ord(Target.StrVal[i]) and $E0) = $C0 then Inc(i, 2)
      else if (Ord(Target.StrVal[i]) and $F0) = $E0 then Inc(i, 3)
      else if (Ord(Target.StrVal[i]) and $F8) = $F0 then Inc(i, 4)
      else Inc(i);
    end;
    Result := TValue.CreateNum(Count);
  end
  else if Target.DataType = dtArray then
  begin
    Target.ArrayVal.FLock.Acquire; 
    try Result := TValue.CreateNum(Target.ArrayVal.Count);
    finally Target.ArrayVal.FLock.Release; end;
  end else 
  begin
    errMSG.callerror(23,'Native_Len',errMSG.xrow,errMSG.xcol); 
    Result := TValue.CreateNull;
  end;
end;

function Native_Str(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Target: TValue;
  LFS: TFormatSettings;
begin
  if Args.Count <> 1 then
  begin
    errMSG.callerror(24,'Native_str',errMSG.xrow,errMSG.xcol); 
    Exit(TValue.CreateNull);
  end;
  
  LFS := DefaultFormatSettings;
  LFS.DecimalSeparator := '.'; 

  Target := TValue(Args[0]);
  case Target.DataType of
    dtNumeric: Result := TValue.CreateStr(FloatToStr(Target.NumVal, LFS)); 
    dtBoolean: Result := TValue.CreateStr(BoolToStr(Target.BoolVal, 'true', 'false'));
    dtString: Result := TValue.CreateStr(Target.StrVal);
  else
    Result := TValue.CreateStr('[Object]');
  end;
end;

function Native_ToInteger(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: TValue;
  fs: TFormatSettings;
  TempFloat: Double;
  SafeInt: Int64;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('toInteger() membutuhkan tepat 1 argumen');
  V := TValue(Args[0]);
  
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';

  try
    if V.DataType = dtNumeric then 
    begin
      SafeInt := Trunc(V.NumVal);
      Result := TValue.CreateNum(SafeInt);
    end
    else if V.DataType = dtString then 
    begin
      TempFloat := StrToFloatDef(V.StrVal, 0.0, fs);
      SafeInt := Trunc(TempFloat);
      Result := TValue.CreateNum(SafeInt);
    end
    else if V.DataType = dtBoolean then 
    begin
      if V.BoolVal then Result := TValue.CreateNum(1) else Result := TValue.CreateNum(0);
    end
    else 
      Result := TValue.CreateNum(0);
  except
    on E: EMathError do 
      Result := TValue.CreateNum(0);
  end;
end;

function Native_ToFloat(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: TValue;
  fs: TFormatSettings;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('toFloat() membutuhkan tepat 1 argumen');
  V := TValue(Args[0]);
  
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';

  if V.DataType = dtNumeric then 
    Result := TValue.CreateNum(V.NumVal)
  else if V.DataType = dtString then 
    Result := TValue.CreateNum(StrToFloatDef(V.StrVal, 0.0, fs))
  else if V.DataType = dtBoolean then 
  begin
    if V.BoolVal then Result := TValue.CreateNum(1.0) else Result := TValue.CreateNum(0.0);
  end
  else 
    Result := TValue.CreateNum(0.0);
end;

function Native_ToString(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: TValue;
  NumFormat: TFormatSettings;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('toString() membutuhkan tepat 1 argumen');
  V := TValue(Args[0]);
  
  NumFormat := DefaultFormatSettings;
  NumFormat.DecimalSeparator := '.';

  case V.DataType of
    dtString:   Result := TValue.CreateStr(V.StrVal);
    dtNumeric:  Result := TValue.CreateStr(FloatToStr(V.NumVal, NumFormat));
    dtBoolean:  Result := TValue.CreateStr(BoolToStr(V.BoolVal, 'true', 'false'));
    dtNull:     Result := TValue.CreateStr('null');
    dtArray:    Result := TValue.CreateStr('[array]');
    dtObject:   Result := TValue.CreateStr('[object]');
    dtDict:     Result := TValue.CreateStr('[dictionary]');
    dtFunction: Result := TValue.CreateStr('[function]');
    dtNative:   Result := TValue.CreateStr('[native_function]');
    dtClassDef: Result := TValue.CreateStr('[class_definition]');
    dtPointer:  Result := TValue.CreateStr('[pointer]');
    dtDLLHandle:Result := TValue.CreateStr('[dll]');
    else        Result := TValue.CreateStr('[unknown]');
  end;
end;

function Native_RegExMatch(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Regex: TRegExpr;
  Pattern, TextTarget: string;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or (TValue(Args[1]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('Fungsi regExMatch(pattern, text) membutuhkan 2 argumen string.');
    
  Pattern := TValue(Args[0]).StrVal;
  TextTarget := TValue(Args[1]).StrVal;
  
  Regex := TRegExpr.Create;
  try
    try
      Regex.Expression := Pattern; 
      Result := TValue.CreateBool(Regex.Exec(TextTarget));
    except
      on E: Exception do raise EScriptRuntimeError.Create('RegEx Syntax Error: ' + E.Message);
    end;
  finally
    Regex.Free;
  end;
end;

function Native_RegExReplace(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Regex: TRegExpr;
  Pattern, TextTarget, ReplaceWith, ResStr: string;
begin
  if (Args.Count <> 3) or (TValue(Args[0]).DataType <> dtString) or 
     (TValue(Args[1]).DataType <> dtString) or (TValue(Args[2]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('Fungsi regExReplace(pattern, target, replaceWith) membutuhkan 3 argumen string.');
    
  Pattern := TValue(Args[0]).StrVal;
  TextTarget := TValue(Args[1]).StrVal;
  ReplaceWith := TValue(Args[2]).StrVal;
  
  Regex := TRegExpr.Create;
  try
    try
      Regex.Expression := Pattern;
      ResStr := Regex.Replace(TextTarget, ReplaceWith, True);
    except
      on E: Exception do raise EScriptRuntimeError.Create('RegEx Execution Error: ' + E.Message);
    end;
    
    if Length(ResStr) > strMax then
      raise EScriptRuntimeError.Create('Security Error: Hasil regExReplace melampaui batas string memori maksimal!');
      
    Result := TValue.CreateStr(ResStr);
  finally
    Regex.Free;
  end;
end;

procedure InitStringNatives(Env: TSymbolTable);
var
  GEnvv: TSymbolTable;
begin
  GEnvv := Env;

  GEnvv.DefineVar('len', TValue.CreateNative(@Native_Len), true);
  GEnvv.DefineVar('str', TValue.CreateNative(@Native_Str), true);
  GEnvv.DefineVar('copy', TValue.CreateNative(@Native_Copy), true);
  GEnvv.DefineVar('pos', TValue.CreateNative(@Native_Pos), true);
  GEnvv.DefineVar('val', TValue.CreateNative(@Native_Val), true);
  GEnvv.DefineVar('upper', TValue.CreateNative(@Native_Upper), true);
  GEnvv.DefineVar('lower', TValue.CreateNative(@Native_Lower), true);
  GEnvv.DefineVar('trim', TValue.CreateNative(@Native_Trim), true);
  GEnvv.DefineVar('replace', TValue.CreateNative(@Native_Replace), true);
  GEnvv.DefineVar('toInteger', TValue.CreateNative(@Native_ToInteger), true);
  GEnvv.DefineVar('toFloat', TValue.CreateNative(@Native_ToFloat), true);
  GEnvv.DefineVar('toString', TValue.CreateNative(@Native_ToString), true);
  GEnvv.DefineVar('regExMatch', TValue.CreateNative(@Native_RegExMatch), true);
  GEnvv.DefineVar('regExReplace', TValue.CreateNative(@Native_RegExReplace), true);
end;

initialization
  pascak_engine.RegisterStringNatives := @InitStringNatives;

finalization

end.