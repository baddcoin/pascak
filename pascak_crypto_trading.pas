unit pascak_crypto_trading;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  SysUtils, Classes, Math, contnrs,
  pascak_engine,
  pascak_runtime_types,
  pascak_error_handler;

type
  TDoubleArray        = array of Double;

  TPriceCandle = record
    Timestamp: Int64;
    Open, High, Low, Close, Volume, TypicalPrice: Double;
  end;

  TMarketForecast = record
    TrendRegime: string;
    PredictedPrice: Double;
    UpperProbability: Double;
    LowerProbability: Double;
    IsSqueezeActive: Boolean;
    BullScore: Double;
    BearScore: Double;
    VolatilityRatio: Double;
    DivergenceSignal: Integer;
  end;

  TTradeSignal = record
    Action: Integer;
    EntryPrice: Double;
    StopLoss: Double;
    TakeProfit: Double;
  end;

  TOnCandleProcess = procedure(const Candle: TPriceCandle) of object;
  TTradeState = (tsFlat, tsLong, tsShort);

  TCryptoIndicators = record
    Price: Double;
    SMA20, SMA50, SMA200: Double;
    EMA9, EMA20, EMA50, EMA100, EMA200: Double;
    VolumeMA20: Double;
    RSI: Double;
    MACD_Line, MACD_Signal, MACD_Hist: Double;
    Stoch_K, Stoch_D: Double;
    CCI, Momentum10, MFI: Double;
    BollingerUpper, BollingerMiddle, BollingerLower: Double;
    ATR14: Double;
    KeltnerUpper, KeltnerMiddle, KeltnerLower: Double;
    VWAP, OBV: Double;
    Pivot, R1, S1, R2, S2: Double;
    SwingHigh, SwingLow: Double;
    Fib236, Fib382, Fib500, Fib618: Double;
    ADX, PlusDI, MinusDI: Double;
    Supertrend: Double;
    SupertrendDir: Integer;
    ParabolicSAR: Double;
    LinRegSlope: Double;
    LinRegForecast: Double;
  end;

  TCryptoDataSeries = class
  private
    function CalculateSMA(Period: Integer): Double;
    function CalculateVolumeSMA(Period: Integer): Double;
    function CalculateStdDev(Period: Integer; SMA: Double): Double;
    function CalculatePredictiveRegression(Period: Integer; out Slope, Forecast, StdError: Double): Boolean;
  public
    FCount: Integer;
    FBuffer: array of TPriceCandle;
    FHead: Integer;
    FCapacity: Integer;
    FEMA9, FEMA20, FEMA50, FEMA100, FEMA200: Double;
    FEMA12, FEMA26, FMACD_Signal: Double;
    FMACD_Count: Integer;
    FMACD_SignalSum: Double;
    FOBV, FCumulativePV, FCumulativeVol: Double;
    FRSI_AtSwingHigh, FRSI_AtSwingLow: Double;
    FATR10, FATR14: Double;
    FPlusDM14, FMinusDM14, FTR14_ADX, FADX14: Double;
    FRSI_AvgGain, FRSI_AvgLoss: Double;
    FST_Upper, FST_Lower: Double;
    FST_Dir: Integer;
    FSAR_Bull, FSAR_Initialized: Boolean;
    FSAR, FEP, FAF: Double;
    FStochK: array[0..2] of Double;
    FRecentSwingHigh, FRecentSwingLow: Double;
    FCurrentInd: TCryptoIndicators;
    FCurrentForecast: TMarketForecast;
    
    function GetCandle(Offset: Integer): TPriceCandle;
    procedure UpdateEMA(Period: Integer; var TrackedEMA: Double; CurrentPrice: Double);
    function GetHighestHigh(Period: Integer): Double;
    function GetLowestLow(Period: Integer): Double;
    procedure ComputeAllIndicators;
    
    constructor Create(ACapacity: Integer = 2000);
    procedure AddCandle(ATimestamp: Int64; AOpen, AHigh, ALow, AClose, AVolume: Double); overload;
    procedure AddCandle(AOpen, AHigh, ALow, AClose, AVolume: Double); overload;
    procedure ResetVWAP;
    function GetMarketForecast: TMarketForecast;
    function GetIndicators: TCryptoIndicators;
    function IsReady(Period: Integer): Boolean;
    property Count: Integer read FCount;
  end;

  PTimeframeNode = ^TTimeframeNode;
  TTimeframeNode = record
    Name: string;
    IntervalSeconds: Int64;
    Series: TCryptoDataSeries;
    CurrentCandle: TPriceCandle;
    IsCandleOpen: Boolean;
    NextCloseTime: Int64;
  end;

  TMTFEngine = class
  private
    FTimeframes: array of TTimeframeNode;
    FBaseSeries: TCryptoDataSeries;
    procedure ProcessToHigherTimeframe(var TF: TTimeframeNode; const BaseCandle: TPriceCandle);
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddTimeframe(const AName: string; AIntervalSeconds: Int64);
    procedure IngestTick(const BaseCandle: TPriceCandle);
    function GetSeries(const AName: string): TCryptoDataSeries;
  end;

  TCSVBacktestEngine = class
  private
    FFilePath: string;
    FOnCandle: TOnCandleProcess;
    FDelim: Char;
    FHasHeader: Boolean;
    FRowsProcessed: Int64;
    function ParseLineFast(const LineStr: string; out CandleOut: TPriceCandle): Boolean;
  public
    constructor Create(const AFilePath: string; ADelimiter: Char = ','; AHasHeader: Boolean = True);
    procedure RunStream;
    property OnCandle: TOnCandleProcess read FOnCandle write FOnCandle;
    property RowsProcessed: Int64 read FRowsProcessed;
  end;

  TPortfolioManager = class
  private
    FInitialBalance: Double;
    FCurrentBalance: Double;
    FState: TTradeState;
    FEntryPrice: Double;
    FPositionSize: Double;
    FStopLoss: Double;
    FTakeProfit: Double;
    FTotalTrades: Integer;
    FWinningTrades: Integer;
    FLosingTrades: Integer;
    FMaxDrawdown: Double;
    FPeakBalance: Double;
    procedure ClosePosition(ExitPrice: Double; const Reason: string);
  public
    constructor Create(StartBalance: Double);
    procedure Update(Signal: TTradeSignal; CurrentCandle: TPriceCandle; CurrentSAR: Double);
  end;

  procedure InitTradingNatives(Env: TSymbolTable);

implementation

