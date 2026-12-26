unit pascak_json;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, contnrs,
  fpjson, jsonparser,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types;

{ Convert JSON ↔ TValue — dipakai engine internal (config, file record,
  worker messages, dll) via engine's `uses pascak_json`. }
function ConvertJSONToTValue(JData: TJSONData; Depth: Integer = 0): TValue;
function ConvertTValueToJSON(Val: TValue; Visited: TList = nil; Depth: Integer = 0): TJSONData;

{ Registrasi JSON natives (jsonParse, jsonStringify, jsonPath) ke environment
  engine. Di-wire via initialization di bawah. }
procedure InitJsonNatives(Env: TSymbolTable);

implementation

{ ═══════════════════════════════════════════════════════════════
  JSON → TValue
  ═══════════════════════════════════════════════════════════════ }

function ConvertJSONToTValue(JData: TJSONData; Depth: Integer = 0): TValue;
var
  i: Integer;
  Arr: TValueList;
  DictObj: TDictValue;
  JObj: TJSONObject;
  JArr: TJSONArray;
  EvalItem: TValue;
begin
  if Depth > 100 then
    raise EScriptRuntimeError.Create('JSON Parsing Error: Batas maksimal kedalaman (100) terlampaui!');

  if not Assigned(JData) then Exit(TValue.CreateNull);

  case JData.JSONType of
    jtNumber:  Result := TValue.CreateNum(JData.AsFloat);
    jtString:  Result := TValue.CreateStr(JData.AsString);
    jtBoolean: Result := TValue.CreateBool(JData.AsBoolean);
    jtNull:    Result := TValue.CreateNull;
    jtArray:
      begin
        JArr := TJSONArray(JData);
        Arr := TValueList.Create(True);
        Arr.Retain;
        try
          for i := 0 to JArr.Count - 1 do
          begin
            EvalItem := ConvertJSONToTValue(JArr.Items[i], Depth + 1);
            try
              Arr.Add(EvalItem);
            except
              EvalItem.Free;
              raise;
            end;
          end;
          Result := TValue.CreateArray(Arr);
        finally
          Arr.Release;
        end;
      end;

    jtObject:
      begin
        JObj := TJSONObject(JData);
        DictObj := TDictValue.Create;
        try
          for i := 0 to JObj.Count - 1 do
          begin
            EvalItem := ConvertJSONToTValue(JObj.Items[i], Depth + 1);
            DictObj.SetValue(JObj.Names[i], EvalItem);
          end;
          Result := TValue.CreateDict(DictObj);
        except
          DictObj.Free;
          raise;
        end;
      end;
    else Result := TValue.CreateNull;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  TValue → JSON
  ═══════════════════════════════════════════════════════════════ }

function ConvertTValueToJSON(Val: TValue; Visited: TList = nil; Depth: Integer = 0): TJSONData;
var
  i: Integer;
  JArr: TJSONArray;
  JObj: TJSONObject;
  OwnsList: Boolean;
  TempKeys: TStringArray;
  TempVal: TValue;
  TrackPtr: Pointer;
begin
  if Depth > 100 then
    raise EScriptRuntimeError.Create('JSON Stringify Error: Kedalaman objek melampaui batas maksimal!');

  if not Assigned(Val) then Exit(TJSONNull.Create);

  OwnsList := False;
  if Visited = nil then
  begin
    Visited := TList.Create;
    OwnsList := True;
  end;

  TrackPtr := nil;

  try
    if Val.DataType in [dtArray, dtDict, dtObject] then
    begin
      if Val.DataType = dtArray then TrackPtr := Pointer(Val.ArrayVal)
      else if Val.DataType = dtDict then TrackPtr := Pointer(Val.DictVal)
      else if Val.DataType = dtObject then TrackPtr := Pointer(Val.ObjVal);

      if Assigned(TrackPtr) then
      begin
        if Visited.IndexOf(TrackPtr) <> -1 then Exit(TJSONNull.Create);
        Visited.Add(TrackPtr);
      end;
    end;

    case Val.DataType of
      dtNumeric:
        begin
          if (Frac(Val.NumVal) = 0) and
             (Val.NumVal >= -9007199254740992.0) and
             (Val.NumVal <= 9007199254740992.0) then
            Result := TJSONInt64Number.Create(Trunc(Val.NumVal))
          else
            Result := TJSONFloatNumber.Create(Val.NumVal);
        end;
      dtString:  Result := TJSONString.Create(Val.StrVal);
      dtBoolean: Result := TJSONBoolean.Create(Val.BoolVal);
      dtNull:    Result := TJSONNull.Create;
      dtArray:
        begin
          JArr := TJSONArray.Create;
          Val.ArrayVal.FLock.Acquire;
          try
            try
              for i := 0 to Val.ArrayVal.Count - 1 do
                JArr.Add(ConvertTValueToJSON(Val.ArrayVal[i], Visited, Depth + 1));
              Result := JArr;
            except
              JArr.Free;
              raise;
            end;
          finally
            Val.ArrayVal.FLock.Release;
          end;
        end;
      dtDict:
        begin
          JObj := TJSONObject.Create;
          TempKeys := Val.DictVal.GetKeys;
          try
            for i := 0 to High(TempKeys) do
            begin
              TempVal := Val.DictVal.GetValueClone(TempKeys[i]);
              try
                JObj.Add(TempKeys[i], ConvertTValueToJSON(TempVal, Visited, Depth + 1));
              finally
                TempVal.Free;
              end;
            end;
            Result := JObj;
          except
            JObj.Free;
            raise;
          end;
        end;
      else Result := TJSONNull.Create;
    end;
  finally
    if (not OwnsList) and Assigned(TrackPtr) then Visited.Remove(TrackPtr);
    if OwnsList then Visited.Free;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Natives
  ═══════════════════════════════════════════════════════════════ }

