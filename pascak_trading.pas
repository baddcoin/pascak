unit pascak_trading;

{$MODE OBJFPC}{$H+}

interface

uses
  fgl;

type

implementation

procedure InitCryptoNativeCode(GEnvv: TSymbolTable);
begin
  GEnvv.DefineVar('cryptoCreate', TValue.CreateNative(@Native_CryptoCreate), true);
  GEnvv.DefineVar('cryptoAdd', TValue.CreateNative(@Native_CryptoAddCandle), true);
  GEnvv.DefineVar('getForecast', TValue.CreateNative(@Native_GetForecast), true);
  GEnvv.DefineVar('cryptoFree', TValue.CreateNative(@Native_CryptoFree), true);
end;

{ v1.14.1: crypto native — create series }
function Native_CryptoCreate(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Capacity: Integer;
  Series: TCryptoDataSeries;
begin
  Capacity := 2000;
  if (Args.Count > 0) and (TValue(Args[0]).DataType = dtNumeric) then
    Capacity := Trunc(TValue(Args[0]).NumVal);
  Series := TCryptoDataSeries.Create(Capacity);
  Result := TValue.CreatePtr(Pointer(Series));
end;

{ v1.14.1: crypto native — add candle }
function Native_CryptoAddCandle(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Series: TCryptoDataSeries;
begin
  if Args.Count <> 7 then
    raise EScriptRuntimeError.Create('cryptoAdd butuh 7 argumen');
  if TValue(Args[0]).DataType <> dtPointer then
    raise EScriptRuntimeError.Create('Argumen pertama cryptoAdd harus Pointer');
  Series := TCryptoDataSeries(TValue(Args[0]).PtrVal);
  if Assigned(Series) then
  begin
    Series.AddCandle(Trunc(TValue(Args[1]).NumVal),
      TValue(Args[2]).NumVal, TValue(Args[3]).NumVal,
      TValue(Args[4]).NumVal, TValue(Args[5]).NumVal,
      TValue(Args[6]).NumVal);
    Result := TValue.CreateBool(True);
  end
  else
    raise EScriptRuntimeError.Create('Pointer tidak valid.');
end;

{ v1.14.1: crypto native — get forecast }
function Native_GetForecast(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Series: TCryptoDataSeries;
  Forecast: TMarketForecast;
  DictObj: TDictValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtPointer) then
    raise EScriptRuntimeError.Create('getForecast butuh 1 Pointer');
  Series := TCryptoDataSeries(TValue(Args[0]).PtrVal);
  if not Assigned(Series) then
    raise EScriptRuntimeError.Create('Pointer tidak valid.');
  Forecast := Series.GetMarketForecast;
  DictObj := TDictValue.Create;
  try
    DictObj.SetValue('TrendRegime', TValue.CreateStr(Forecast.TrendRegime));
    DictObj.SetValue('PredictedPrice', TValue.CreateNum(Forecast.PredictedPrice));
    DictObj.SetValue('UpperProbability', TValue.CreateNum(Forecast.UpperProbability));
    DictObj.SetValue('LowerProbability', TValue.CreateNum(Forecast.LowerProbability));
    DictObj.SetValue('IsSqueezeActive', TValue.CreateBool(Forecast.IsSqueezeActive));
    DictObj.SetValue('BullScore', TValue.CreateNum(Forecast.BullScore));
    DictObj.SetValue('BearScore', TValue.CreateNum(Forecast.BearScore));
    DictObj.SetValue('VolatilityRatio', TValue.CreateNum(Forecast.VolatilityRatio));
    DictObj.SetValue('DivergenceSignal', TValue.CreateNum(Forecast.DivergenceSignal));
    Result := TValue.CreateDict(DictObj);
  except
    DictObj.Free;
    raise;
  end;
end;

{ v1.14.1: crypto native — free series }
function Native_CryptoFree(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Series: TCryptoDataSeries;
begin
  if (Args.Count = 1) and (TValue(Args[0]).DataType = dtPointer) then
  begin
    Series := TCryptoDataSeries(TValue(Args[0]).PtrVal);
    if Assigned(Series) then
    begin
      Series.Free;
      Result := TValue.CreateBool(True);
    end
    else
      Result := TValue.CreateBool(False);
  end
  else
    raise EScriptRuntimeError.Create('cryptoFree butuh 1 Pointer');
end;


end.