function GetDoubleArray(Args: TObjectList; FuncName: string; out Arr: TDoubleArray): Boolean;
var
  V, Item: TValue;
  i: Integer;
begin
  Result := False;
  if Args.Count <> 1 then raise EScriptRuntimeError.Create(FuncName + ' butuh tepat 1 argumen array!');
  
  V := TValue(Args[0]);
  if V.DataType <> dtArray then 
  raise EScriptRuntimeError.Create(FuncName + ' mendeteksi argumen non-array!');
  
  V.ArrayVal.FLock.Acquire; // <-- KUNCI ARRAY SEBELUM LOOPING!
  try
      if V.ArrayVal.Count = 0 then Exit(True);
      SetLength(Arr, V.ArrayVal.Count); 
      for i := 0 to V.ArrayVal.Count - 1 do
      begin
        Item := V.ArrayVal[i];
        if Item.DataType <> dtNumeric then 
          raise EScriptRuntimeError.Create(FuncName + ' gagal: Elemen bukan angka!');
        Arr[i] := Item.NumVal;
      end;
  finally
      V.ArrayVal.FLock.Release;
  end;
  Result := True;
end;

procedure QuickSortDouble(var A: array of Double; iLo, iHi: Integer);
var
  Lo, Hi: Integer;
  Pivot, T: Double;
begin
  Lo := iLo;
  Hi := iHi;
  Pivot := A[(Lo + Hi) div 2];
  repeat
    while A[Lo] < Pivot do Inc(Lo);
    while A[Hi] > Pivot do Dec(Hi);
    if Lo <= Hi then
    begin
      T := A[Lo]; A[Lo] := A[Hi]; A[Hi] := T;
      Inc(Lo); Dec(Hi);
    end;
  until Lo > Hi;
  if Hi > iLo then QuickSortDouble(A, iLo, Hi);
  if Lo < iHi then QuickSortDouble(A, Lo, iHi);
end;

constructor TCryptoDataSeries.Create(ACapacity: Integer);
begin
  if ACapacity < 250 then ACapacity := 250;
  FCapacity := ACapacity;
  SetLength(FBuffer, FCapacity);
  FHead := 0;
  FCount := 0;
  FMACD_Count := 0;
  FMACD_SignalSum := 0;
  FEMA9 := 0; FEMA20 := 0; FEMA50 := 0; FEMA100 := 0; FEMA200 := 0;
  FEMA12 := 0; FEMA26 := 0; FMACD_Signal := 0;
  FRSI_AvgGain := 0; FRSI_AvgLoss := 0;
  FATR10 := 0; FATR14 := 0;
  FOBV := 0; FCumulativePV := 0; FCumulativeVol := 0;
  FStochK[0] := 0; FStochK[1] := 0; FStochK[2] := 0;
  FRecentSwingHigh := -1; FRecentSwingLow := 999999999;
  FRSI_AtSwingHigh := 0; FRSI_AtSwingLow := 0;
  FPlusDM14 := 0; FMinusDM14 := 0; FTR14_ADX := 0; FADX14 := 0;
  FST_Upper := 0; FST_Lower := 0; FST_Dir := 1;
  FSAR := 0; FEP := 0; FAF := 0.02;
  FSAR_Bull := True; FSAR_Initialized := False;
  FillChar(FCurrentInd, SizeOf(FCurrentInd), 0);
  FillChar(FCurrentForecast, SizeOf(FCurrentForecast), 0);
end;

function TCryptoDataSeries.GetCandle(Offset: Integer): TPriceCandle;
begin
  Result := FBuffer[(FHead - 1 - Offset + FCapacity) mod FCapacity];
end;

procedure TCryptoDataSeries.ResetVWAP;
begin
  FCumulativePV := 0;
  FCumulativeVol := 0;
end;

function TCryptoDataSeries.IsReady(Period: Integer): Boolean;
begin
  Result := FCount >= Period;
end;

function TCryptoDataSeries.GetIndicators: TCryptoIndicators;
begin
  Result := FCurrentInd;
end;

function TCryptoDataSeries.GetMarketForecast: TMarketForecast;
begin
  Result := FCurrentForecast;
end;

procedure TCryptoDataSeries.AddCandle(AOpen, AHigh, ALow, AClose, AVolume: Double);
begin
  AddCandle(0, AOpen, AHigh, ALow, AClose, AVolume);
end;

function TCryptoDataSeries.CalculateSMA(Period: Integer): Double;
var i: Integer; Sum: Double;
begin
  if not IsReady(Period) then Exit(0.0);
  Sum := 0.0;
  for i := 0 to Period - 1 do Sum := Sum + GetCandle(i).Close;
  Result := Sum / Period;
end;

function TCryptoDataSeries.CalculateVolumeSMA(Period: Integer): Double;
var i: Integer; Sum: Double;
begin
  if not IsReady(Period) then Exit(0.0);
  Sum := 0.0;
  for i := 0 to Period - 1 do Sum := Sum + GetCandle(i).Volume;
  Result := Sum / Period;
end;

procedure TCryptoDataSeries.UpdateEMA(Period: Integer; var TrackedEMA: Double; CurrentPrice: Double);
var Multiplier: Double;
begin
  if FCount < Period then Exit;
  if FCount = Period then
  begin
    TrackedEMA := CalculateSMA(Period);
    Exit;
  end;
  Multiplier := 2.0 / (Period + 1);
  TrackedEMA := ((CurrentPrice - TrackedEMA) * Multiplier) + TrackedEMA;
end;

function TCryptoDataSeries.GetHighestHigh(Period: Integer): Double;
var i: Integer;
begin
  Result := GetCandle(0).High;
  for i := 1 to Period - 1 do
    Result := Max(Result, GetCandle(i).High);
end;

function TCryptoDataSeries.GetLowestLow(Period: Integer): Double;
var i: Integer;
begin
  Result := GetCandle(0).Low;
  for i := 1 to Period - 1 do
    Result := Min(Result, GetCandle(i).Low);
end;

function TCryptoDataSeries.CalculateStdDev(Period: Integer; SMA: Double): Double;
var i: Integer; SumSq: Double;
begin
  if not IsReady(Period) then Exit(0.0);
  SumSq := 0.0;
  for i := 0 to Period - 1 do SumSq := SumSq + Sqr(GetCandle(i).Close - SMA);
  Result := Sqrt(SumSq / Period);
end;