function Native_JSONParse(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  JData: TJSONData;
begin
  if Args.Count <> 1 then
    errMSG.callerror(143, 'Native_JSONParse;-', errMSG.xrow, errMSG.xcol);

  if TValue(Args[0]).DataType <> dtString then
    errMSG.callerror(143, 'Native_JSONParse;-', errMSG.xrow, errMSG.xcol);

  try
    JData := GetJSON(TValue(Args[0]).StrVal);
    if not Assigned(JData) then Exit(TValue.CreateNull);
    try
      Result := ConvertJSONToTValue(JData, 0);
    finally
      JData.Free;
    end;
  except
    on E: Exception do Result := TValue.CreateNull;
  end;
end;

function Native_JsonPath(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Current: TValue;
  Segments: TStringArray;
  i: Integer;
  Seg: string;
  Item: TValue;
  ArrIdx: Integer;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtDict) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'jsonPath(dict, "a.b.c")', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  Current := TValue(Args[0]).Clone;
  Segments := TValue(Args[1]).StrVal.Split(['.']);

  try
    for i := 0 to High(Segments) do
    begin
      Seg := Segments[i];
      if Seg = '' then Continue;
      
      { Support array index untuk segment numerik: "tags.1" → tags[1]
        Segment harus non-negative numeric. Negative → return null. }
      if Current.DataType = dtArray then
      begin
        if (Length(Seg) = 0) or not (Seg[1] in ['0'..'9']) then
        begin
          Result := TValue.CreateNull;
          Exit;
        end;
        ArrIdx := StrToIntDef(Seg, -1);
        if (ArrIdx < 0) or (ArrIdx >= Current.ArrayVal.Count) then
        begin
          Result := TValue.CreateNull;
          Exit;
        end;
        Item := Current.ArrayVal[ArrIdx].Clone;
        if not Assigned(Item) then
          Item := TValue.CreateNull;
        Current.Free;
        Current := Item;
        Continue;
      end;
      
      if Current.DataType <> dtDict then
      begin
        Result := TValue.CreateNull;
        Exit;
      end;
      
      Item := Current.DictVal.GetValueClone(Seg);      
      if not Assigned(Item) then
      begin
        Result := TValue.CreateNull;
        Exit;
      end;

      Current.Free;
      Current := Item;
    end;

    Result := Current.Clone;
  finally
    Current.Free;
  end;
end;

function Native_JSONStringify(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  JData: TJSONData;
begin
  if Args.Count <> 1 then
    errMSG.callerror(143, 'Native_JSONStringify;-', errMSG.xrow, errMSG.xcol);

  JData := ConvertTValueToJSON(TValue(Args[0]));
  try
    Result := TValue.CreateStr(JData.AsJSON);
  finally
    JData.Free;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Registration
  ═══════════════════════════════════════════════════════════════ }

procedure InitJsonNatives(Env: TSymbolTable);
begin
  Env.DefineVar('jsonParse',     TValue.CreateNative(@Native_JSONParse),     true);
  Env.DefineVar('jsonPath',      TValue.CreateNative(@Native_JsonPath),      true);
  Env.DefineVar('jsonStringify', TValue.CreateNative(@Native_JSONStringify), true);
end;

initialization
  pascak_engine.RegisterJsonNatives := @InitJsonNatives;

finalization

end.