function TCryptoDataSeries.CalculatePredictiveRegression(Period: Integer; out Slope, Forecast, StdError: Double): Boolean;
var
  i: Integer;
  SumX, SumY, SumXY, SumX2: Double;
  n, X, Y, Intercept, SSE, Estimate, Denominator: Double;
begin
  Slope := 0; Forecast := 0; StdError := 0;
  if not IsReady(Period) then Exit(False);
  SumX := 0; SumY := 0; SumXY := 0; SumX2 := 0;
  n := Period;
  for i := 0 to Period - 1 do
  begin
    X := Period - i;
    Y := GetCandle(i).Close;
    SumX := SumX + X;
    SumY := SumY + Y;
    SumXY := SumXY + (X * Y);
    SumX2 := SumX2 + (X * X);
  end;
  Denominator := (n * SumX2) - (SumX * SumX);
  if SameValue(Denominator, 0.0, 1E-12) then Exit(False);
  Slope := (n * SumXY - SumX * SumY) / Denominator;
  Intercept := (SumY - Slope * SumX) / n;
  Forecast := Intercept + (Slope * (Period + 1));
  SSE := 0;
  for i := 0 to Period - 1 do
  begin
    X := Period - i;
    Y := GetCandle(i).Close;
    Estimate := Intercept + (Slope * X);
    SSE := SSE + Sqr(Y - Estimate);
  end;
  if Period > 2 then StdError := Sqrt(SSE / (Period - 2)) else StdError := 0;
  Result := True;
end;

procedure TCryptoDataSeries.AddCandle(ATimestamp: Int64; AOpen, AHigh, ALow, AClose, AVolume: Double);
var
  C, PrevC, PrevC2, PrevC3, PrevC4: TPriceCandle;
  TR, Change, Gain, Loss: Double;
  UpMove, DownMove, PlusDM, MinusDM: Double;
  PDI, MDI, DX: Double;
  BasicUpper, BasicLower, HH, LL: Double;
begin
  C.Timestamp := ATimestamp;
  C.Open := AOpen;
  C.High := AHigh;
  C.Low := ALow;
  C.Close := AClose;
  C.Volume := AVolume;
  C.TypicalPrice := (AHigh + ALow + AClose) / 3.0;
  if FCount > 0 then
  begin
    PrevC := GetCandle(0);
    if (PrevC.Timestamp > 0) and (ATimestamp > 0) then
      if (PrevC.Timestamp div 86400) <> (ATimestamp div 86400) then ResetVWAP;
  end;
  FBuffer[FHead] := C;
  FHead := (FHead + 1) mod FCapacity;
  if FCount < FCapacity then Inc(FCount);
  if FCount < 2 then Exit;
  PrevC := GetCandle(1);
  UpdateEMA(9, FEMA9, C.Close);
  UpdateEMA(20, FEMA20, C.Close);
  UpdateEMA(50, FEMA50, C.Close);
  UpdateEMA(100, FEMA100, C.Close);
  UpdateEMA(200, FEMA200, C.Close);
  UpdateEMA(12, FEMA12, C.Close);
  UpdateEMA(26, FEMA26, C.Close);
  if IsReady(26) then
  begin
    Inc(FMACD_Count);
    if FMACD_Count < 9 then
      FMACD_SignalSum := FMACD_SignalSum + (FEMA12 - FEMA26)
    else if FMACD_Count = 9 then
      FMACD_Signal := (FMACD_SignalSum + (FEMA12 - FEMA26)) / 9.0
    else
      FMACD_Signal := (((FEMA12 - FEMA26) - FMACD_Signal) * (2.0 / 10.0)) + FMACD_Signal;
  end;
  FCumulativePV := FCumulativePV + (C.TypicalPrice * C.Volume);
  FCumulativeVol := FCumulativeVol + C.Volume;
  if C.Close > PrevC.Close then FOBV := FOBV + C.Volume
  else if C.Close < PrevC.Close then FOBV := FOBV - C.Volume;
  Change := C.Close - PrevC.Close;
  Gain := Max(0.0, Change);
  Loss := Max(0.0, -Change);
  if FCount <= 14 then
  begin
    FRSI_AvgGain := FRSI_AvgGain + Gain;
    FRSI_AvgLoss := FRSI_AvgLoss + Loss;
    if FCount = 14 then
    begin
      FRSI_AvgGain := FRSI_AvgGain / 14.0;
      FRSI_AvgLoss := FRSI_AvgLoss / 14.0;
    end;
  end
  else
  begin
    FRSI_AvgGain := ((FRSI_AvgGain * 13.0) + Gain) / 14.0;
    FRSI_AvgLoss := ((FRSI_AvgLoss * 13.0) + Loss) / 14.0;
  end;
  TR := Max(C.High - C.Low, Max(Abs(C.High - PrevC.Close), Abs(C.Low - PrevC.Close)));
  if FCount <= 10 then
  begin
    FATR10 := FATR10 + TR;
    if FCount = 10 then FATR10 := FATR10 / 10.0;
  end
  else FATR10 := (FATR10 * 9.0 + TR) / 10.0;
  if FCount <= 14 then
  begin
    FATR14 := FATR14 + TR;
    if FCount = 14 then FATR14 := FATR14 / 14.0;
  end
  else FATR14 := (FATR14 * 13.0 + TR) / 14.0;
  UpMove := C.High - PrevC.High;
  DownMove := PrevC.Low - C.Low;
  if (UpMove > DownMove) and (UpMove > 0) then PlusDM := UpMove else PlusDM := 0;
  if (DownMove > UpMove) and (DownMove > 0) then MinusDM := DownMove else MinusDM := 0;
  if FCount <= 14 then
  begin
    FPlusDM14 := FPlusDM14 + PlusDM;
    FMinusDM14 := FMinusDM14 + MinusDM;
    FTR14_ADX := FTR14_ADX + TR;
  end
  else
  begin
    FPlusDM14 := FPlusDM14 - (FPlusDM14 / 14.0) + PlusDM;
    FMinusDM14 := FMinusDM14 - (FMinusDM14 / 14.0) + MinusDM;
    FTR14_ADX := FTR14_ADX - (FTR14_ADX / 14.0) + TR;
  end;
  if FCount >= 14 then
  begin
    if FTR14_ADX > 0 then
    begin
      PDI := 100.0 * (FPlusDM14 / FTR14_ADX);
      MDI := 100.0 * (FMinusDM14 / FTR14_ADX);
      if (PDI + MDI) > 0 then DX := 100.0 * Abs(PDI - MDI) / (PDI + MDI) else DX := 0;
      if FCount < 28 then FADX14 := FADX14 + DX
      else if FCount = 28 then FADX14 := (FADX14 + DX) / 14.0
      else FADX14 := ((FADX14 * 13.0) + DX) / 14.0;
    end;
  end;
  if FCount >= 10 then
  begin
    BasicUpper := ((C.High + C.Low) / 2.0) + (3.0 * FATR10);
    BasicLower := ((C.High + C.Low) / 2.0) - (3.0 * FATR10);
    if (BasicUpper < FST_Upper) or (PrevC.Close > FST_Upper) then FST_Upper := BasicUpper;
    if (BasicLower > FST_Lower) or (PrevC.Close < FST_Lower) then FST_Lower := BasicLower;
    if FST_Dir = 1 then
    begin
      if C.Close < FST_Lower then FST_Dir := -1;
    end
    else
    begin
      if C.Close > FST_Upper then FST_Dir := 1;
    end;
  end;
  if FCount >= 3 then
  begin
    if not FSAR_Initialized then
    begin
      FSAR_Bull := C.Close >= PrevC.Close;
      if FSAR_Bull then
      begin
        FSAR := PrevC.Low;
        FEP := C.High;
      end
      else
      begin
        FSAR := PrevC.High;
        FEP := C.Low;
      end;
      FAF := 0.02;
      FSAR_Initialized := True;
    end
    else
    begin
      FSAR := FSAR + FAF * (FEP - FSAR);
      if FSAR_Bull then
      begin
        if C.High > FEP then
        begin
          FEP := C.High;
          FAF := Min(0.2, FAF + 0.02);
        end;
        FSAR := Min(FSAR, Min(PrevC.Low, GetCandle(2).Low));
        if C.Low < FSAR then
        begin
          FSAR_Bull := False;
          FSAR := FEP;
          FEP := C.Low;
          FAF := 0.02;
        end;
      end
      else
      begin
        if C.Low < FEP then
        begin
          FEP := C.Low;
          FAF := Min(0.2, FAF + 0.02);
        end;
        FSAR := Max(FSAR, Max(PrevC.High, GetCandle(2).High));
        if C.High > FSAR then
        begin
          FSAR_Bull := True;
          FSAR := FEP;
          FEP := C.High;
          FAF := 0.02;
        end;
      end;
    end;
  end;
  if FCount >= 14 then
  begin
    HH := GetHighestHigh(14);
    LL := GetLowestLow(14);
    if HH = LL then FStochK[0] := 0
    else FStochK[0] := ((C.Close - LL) / (HH - LL)) * 100.0;
    FStochK[2] := FStochK[1];
    FStochK[1] := FStochK[0];
  end;
  if FCount >= 5 then
  begin
    PrevC2 := GetCandle(2);
    PrevC3 := GetCandle(3);
    PrevC4 := GetCandle(4);
    if (PrevC2.High > C.High) and (PrevC2.High > PrevC.High) and
       (PrevC2.High > PrevC3.High) and (PrevC2.High > PrevC4.High) then
    begin
      FRecentSwingHigh := PrevC2.High;
      FRSI_AtSwingHigh := FCurrentInd.RSI;
    end;
    if (PrevC2.Low < C.Low) and (PrevC2.Low < PrevC.Low) and
       (PrevC2.Low < PrevC3.Low) and (PrevC2.Low < PrevC4.Low) then
    begin
      FRecentSwingLow := PrevC2.Low;
      FRSI_AtSwingLow := FCurrentInd.RSI;
    end;
  end;
  ComputeAllIndicators;
end;

procedure TCryptoDataSeries.ComputeAllIndicators;
var
  TempStdDev: Double;
  C, PrevC: TPriceCandle;
  RS, TP_SMA, TP_MeanDev, PosMF, NegMF, MFRatio, FibDiff: Double;
  i: Integer;
  Slope, Forecast, StdError, BBWidth, KCWidth, BaseScore: Double;
begin
  if FCount = 0 then Exit;
  C := GetCandle(0);
  FCurrentInd.Price := C.Close;
  FCurrentInd.SMA20 := CalculateSMA(20);
  FCurrentInd.SMA50 := CalculateSMA(50);
  FCurrentInd.SMA200 := CalculateSMA(200);
  FCurrentInd.VolumeMA20 := CalculateVolumeSMA(20);
  FCurrentInd.EMA9 := FEMA9;
  FCurrentInd.EMA20 := FEMA20;
  FCurrentInd.EMA50 := FEMA50;
  FCurrentInd.EMA100 := FEMA100;
  FCurrentInd.EMA200 := FEMA200;
  if IsReady(26) then
  begin
    FCurrentInd.MACD_Line := FEMA12 - FEMA26;
    FCurrentInd.MACD_Signal := FMACD_Signal;
    FCurrentInd.MACD_Hist := FCurrentInd.MACD_Line - FCurrentInd.MACD_Signal;
  end;
  if IsReady(14) then
  begin
    if FRSI_AvgLoss = 0 then
      FCurrentInd.RSI := 100.0
    else
    begin
      RS := FRSI_AvgGain / FRSI_AvgLoss;
      FCurrentInd.RSI := 100.0 - (100.0 / (1.0 + RS));
    end;
  end;
  if IsReady(14) then
  begin
    FCurrentInd.Stoch_K := FStochK[0];
    FCurrentInd.Stoch_D := (FStochK[0] + FStochK[1] + FStochK[2]) / 3.0;
  end;
  if IsReady(20) then
  begin
    TP_SMA := 0;
    for i := 0 to 19 do
      TP_SMA := TP_SMA + GetCandle(i).TypicalPrice;
    TP_SMA := TP_SMA / 20.0;
    TP_MeanDev := 0;
    for i := 0 to 19 do
      TP_MeanDev := TP_MeanDev + Abs(GetCandle(i).TypicalPrice - TP_SMA);
    TP_MeanDev := TP_MeanDev / 20.0;
    if TP_MeanDev > 0 then
      FCurrentInd.CCI := (C.TypicalPrice - TP_SMA) / (0.015 * TP_MeanDev);
  end;
  if IsReady(10) then
    FCurrentInd.Momentum10 := C.Close - GetCandle(10).Close;
  if IsReady(15) then
  begin
    PosMF := 0;
    NegMF := 0;
    for i := 0 to 13 do
    begin
      if GetCandle(i).TypicalPrice > GetCandle(i+1).TypicalPrice then
        PosMF := PosMF + (GetCandle(i).TypicalPrice * GetCandle(i).Volume)
      else
        NegMF := NegMF + (GetCandle(i).TypicalPrice * GetCandle(i).Volume);
    end;
    if NegMF = 0 then
      FCurrentInd.MFI := 100.0
    else
    begin
      MFRatio := PosMF / NegMF;
      FCurrentInd.MFI := 100.0 - (100.0 / (1.0 + MFRatio));
    end;
  end;
  if IsReady(20) then
  begin
    FCurrentInd.BollingerMiddle := FCurrentInd.SMA20;
    TempStdDev := CalculateStdDev(20, FCurrentInd.SMA20);
    FCurrentInd.BollingerUpper := FCurrentInd.SMA20 + (2.0 * TempStdDev);
    FCurrentInd.BollingerLower := FCurrentInd.SMA20 - (2.0 * TempStdDev);
  end;
  FCurrentInd.ATR14 := FATR14;
  if IsReady(20) then
  begin
    FCurrentInd.KeltnerMiddle := FCurrentInd.EMA20;
    FCurrentInd.KeltnerUpper := FCurrentInd.EMA20 + (1.5 * FATR10);
    FCurrentInd.KeltnerLower := FCurrentInd.EMA20 - (1.5 * FATR10);
  end;
  if FCumulativeVol > 0 then
    FCurrentInd.VWAP := FCumulativePV / FCumulativeVol;
  FCurrentInd.OBV := FOBV;
  if FCount > 1 then
  begin
    PrevC := GetCandle(1);
    FCurrentInd.Pivot := (PrevC.High + PrevC.Low + PrevC.Close) / 3.0;
    FCurrentInd.R1 := (2.0 * FCurrentInd.Pivot) - PrevC.Low;
    FCurrentInd.S1 := (2.0 * FCurrentInd.Pivot) - PrevC.High;
    FCurrentInd.R2 := FCurrentInd.Pivot + (PrevC.High - PrevC.Low);
    FCurrentInd.S2 := FCurrentInd.Pivot - (PrevC.High - PrevC.Low);
  end;
  FCurrentInd.SwingHigh := FRecentSwingHigh;
  FCurrentInd.SwingLow := FRecentSwingLow;
  if (FRecentSwingHigh > 0) and (FRecentSwingHigh > FRecentSwingLow) then
  begin
    FibDiff := FRecentSwingHigh - FRecentSwingLow;
    FCurrentInd.Fib236 := FRecentSwingHigh - (FibDiff * 0.236);
    FCurrentInd.Fib382 := FRecentSwingHigh - (FibDiff * 0.382);
    FCurrentInd.Fib500 := FRecentSwingHigh - (FibDiff * 0.500);
    FCurrentInd.Fib618 := FRecentSwingHigh - (FibDiff * 0.618);
  end;
  if FCount >= 28 then
  begin
    FCurrentInd.ADX := FADX14;
    if FTR14_ADX > 0 then
    begin
      FCurrentInd.PlusDI := 100.0 * (FPlusDM14 / FTR14_ADX);
      FCurrentInd.MinusDI := 100.0 * (FMinusDM14 / FTR14_ADX);
    end;
  end;
  if FCount >= 10 then
  begin
    FCurrentInd.SupertrendDir := FST_Dir;
    if FST_Dir = 1 then
      FCurrentInd.Supertrend := FST_Lower
    else
      FCurrentInd.Supertrend := FST_Upper;
  end;
  if FSAR_Initialized then
    FCurrentInd.ParabolicSAR := FSAR;
  if CalculatePredictiveRegression(20, Slope, Forecast, StdError) then
  begin
    FCurrentInd.LinRegSlope := Slope;
    FCurrentInd.LinRegForecast := Forecast;
  end;
  FillChar(FCurrentForecast, SizeOf(FCurrentForecast), 0);
  if not IsReady(200) then
  begin
    FCurrentForecast.TrendRegime := 'Insufficient Data';
    Exit;
  end;
  FCurrentForecast.PredictedPrice := Forecast;
  FCurrentForecast.UpperProbability := Forecast + (StdError * 2.0);
  FCurrentForecast.LowerProbability := Forecast - (StdError * 2.0);
  BBWidth := FCurrentInd.BollingerUpper - FCurrentInd.BollingerLower;
  KCWidth := FCurrentInd.KeltnerUpper - FCurrentInd.KeltnerLower;
  if KCWidth > 0 then
    FCurrentForecast.VolatilityRatio := BBWidth / KCWidth
  else
    FCurrentForecast.VolatilityRatio := 1.0;
  FCurrentForecast.IsSqueezeActive := FCurrentForecast.VolatilityRatio < 1.0;
  if (FCurrentInd.ADX < 20.0) or (Abs(Slope) < (FCurrentInd.Price * 0.0001)) then
    FCurrentForecast.TrendRegime := 'Sideways / Choppy'
  else if Slope > 0 then
    FCurrentForecast.TrendRegime := 'Bullish Phase'
  else
    FCurrentForecast.TrendRegime := 'Bearish Phase';
  if FCurrentForecast.IsSqueezeActive then
    FCurrentForecast.TrendRegime := FCurrentForecast.TrendRegime + ' (SQUEEZE)';
  FCurrentForecast.DivergenceSignal := 0;
  if (C.High > FRecentSwingHigh) and (FCurrentInd.RSI < FRSI_AtSwingHigh) and (FCurrentInd.RSI > 65) then
    FCurrentForecast.DivergenceSignal := -1;
  if (C.Low < FRecentSwingLow) and (FCurrentInd.RSI > FRSI_AtSwingLow) and (FCurrentInd.RSI < 35) then
    FCurrentForecast.DivergenceSignal := 1;
  BaseScore := 100.0 / 7.0;
  if FCurrentInd.EMA50 > FCurrentInd.EMA200 then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if FCurrentInd.EMA50 < FCurrentInd.EMA200 then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if Slope > 0 then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if Slope < 0 then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if FCurrentInd.SupertrendDir = 1 then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if FCurrentInd.SupertrendDir = -1 then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if FCurrentInd.Price > FCurrentInd.VWAP then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if FCurrentInd.Price < FCurrentInd.VWAP then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if FCurrentInd.PlusDI > FCurrentInd.MinusDI then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if FCurrentInd.MinusDI > FCurrentInd.PlusDI then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if FCurrentInd.MACD_Hist > 0 then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if FCurrentInd.MACD_Hist < 0 then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if FCurrentForecast.DivergenceSignal = 1 then
    FCurrentForecast.BullScore := FCurrentForecast.BullScore + BaseScore
  else if FCurrentForecast.DivergenceSignal = -1 then
    FCurrentForecast.BearScore := FCurrentForecast.BearScore + BaseScore;
  if FCurrentInd.ADX < 20 then
  begin
    FCurrentForecast.BullScore := FCurrentForecast.BullScore * 0.5;
    FCurrentForecast.BearScore := FCurrentForecast.BearScore * 0.5;
  end;
end;

{ ═════════════════════════════════════════════════════════════════════
  TMTFEngine — Multi-Timeframe Aggregation
  ═════════════════════════════════════════════════════════════════════ }

constructor TMTFEngine.Create;
begin
  SetLength(FTimeframes, 0);
  FBaseSeries := TCryptoDataSeries.Create(2000);
end;

destructor TMTFEngine.Destroy;
var i: Integer;
begin
  for i := 0 to High(FTimeframes) do
    if Assigned(FTimeframes[i].Series) then FTimeframes[i].Series.Free;
  SetLength(FTimeframes, 0);
  if Assigned(FBaseSeries) then FBaseSeries.Free;
  inherited;
end;

procedure TMTFEngine.AddTimeframe(const AName: string; AIntervalSeconds: Int64);
var Len: Integer;
begin
  Len := Length(FTimeframes);
  SetLength(FTimeframes, Len + 1);
  FTimeframes[Len].Name := AName;
  FTimeframes[Len].IntervalSeconds := AIntervalSeconds;
  FTimeframes[Len].Series := TCryptoDataSeries.Create(2000);
  FTimeframes[Len].IsCandleOpen := False;
end;

procedure TMTFEngine.IngestTick(const BaseCandle: TPriceCandle);
var i: Integer;
begin
  FBaseSeries.AddCandle(BaseCandle.Timestamp, BaseCandle.Open, BaseCandle.High,
                        BaseCandle.Low, BaseCandle.Close, BaseCandle.Volume);
  for i := 0 to High(FTimeframes) do
    ProcessToHigherTimeframe(FTimeframes[i], BaseCandle);
end;

function TMTFEngine.GetSeries(const AName: string): TCryptoDataSeries;
var i: Integer;
begin
  Result := nil;
  if SameText(AName, 'base') then Exit(FBaseSeries);
  for i := 0 to High(FTimeframes) do
    if SameText(FTimeframes[i].Name, AName) then Exit(FTimeframes[i].Series);
end;

procedure TMTFEngine.ProcessToHigherTimeframe(var TF: TTimeframeNode; const BaseCandle: TPriceCandle);
begin
  if not TF.IsCandleOpen then
  begin
    TF.CurrentCandle := BaseCandle;
    TF.IsCandleOpen := True;
    TF.NextCloseTime := BaseCandle.Timestamp - (BaseCandle.Timestamp mod TF.IntervalSeconds) + TF.IntervalSeconds;
  end
  else
  begin
    TF.CurrentCandle.High := Max(TF.CurrentCandle.High, BaseCandle.High);
    TF.CurrentCandle.Low := Min(TF.CurrentCandle.Low, BaseCandle.Low);
    TF.CurrentCandle.Close := BaseCandle.Close;
    TF.CurrentCandle.Volume := TF.CurrentCandle.Volume + BaseCandle.Volume;
  end;
  if BaseCandle.Timestamp >= TF.NextCloseTime then
  begin
    TF.Series.AddCandle(
      TF.CurrentCandle.Timestamp,
      TF.CurrentCandle.Open, TF.CurrentCandle.High,
      TF.CurrentCandle.Low, TF.CurrentCandle.Close, TF.CurrentCandle.Volume
    );
    TF.IsCandleOpen := False;
  end;
end;

{ ═════════════════════════════════════════════════════════════════════
  TCSVBacktestEngine — Streaming CSV parser
  ═════════════════════════════════════════════════════════════════════ }

constructor TCSVBacktestEngine.Create(const AFilePath: string; ADelimiter: Char; AHasHeader: Boolean);
begin
  FFilePath := AFilePath;
  FDelim := ADelimiter;
  FHasHeader := AHasHeader;
end;

function TCSVBacktestEngine.ParseLineFast(const LineStr: string; out CandleOut: TPriceCandle): Boolean;
var
  i, StartIdx, ColIndex, Len, Code: Integer;
  TempStr: string; FloatVal: Double;
begin
  Result := False;
  Len := Length(LineStr);
  if Len = 0 then Exit;
  FillChar(CandleOut, SizeOf(CandleOut), 0);
  ColIndex := 1;
  StartIdx := 1;
  for i := 1 to Len do
  begin
    if (LineStr[i] = FDelim) or (i = Len) then
    begin
      if i = Len then
        TempStr := Copy(LineStr, StartIdx, (i - StartIdx) + 1)
      else
        TempStr := Copy(LineStr, StartIdx, i - StartIdx);
      Val(TempStr, FloatVal, Code);
      if Code = 0 then
      begin
        case ColIndex of
          1: CandleOut.Timestamp := Trunc(FloatVal);
          2: CandleOut.Open      := FloatVal;
          3: CandleOut.High      := FloatVal;
          4: CandleOut.Low       := FloatVal;
          5: CandleOut.Close     := FloatVal;
          6: CandleOut.Volume    := FloatVal;
        end;
      end;
      StartIdx := i + 1;
      Inc(ColIndex);
      if ColIndex > 6 then Break;
    end;
  end;
  CandleOut.TypicalPrice := (CandleOut.High + CandleOut.Low + CandleOut.Close) / 3.0;
  Result := True;
end;

procedure TCSVBacktestEngine.RunStream;
var
  CSVFile: TextFile;
  RawLine: string;
  FileBuffer: array[0..65535] of Byte;
  ParsedCandle: TPriceCandle;
  IsFirstRow: Boolean;
begin
  if not SysUtils.FileExists(FFilePath) then
    raise Exception.Create('Backtest Error: CSV tidak ditemukan.');
  AssignFile(CSVFile, FFilePath);
  SetTextBuf(CSVFile, FileBuffer, SizeOf(FileBuffer));
  Reset(CSVFile);
  try
    FRowsProcessed := 0;
    IsFirstRow := True;
    while not EOF(CSVFile) do
    begin
      ReadLn(CSVFile, RawLine);
      if IsFirstRow and FHasHeader then
      begin
        IsFirstRow := False;
        Continue;
      end;
      if ParseLineFast(RawLine, ParsedCandle) then
      begin
        Inc(FRowsProcessed);
        if Assigned(FOnCandle) then FOnCandle(ParsedCandle);
      end;
    end;
  finally
    CloseFile(CSVFile);
  end;
end;

{ ═════════════════════════════════════════════════════════════════════
  TPortfolioManager — Simulated trading
  ═════════════════════════════════════════════════════════════════════ }

constructor TPortfolioManager.Create(StartBalance: Double);
begin
  FInitialBalance := StartBalance;
  FCurrentBalance := StartBalance;
  FState := tsFlat;
  FTotalTrades := 0;
  FWinningTrades := 0;
  FLosingTrades := 0;
  FMaxDrawdown := 0;
  FPeakBalance := StartBalance;
end;

procedure TPortfolioManager.ClosePosition(ExitPrice: Double; const Reason: string);
var PnL, PnLPercent: Double;
begin
  if FState = tsFlat then Exit;
  if FState = tsLong then
    PnLPercent := (ExitPrice - FEntryPrice) / FEntryPrice
  else
    PnLPercent := (FEntryPrice - ExitPrice) / FEntryPrice;
  PnLPercent := PnLPercent - 0.002;
  PnL := FPositionSize * PnLPercent;
  FCurrentBalance := FCurrentBalance + PnL;
  Inc(FTotalTrades);
  if PnL > 0 then Inc(FWinningTrades) else Inc(FLosingTrades);
  if FCurrentBalance > FPeakBalance then FPeakBalance := FCurrentBalance;
  if FPeakBalance > 0 then
    FMaxDrawdown := Max(FMaxDrawdown, (FPeakBalance - FCurrentBalance) / FPeakBalance);
  FState := tsFlat;
  FEntryPrice := 0;
  FPositionSize := 0;
end;

procedure TPortfolioManager.Update(Signal: TTradeSignal; CurrentCandle: TPriceCandle; CurrentSAR: Double);
var RiskAmount, PriceDiff: Double;
begin
  if FState = tsLong then
  begin
    if (CurrentSAR < CurrentCandle.Close) and (CurrentSAR > FStopLoss) then
      FStopLoss := CurrentSAR;
    if CurrentCandle.Low <= FStopLoss then
      ClosePosition(FStopLoss, 'SL')
    else if CurrentCandle.High >= FTakeProfit then
      ClosePosition(FTakeProfit, 'TP')
    else if Signal.Action = -1 then
      ClosePosition(CurrentCandle.Close, 'Reversal');
    Exit;
  end
  else if FState = tsShort then
  begin
    if (CurrentSAR > CurrentCandle.Close) and (CurrentSAR < FStopLoss) then
      FStopLoss := CurrentSAR;
    if CurrentCandle.High >= FStopLoss then
      ClosePosition(FStopLoss, 'SL')
    else if CurrentCandle.Low <= FTakeProfit then
      ClosePosition(FTakeProfit, 'TP')
    else if Signal.Action = 1 then
      ClosePosition(CurrentCandle.Close, 'Reversal');
    Exit;
  end;
  if FState = tsFlat then
  begin
    if (Signal.Action = 1) or (Signal.Action = -1) then
    begin
      PriceDiff := Abs(Signal.EntryPrice - Signal.StopLoss);
      if PriceDiff < 1E-8 then Exit;
      if Signal.Action = 1 then FState := tsLong else FState := tsShort;
      FEntryPrice := Signal.EntryPrice;
      FStopLoss := Signal.StopLoss;
      FTakeProfit := Signal.TakeProfit;
      RiskAmount := FCurrentBalance * 0.02;
      FPositionSize := RiskAmount / PriceDiff;
    end;
  end;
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

// EMA (Exponential Moving Average)
// Argumen: [Array_Harga: Numeric], [Periode: Numeric]
function Native_StatEMA(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: array of Double;
  Period, i, Len: Integer;
  Multiplier, PrevEMA: Double;
  ResArr: TValueList;
begin
  if (Args.Count <> 2) or (TValue(Args[1]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('statEMA(dataArray, period) membutuhkan 2 argumen.');

  if not GetDoubleArray(Args, 'statEMA()', Arr) then Exit(TValue.CreateNull);
  
  Len := Length(Arr);
  Period := Trunc(TValue(Args[1]).NumVal);
  if (Period <= 0) or (Len = 0) then Exit(TValue.CreateNull);
  if Period > Len then Period := Len;

  ResArr := TValueList.Create(True);
  try
    Multiplier := 2.0 / (Period + 1);
    
    // SMA awal sebagai EMA pertama
    PrevEMA := 0;
    for i := 0 to Period - 1 do PrevEMA := PrevEMA + Arr[i];
    PrevEMA := PrevEMA / Period;
    
    // Pad elemen awal dengan Null hingga periode tercapai (standar chart)
    for i := 0 to Period - 2 do ResArr.Add(TValue.CreateNull);
    ResArr.Add(TValue.CreateNum(PrevEMA));

    // Kalkulasi EMA selanjutnya
    for i := Period to Len - 1 do
    begin
      PrevEMA := ((Arr[i] - PrevEMA) * Multiplier) + PrevEMA;
      ResArr.Add(TValue.CreateNum(PrevEMA));
    end;
    
    Result := TValue.CreateArray(ResArr);
  except
    ResArr.Free;
    raise;
  end;
end;

// RSI (Relative Strength Index)
// Argumen: [Array_Harga: Numeric], [Periode: Numeric (default 14)]
function Native_StatRSI(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: array of Double;
  Period, i, Len: Integer;
  Change, Gain, Loss, AvgGain, AvgLoss, RS: Double;
  ResArr: TValueList;
begin
  if (Args.Count <> 2) or (TValue(Args[1]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('statRSI(dataArray, period) membutuhkan 2 argumen.');

  if not GetDoubleArray(Args, 'statRSI()', Arr) then Exit(TValue.CreateNull);
  
  Len := Length(Arr);
  Period := Trunc(TValue(Args[1]).NumVal);
  if (Period <= 0) or (Len <= Period) then Exit(TValue.CreateNull);

  ResArr := TValueList.Create(True);
  try
    AvgGain := 0; AvgLoss := 0;

    // Pad elemen awal dengan Null
    for i := 0 to Period - 1 do ResArr.Add(TValue.CreateNull);

    // Initial Average Gain/Loss
    for i := 1 to Period do
    begin
      Change := Arr[i] - Arr[i - 1];
      if Change > 0 then AvgGain := AvgGain + Change
      else AvgLoss := AvgLoss + Abs(Change);
    end;
    AvgGain := AvgGain / Period;
    AvgLoss := AvgLoss / Period;

    if AvgLoss = 0 then ResArr.Add(TValue.CreateNum(100.0))
    else
    begin
      RS := AvgGain / AvgLoss;
      ResArr.Add(TValue.CreateNum(100.0 - (100.0 / (1.0 + RS))));
    end;

    // Smoothed RSI Calculation (Wilder's Smoothing)
    for i := Period + 1 to Len - 1 do
    begin
      Change := Arr[i] - Arr[i - 1];
      Gain := 0; Loss := 0;
      if Change > 0 then Gain := Change else Loss := Abs(Change);

      AvgGain := ((AvgGain * (Period - 1)) + Gain) / Period;
      AvgLoss := ((AvgLoss * (Period - 1)) + Loss) / Period;

      if AvgLoss = 0 then ResArr.Add(TValue.CreateNum(100.0))
      else
      begin
        RS := AvgGain / AvgLoss;
        ResArr.Add(TValue.CreateNum(100.0 - (100.0 / (1.0 + RS))));
      end;
    end;

    Result := TValue.CreateArray(ResArr);
  except
    ResArr.Free;
    raise;
  end;
end;

//&&&
function Native_StatSum(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Arr: array of Double; i: Integer; Sum: Double;
begin
  if not GetDoubleArray(Args, 'statSum()', Arr) or (Length(Arr) = 0) then Exit(TValue.CreateNum(0));
  Sum := 0;
  for i := Low(Arr) to High(Arr) do Sum := Sum + Arr[i];
  Result := TValue.CreateNum(Sum);
end;

// MEAN (Rata-rata)
function Native_StatMean(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Arr: array of Double; i: Integer; Sum: Double;
begin
  if not GetDoubleArray(Args, 'statMean()', Arr) or (Length(Arr) = 0) then Exit(TValue.CreateNull);
  Sum := 0;
  for i := Low(Arr) to High(Arr) do Sum := Sum + Arr[i];
  Result := TValue.CreateNum(Sum / Length(Arr));
end;

// MEDIAN (Nilai Tengah)
function Native_StatMedian(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: array of Double;
  Len, Mid: Integer;
begin
  if not GetDoubleArray(Args, 'statMedian()', Arr) or (Length(Arr) = 0) then Exit(TValue.CreateNull);
  Len := Length(Arr);
  
  // Gunakan QuickSort, jauh lebih cepat daripada Bubble Sort!
  QuickSortDouble(Arr, 0, Len - 1);

  Mid := Len div 2;
  if (Len mod 2) = 0 then Result := TValue.CreateNum((Arr[Mid - 1] + Arr[Mid]) / 2)
  else Result := TValue.CreateNum(Arr[Mid]);
end;

function Native_StatMode(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: array of Double;
  i, Len, MaxCount, CurrCount: Integer;
  CurrentVal, ModeVal: Double;
begin
  if not GetDoubleArray(Args, 'statMode()', Arr) or (Length(Arr) = 0) then Exit(TValue.CreateNull);
  Len := Length(Arr);
  
  QuickSortDouble(Arr, 0, Len - 1);
  
  MaxCount := 1; CurrCount := 1;
  ModeVal := Arr[0]; CurrentVal := Arr[0];
  
  for i := 1 to Len - 1 do
  begin
    if SameValue(Arr[i], CurrentVal, 1E-12) then
      Inc(CurrCount)
    else
    begin
      if CurrCount > MaxCount then
      begin
        MaxCount := CurrCount;
        ModeVal := CurrentVal;
      end;
      CurrentVal := Arr[i];
      CurrCount := 1;
    end;
  end;
  
  // Pengecekan elemen terakhir
  if CurrCount > MaxCount then ModeVal := CurrentVal;
  
  Result := TValue.CreateNum(ModeVal);
end;

// VARIANCE (Varian Sampel)
function Native_StatVariance(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Arr: array of Double;
  Mean, SumSq: Double;
  i, Len: Integer;
begin
  if not GetDoubleArray(Args, 'statVariance()', Arr) then Exit(TValue.CreateNull);
  Len := Length(Arr);
  if Len <= 1 then Exit(TValue.CreateNum(0)); // Standar deviasi butuh >= 2 sampel
  
  Mean := 0;
  for i := 0 to Len - 1 do Mean := Mean + Arr[i];
  Mean := Mean / Len;

  SumSq := 0;
  for i := 0 to Len - 1 do SumSq := SumSq + Sqr(Arr[i] - Mean);

  Result := TValue.CreateNum(SumSq / (Len - 1));
end;

// STDDEV (Standar Deviasi)
function Native_StatStdDev(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var VarVal: TValue;
begin
  // Manfaatkan fungsi variance yang sudah ada untuk mencari akar kuadrat
  VarVal := Native_StatVariance(Args, CallEnv);
  try
    if VarVal.DataType = dtNull then Result := TValue.CreateNull
    else Result := TValue.CreateNum(Sqrt(VarVal.NumVal));
  finally
    VarVal.Free; // Cegah leak instance internal fungsi
  end;
end;

procedure InitTradingNatives(Env: TSymbolTable);
begin
  Env.DefineVar('cryptoCreate', TValue.CreateNative(@Native_CryptoCreate), true);
  Env.DefineVar('cryptoAdd', TValue.CreateNative(@Native_CryptoAddCandle), true);
  Env.DefineVar('getForecast', TValue.CreateNative(@Native_GetForecast), true);
  Env.DefineVar('cryptoFree', TValue.CreateNative(@Native_CryptoFree), true);
  Env.DefineVar('statEMA', TValue.CreateNative(@Native_StatEMA), true);
  Env.DefineVar('statRSI', TValue.CreateNative(@Native_StatRSI), true);
  Env.DefineVar('statSum', TValue.CreateNative(@Native_StatSum),true);
  Env.DefineVar('statMode', TValue.CreateNative(@Native_StatMode), true);
  Env.DefineVar('statMean', TValue.CreateNative(@Native_StatMean),true);
  Env.DefineVar('statMedian', TValue.CreateNative(@Native_StatMedian),true);
  Env.DefineVar('statVariance', TValue.CreateNative(@Native_StatVariance),true);
  Env.DefineVar('statStdDev', TValue.CreateNative(@Native_StatStdDev),true);
  
end;

initialization
  pascak_engine.RegisterTrading2Natives := @InitTradingNatives;

end.