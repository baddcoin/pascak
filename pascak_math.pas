unit pascak_math;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, 
  contnrs, 
  math,
  base64,
  pascak_engine,
  pascak_error_handler,       
  pascak_runtime_types,
  pascak_engine_constants;

implementation

procedure CheckFPUValid(V: Double; const FuncName: string); inline;
begin
  if IsNan(V) or IsInfinite(V) then
    raise EScriptRuntimeError.Create('Math Error: Nilai argumen pada ' + FuncName + ' tidak valid (NaN/Inf).');
end;

function GetSingleMathArg(Args: TObjectList; const FuncName: string): Double; inline;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Math Error: "' + FuncName + '" membutuhkan tepat 1 argumen numerik.');
  
  Result := TValue(Args[0]).NumVal;
  CheckFPUValid(Result, FuncName);
end;

procedure GetTwoMathArgs(Args: TObjectList; const FuncName: string; out Val1, Val2: Double); inline;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or (TValue(Args[1]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Math Error: "' + FuncName + '" membutuhkan tepat 2 argumen numerik.');
  
  Val1 := TValue(Args[0]).NumVal;
  Val2 := TValue(Args[1]).NumVal;
  CheckFPUValid(Val1, FuncName);
  CheckFPUValid(Val2, FuncName);
end;

// HELPER: Single Source of Truth untuk perhitungan FPB (Mencegah Duplikasi)
function InternalGCD(a, b: Int64): Int64; inline;
var
  ua, ub, temp: QWord;
begin
  // Mencegah overflow absolut jika nilai berada di ambang bawah Int64 (-9.22e18)
  if a = Low(Int64) then ua := QWord(High(Int64)) + 1 else ua := Abs(a);
  if b = Low(Int64) then ub := QWord(High(Int64)) + 1 else ub := Abs(b);
  
  while ub <> 0 do
  begin
    temp := ub;
    ub := ua mod ub;
    ua := temp;
  end;
  Result := Int64(ua);
end;

procedure GetTwoBitwiseArgs(Args: TObjectList; const FuncName: string; out Val1, Val2: Int64); inline;
var
  d1, d2: Double;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or (TValue(Args[1]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Bitwise Error: "' + FuncName + '" membutuhkan tepat 2 argumen numerik.');
  
  d1 := TValue(Args[0]).NumVal;
  d2 := TValue(Args[1]).NumVal;

  if (d1 < MIN_INT64_DBL) or (d1 > MAX_INT64_DBL) or (d2 < MIN_INT64_DBL) or (d2 > MAX_INT64_DBL) then
    raise EScriptRuntimeError.Create('Math Error: Nilai numerik melampaui batas aman konversi bitwise (Int64).');

  Val1 := System.Trunc(d1);
  Val2 := System.Trunc(d2);
end;

function Native_MathIsClose(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  a, b, rel_tol, abs_tol, diff: Double;
begin
  if (Args.Count < 2) or (Args.Count > 4) then
    raise EScriptRuntimeError.Create('Math Error: isclose(a, b, [rel_tol], [abs_tol]) membutuhkan 2-4 argumen.');
    
  a := TValue(Args[0]).NumVal;
  b := TValue(Args[1]).NumVal;
  
  rel_tol := 1e-09; 
  abs_tol := 0.0;
  
  if Args.Count >= 3 then rel_tol := TValue(Args[2]).NumVal;
  if Args.Count = 4 then abs_tol := TValue(Args[3]).NumVal;
  
  if (rel_tol < 0) or (abs_tol < 0) then
    raise EScriptRuntimeError.Create('Math Error: Toleransi pada isclose tidak boleh negatif.');

  if a = b then Exit(TValue.CreateBool(True));
  if IsInfinite(a) or IsInfinite(b) then Exit(TValue.CreateBool(False));
  
  diff := Abs(a - b);
  Result := TValue.CreateBool(diff <= math.Max(rel_tol * math.Max(Abs(a), Abs(b)), abs_tol));
end;

function Native_MathGcd(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  a, b: Int64;
begin
  GetTwoBitwiseArgs(Args, 'gcd(a, b)', a, b);
  Result := TValue.CreateNum(InternalGCD(a, b));
end;

function Native_MathLcm(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  a, b, gcd_val: Int64;
  ua, ub: Double;
begin
  GetTwoBitwiseArgs(Args, 'lcm(a, b)', a, b);
  if (a = 0) or (b = 0) then Exit(TValue.CreateNum(0));
  
  gcd_val := InternalGCD(a, b);
  
  // Mengkonversi ke ranah float (Double) saat perkalian untuk mencegah runtime error (Int64 Overflow)
  if a = Low(Int64) then ua := Double(High(Int64)) + 1.0 else ua := Abs(a);
  if b = Low(Int64) then ub := Double(High(Int64)) + 1.0 else ub := Abs(b);

  Result := TValue.CreateNum((ua / gcd_val) * ub); 
end;

function Native_MathFmod(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var x, y: Double;
begin
  GetTwoMathArgs(Args, 'fmod(x, y)', x, y);
  if y = 0 then raise EScriptRuntimeError.Create('Math Error: Pembagian oleh nol pada fmod.');
  Result := TValue.CreateNum(x - (y * math.Floor((x / y) + 1E-14))); //math.fmod tidak didukung
end;

function Native_MathCopysign(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  x, y: Double;
begin
  GetTwoMathArgs(Args, 'copysign(x, y)', x, y);
  
  // ✅ Portable: cek sign lewat perbandingan
  if (y < 0) or ((y = 0) and (1.0 / y < 0)) then  // Menangkap -0.0
    Result := TValue.CreateNum(-Abs(x))
  else
    Result := TValue.CreateNum(Abs(x));
end;

function Native_MathRandom(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  MinVal, MaxVal: Integer;
  ResInt, Range: Int64;
begin
  if Args.Count = 0 then
    Exit(TValue.CreateNum(Random)); 

  if Args.Count = 1 then 
  begin
    if TValue(Args[0]).DataType <> dtNumeric then
      raise EScriptRuntimeError.Create('Math Error: random() membutuhkan argumen numerik.');
      
    MaxVal := Trunc(TValue(Args[0]).NumVal);
    if MaxVal <= 0 then MaxVal := 1;
    Result := TValue.CreateNum(Random(MaxVal));
  end else 
  if Args.Count = 2 then
  begin
    if (TValue(Args[0]).DataType <> dtNumeric) or (TValue(Args[1]).DataType <> dtNumeric) then
      raise EScriptRuntimeError.Create('Math Error: random() membutuhkan argumen numerik.');
      
    MinVal := Trunc(TValue(Args[0]).NumVal);
    MaxVal := Trunc(TValue(Args[1]).NumVal);
    
    if MinVal > MaxVal then 
      raise EScriptRuntimeError.Create('Math Error: MinVal melebihi MaxVal pada random().');
    
    Range := Int64(MaxVal) - Int64(MinVal) + 1;
    ResInt := Int64(MinVal) + Random(Range); 
    
    Result := TValue.CreateNum(ResInt);
  end
  else 
    raise EScriptRuntimeError.Create('Math Error: Argumen pada random() tidak valid.');
end;

// RANDOM CHOICE (Mengambil elemen acak dari Array)
function Native_MathRandomChoice(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ArrVal: TValue;
  Idx: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtArray) then
    raise EScriptRuntimeError.Create('Math Error: randomChoice(array) membutuhkan 1 argumen Array.');
    
  ArrVal := TValue(Args[0]);
  ArrVal.ArrayVal.FLock.Acquire;
  try
    if ArrVal.ArrayVal.Count = 0 then Exit(TValue.CreateNull);
    Idx := Random(ArrVal.ArrayVal.Count);
    
    if Assigned(ArrVal.ArrayVal[Idx]) then
      Result := ArrVal.ArrayVal[Idx].Clone 
    else
      Result := TValue.CreateNull;
  finally
    ArrVal.ArrayVal.FLock.Release;
  end;
end;

// FAKTORIAL (n!)
function Native_MathFactorial(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  n, i: Int64;
  res: Double;
begin
  n := Trunc(GetSingleMathArg(Args, 'factorial(n)'));
  if n < 0 then raise EScriptRuntimeError.Create('Math Error: Faktorial tidak menerima angka negatif.');
  if n > 170 then raise EScriptRuntimeError.Create('Math Error: Batas maksimum faktorial tercapai.');
  
  res := 1.0;
  for i := 2 to n do res := res * i;
  Result := TValue.CreateNum(res);
end;

// PERMUTASI P(n, r)
function Native_MathPermutation(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  n_val, r_val: Double;
  n, r, i: Int64;
  res: Double;
begin
  GetTwoMathArgs(Args, 'permutation(n, r)', n_val, r_val);
  n := Trunc(n_val);
  r := Trunc(r_val);
  
  if (n < 0) or (r < 0) or (r > n) then 
    raise EScriptRuntimeError.Create('Math Error: Kombinasi n dan r tidak valid untuk permutasi.');
    
  res := 1.0;
  for i := (n - r) + 1 to n do res := res * i;
  Result := TValue.CreateNum(res);
end;

// KOMBINASI C(n, r)
function Native_MathCombination(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  n_val, r_val: Double;
  n, r, i: Int64;
  res: Double; // PERBAIKAN: Transisi dari Extended ke Double untuk kompatibilitas memori
begin
  GetTwoMathArgs(Args, 'combination(n, r)', n_val, r_val);
  n := Trunc(n_val);
  r := Trunc(r_val);
  
  if (n < 0) or (r < 0) or (r > n) then 
    raise EScriptRuntimeError.Create('Math Error: Kombinasi n dan r tidak valid untuk kombinasi.');
    
  if r > (n - r) then r := n - r; 
  
  res := 1.0;
  for i := 1 to r do
  begin
    res := res * (n - i + 1);
    res := res / i;
  end;
  
  // PERBAIKAN LOGIKA: Hapus System.Round(). Pertahankan nilai presisi Double
  // agar mencegah crash saat perhitungan melewati High(Int64)
  Result := TValue.CreateNum(res);
end;

function Native_MathSin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(Sin(GetSingleMathArg(Args, 'sin'))); 
end;

function Native_MathCos(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(Cos(GetSingleMathArg(Args, 'cos'))); 
end;

function Native_MathTan(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.Tan(GetSingleMathArg(Args, 'tan'))); 
end;

function Native_MathAsin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V: Double;
begin
  V := GetSingleMathArg(Args, 'asin');
  if (V < -1.0) or (V > 1.0) then 
    raise EScriptRuntimeError.Create('Math Error: Domain asin berada di [-1, 1]');
  Result := TValue.CreateNum(ArcSin(V));
end;

function Native_MathAcos(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V: Double;
begin
  V := GetSingleMathArg(Args, 'acos');
  if (V < -1.0) or (V > 1.0) then 
    raise EScriptRuntimeError.Create('Math Error: Domain acos berada di [-1, 1]');
  Result := TValue.CreateNum(ArcCos(V));
end;

function Native_MathAtan(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(ArcTan(GetSingleMathArg(Args, 'atan'))); 
end;

function Native_MathAtan2(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var y, x: Double;
begin
  GetTwoMathArgs(Args, 'atan2(y, x)', y, x);
  Result := TValue.CreateNum(math.ArcTan2(y, x));
end;

function Native_MathSinh(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.Sinh(GetSingleMathArg(Args, 'sinh'))); 
end;

function Native_MathCosh(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.Cosh(GetSingleMathArg(Args, 'cosh'))); 
end;

function Native_MathTanh(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.Tanh(GetSingleMathArg(Args, 'tanh'))); 
end;

function Native_MathSqrt(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V: Double;
begin
  V := GetSingleMathArg(Args, 'sqrt');
  if V < 0 then raise EScriptRuntimeError.Create('Math Error: Sqrt tidak menerima angka negatif.');
  Result := TValue.CreateNum(Sqrt(V));
end;

function Native_MathAbs(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(Abs(GetSingleMathArg(Args, 'abs'))); 
end;

function Native_MathLog(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V: Double;
begin
  V := GetSingleMathArg(Args, 'log');
  if V <= 0 then raise EScriptRuntimeError.Create('Math Error: Domain log harus > 0');
  Result := TValue.CreateNum(Ln(V));
end;

function Native_MathLog10(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V: Double;
begin
  V := GetSingleMathArg(Args, 'log10');
  if V <= 0 then raise EScriptRuntimeError.Create('Math Error: Domain log10 harus > 0');
  Result := TValue.CreateNum(math.Log10(V));
end;

function Native_MathLog2(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V: Double;
begin
  V := GetSingleMathArg(Args, 'log2');
  if V <= 0 then raise EScriptRuntimeError.Create('Math Error: Domain log2 harus > 0');
  Result := TValue.CreateNum(math.Log2(V));
end;

function Native_MathLogBase(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var x, base: Double;
begin
  GetTwoMathArgs(Args, 'logBase(x, base)', x, base);
  if (x <= 0) or (base <= 0) or (base = 1.0) then 
    raise EScriptRuntimeError.Create('Math Error: Argumen logBase tidak valid.');
    
  // Menggunakan LogN dari Math Unit untuk meminimalisasi penyimpangan presisi (Precision Drift)
  Result := TValue.CreateNum(math.LogN(base, x));
end;

function Native_MathPow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Base, Exponent: Double;
begin
  GetTwoMathArgs(Args, 'pow(base, exp)', Base, Exponent);
  try
    Result := TValue.CreateNum(math.Power(Base, Exponent));
  except
    on E: EMathError do 
      raise EScriptRuntimeError.Create('Math Error: Kombinasi basis dan eksponen tidak valid pada pow');
  end;
end;

function Native_MathExp(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  try
    Result := TValue.CreateNum(Exp(GetSingleMathArg(Args, 'exp')));
  except
    on E: EMathError do raise EScriptRuntimeError.Create('Math Error: Overflow pada Math.exp');
  end;
end;

function Native_MathTrunc(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(System.Trunc(GetSingleMathArg(Args, 'trunc'))); 
end;

function Native_MathRound(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(Round(GetSingleMathArg(Args, 'round'))); 
end;

function Native_MathFloor(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.Floor(GetSingleMathArg(Args, 'floor'))); 
end;

function Native_MathCeil(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.Ceil(GetSingleMathArg(Args, 'ceil'))); 
end;

function Native_MathMin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V1, V2: Double;
begin
  GetTwoMathArgs(Args, 'min(a, b)', V1, V2);
  Result := TValue.CreateNum(math.Min(V1, V2));
end;

function Native_MathMax(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V1, V2: Double;
begin
  GetTwoMathArgs(Args, 'max(a, b)', V1, V2);
  Result := TValue.CreateNum(math.Max(V1, V2));
end;

function Native_MathClamp(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var V, MinV, MaxV, Temp: Double;
begin
  if (Args.Count <> 3) or (TValue(Args[0]).DataType <> dtNumeric) or 
     (TValue(Args[1]).DataType <> dtNumeric) or (TValue(Args[2]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Math Error: clamp(val, min, max) butuh 3 argumen numerik');
  
  V := TValue(Args[0]).NumVal;
  MinV := TValue(Args[1]).NumVal;
  MaxV := TValue(Args[2]).NumVal;
  
  if MinV > MaxV then 
  begin 
    Temp := MinV; MinV := MaxV; MaxV := Temp; 
  end;

  // Digantikan dengan Math library native FPC yang lebih optimal di eksekusi mesin
  Result := TValue.CreateNum(math.EnsureRange(V, MinV, MaxV));
end;

function Native_MathDegToRad(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.DegToRad(GetSingleMathArg(Args, 'degToRad'))); 
end;

function Native_MathRadToDeg(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin 
  Result := TValue.CreateNum(math.RadToDeg(GetSingleMathArg(Args, 'radToDeg'))); 
end;

// HYPOT (Sisi Miring Phytagoras yang aman dari overflow)
function Native_MathHypot(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var x, y: Double;
begin
  GetTwoMathArgs(Args, 'hypot(x, y)', x, y);
  Result := TValue.CreateNum(math.Hypot(x, y));
end;

// SIGN (Tanda Positif/Negatif)
function Native_MathSign(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var x: Double;
begin
  x := GetSingleMathArg(Args, 'sign');
  Result := TValue.CreateNum(math.Sign(x));
end;

function Native_MathPercent(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var BaseVal, PctVal: Double;
begin
  GetTwoMathArgs(Args, 'percent(nilai, persen)', BaseVal, PctVal);
  Result := TValue.CreateNum(BaseVal * (PctVal / 100.0));
end;

function Native_Range(Args: TObjectList; CallEnv: TSymbolTable): TValue;
const 
  MAX_RANGE_MEM = 5000000; 
var
  StartIdx, EndIdx, StepVal, i, Count: Int64;
  Arr: TValueList;
begin
  StartIdx := 0; StepVal := 1; EndIdx := 0;

  // Mencegah parameter > 3 terabaikan
  if (Args.Count = 0) or (Args.Count > 3) then
    raise EScriptRuntimeError.Create('Math Error: range() membutuhkan 1 hingga maksimal 3 argumen.');

  // Konsolidasi pengecekan tipe argumen agar kode lebih DRY
  if (Args.Count >= 1) and (TValue(Args[0]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Math Error: Argumen range() pertama harus numerik.');
  if (Args.Count >= 2) and (TValue(Args[1]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Math Error: Argumen range() kedua harus numerik.');
  if (Args.Count = 3) and (TValue(Args[2]).DataType <> dtNumeric) then 
    raise EScriptRuntimeError.Create('Math Error: Argumen range() ketiga harus numerik.');

  if Args.Count = 1 then
    EndIdx := System.Trunc(TValue(Args[0]).NumVal)
  else if Args.Count >= 2 then
  begin
    StartIdx := System.Trunc(TValue(Args[0]).NumVal);
    EndIdx := System.Trunc(TValue(Args[1]).NumVal);
    
    if Args.Count = 3 then
    begin
      StepVal := System.Trunc(TValue(Args[2]).NumVal);
      if StepVal = 0 then 
        raise EScriptRuntimeError.Create('Math Error: Step pada range() tidak boleh 0.');
    end;
  end;
  
  // ✨ PATCH B: Pre-calculate jumlah elemen untuk pre-allocation
  Count := 0;
  if StepVal > 0 then
  begin
    if StartIdx < EndIdx then
      Count := (EndIdx - StartIdx + StepVal - 1) div StepVal;
  end
  else
  begin
    if StartIdx > EndIdx then
      Count := (StartIdx - EndIdx + (-StepVal) - 1) div (-StepVal);
  end;
  
  if Count > MAX_RANGE_MEM then 
    raise EScriptRuntimeError.Create('Memory Error: range() melampaui batas memori aman.');
  
  Arr := TValueList.Create(True);
  try
    // ✨ PATCH B: Pre-allocate kapasitas sekali saja (1 Acquire Lock)
    if Count > 0 then
      Arr.SetCapacity(Count);
    
    // ✨ PATCH B: Bulk fill TANPA lock per-elemen (AddUnlocked)
    i := StartIdx;
    if StepVal > 0 then
    begin
      while i < EndIdx do
      begin
        Arr.AddUnlocked(TValue.CreateNum(i));
        Inc(i, StepVal);
      end;
    end 
    else
    begin
      while i > EndIdx do
      begin
        Arr.AddUnlocked(TValue.CreateNum(i));
        Inc(i, StepVal);
      end;
    end;
    
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

function Native_MathFsum(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ArrVal: TValue;
  i: Integer;
  sum, c, y, t, val: Double;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtArray) then
    raise EScriptRuntimeError.Create('Math Error: fsum(array) membutuhkan 1 argumen Array numerik.');

  ArrVal := TValue(Args[0]);
  sum := 0.0;
  c := 0.0; 

  ArrVal.ArrayVal.FLock.Acquire;
  try
    for i := 0 to ArrVal.ArrayVal.Count - 1 do
    begin
      if TValue(ArrVal.ArrayVal[i]).DataType <> dtNumeric then
        raise EScriptRuntimeError.Create('Math Error: Semua elemen pada fsum harus numerik.');
      
      val := TValue(ArrVal.ArrayVal[i]).NumVal;
      y := val - c;
      t := sum + y;
      c := (t - sum) - y;
      sum := t;
    end;
  finally
    ArrVal.ArrayVal.FLock.Release;
  end;

  CheckFPUValid(sum, 'fsum');
  Result := TValue.CreateNum(sum);
end;

function Native_MathProd(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ArrVal: TValue;
  i: Integer;
  prodVal: Double;
begin
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtArray) then
    raise EScriptRuntimeError.Create('Math Error: prod(array) membutuhkan 1 argumen Array.');

  ArrVal := TValue(Args[0]);
  prodVal := 1.0;

  ArrVal.ArrayVal.FLock.Acquire;
  try
    if ArrVal.ArrayVal.Count = 0 then Exit(TValue.CreateNum(1.0)); 
    
    for i := 0 to ArrVal.ArrayVal.Count - 1 do
    begin
      if TValue(ArrVal.ArrayVal[i]).DataType <> dtNumeric then
        raise EScriptRuntimeError.Create('Math Error: Elemen pada prod harus numerik.');
      prodVal := prodVal * TValue(ArrVal.ArrayVal[i]).NumVal;
    end;
  finally
    ArrVal.ArrayVal.FLock.Release;
  end;

  CheckFPUValid(prodVal, 'prod');
  Result := TValue.CreateNum(prodVal);
end;

function Native_MathDist(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ArrP, ArrQ: TValue;
  i: Integer;
  sumSq, diff: Double;
  AddrP, AddrQ: NativeUInt;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtArray) or (TValue(Args[1]).DataType <> dtArray) then
    raise EScriptRuntimeError.Create('Math Error: dist(p, q) membutuhkan 2 argumen Array vektor.');

  ArrP := TValue(Args[0]);
  ArrQ := TValue(Args[1]);
  
  AddrP := NativeUInt(Pointer(ArrP.ArrayVal));
  AddrQ := NativeUInt(Pointer(ArrQ.ArrayVal));

  // Mencegah Thread-Deadlock: Mengunci (Acquire) berurutan berdasarkan alamat memori terkecil
  if AddrP < AddrQ then
  begin
    ArrP.ArrayVal.FLock.Acquire;
    ArrQ.ArrayVal.FLock.Acquire;
  end
  else if AddrP > AddrQ then
  begin
    ArrQ.ArrayVal.FLock.Acquire;
    ArrP.ArrayVal.FLock.Acquire;
  end
  else
    ArrP.ArrayVal.FLock.Acquire; // Menghindari Double Lock jika object p dan q merujuk ke memori yang sama

  try
    if ArrP.ArrayVal.Count <> ArrQ.ArrayVal.Count then
      raise EScriptRuntimeError.Create('Math Error: Vektor pada dist() harus memiliki dimensi (panjang) yang sama.');

    sumSq := 0.0;
    for i := 0 to ArrP.ArrayVal.Count - 1 do
    begin
      if (TValue(ArrP.ArrayVal[i]).DataType <> dtNumeric) or (TValue(ArrQ.ArrayVal[i]).DataType <> dtNumeric) then
        raise EScriptRuntimeError.Create('Math Error: Kordinat vektor harus numerik.');
        
      diff := TValue(ArrP.ArrayVal[i]).NumVal - TValue(ArrQ.ArrayVal[i]).NumVal;
      sumSq := sumSq + (diff * diff);
    end;
  finally
    // Melepas kunci (Release) secara aman
    if AddrP <> AddrQ then
    begin
      ArrQ.ArrayVal.FLock.Release;
      ArrP.ArrayVal.FLock.Release;
    end
    else
      ArrP.ArrayVal.FLock.Release;
  end;

  Result := TValue.CreateNum(Sqrt(sumSq));
end;

function Native_MathModf(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V, IntPart, FracPart: Double;
  List: TValueList;
begin
  V := GetSingleMathArg(Args, 'modf(x)');
  
  IntPart := System.Int(V);  
  FracPart := System.Frac(V); 
  
  List := TValueList.Create(True);
  List.Add(TValue.CreateNum(FracPart));
  List.Add(TValue.CreateNum(IntPart));
  
  Result := TValue.CreateArray(List);
end;

function Native_MathFrexp(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  V: Double;
  Mantissa: Extended; 
  Exponent: Integer;
  List: TValueList;
begin
  V := GetSingleMathArg(Args, 'frexp(x)');
  
  math.Frexp(V, Mantissa, Exponent);
  
  List := TValueList.Create(True);
  List.Add(TValue.CreateNum(Mantissa));
  List.Add(TValue.CreateNum(Exponent));
  
  Result := TValue.CreateArray(List);
end;

function Native_MathLdexp(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  x: Double;
  i: Integer;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or (TValue(Args[1]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Math Error: ldexp(x, i) membutuhkan 2 argumen numerik.');
    
  x := TValue(Args[0]).NumVal;
  i := System.Trunc(TValue(Args[1]).NumVal);
  
  try
    Result := TValue.CreateNum(math.ldexp(x, i));
  except
    on E: EMathError do raise EScriptRuntimeError.Create('Math Error: Overflow pada ldexp.');
  end;
end;

function Native_BitAnd(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitAnd', v1, v2);
  Result := TValue.CreateNum(v1 and v2);
end;

function Native_BitOr(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitOr', v1, v2);
  Result := TValue.CreateNum(v1 or v2);
end;

function Native_BitXor(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitXor', v1, v2);
  Result := TValue.CreateNum(v1 xor v2);
end;

function Native_BitNot(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  d1: Double;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Bitwise Error: "bitNot" membutuhkan tepat 1 argumen numerik.');
    
  d1 := TValue(Args[0]).NumVal;

  // Menambal celah validasi batas konversi aman yang sebelumnya absen
  if (d1 < MIN_INT64_DBL) or (d1 > MAX_INT64_DBL) then
    raise EScriptRuntimeError.Create('Math Error: Nilai numerik melampaui batas aman konversi bitwise (Int64).');
    
  Result := TValue.CreateNum(not System.Trunc(d1));
end;

function Native_Shl(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'shl', v1, v2);
  if (v2 < 0) or (v2 > 63) then 
    raise EScriptRuntimeError.Create('Bitwise Error: Argumen shift (shl) harus antara 0 hingga 63.');
  Result := TValue.CreateNum(v1 shl v2);
end;

function Native_Shr(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'shr', v1, v2);
  if (v2 < 0) or (v2 > 63) then 
    raise EScriptRuntimeError.Create('Bitwise Error: Argumen shift (shr) harus antara 0 hingga 63.');
  Result := TValue.CreateNum(v1 shr v2);
end;

function Native_BitGet(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitGet', v1, v2);
  Result := TValue.CreateNum((v1 shr v2) and 1);
end;

function Native_BitSet(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitSet', v1, v2);
  Result := TValue.CreateNum(v1 or (Int64(1) shl v2));
end;

function Native_BitClear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitClear', v1, v2);
  Result := TValue.CreateNum(v1 and not (Int64(1) shl v2));
end;

function Native_BitToggle(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var v1, v2: Int64;
begin
  GetTwoBitwiseArgs(Args, 'bitToggle', v1, v2);
  Result := TValue.CreateNum(v1 xor (Int64(1) shl v2));
end;

function Native_ToHex(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Num: Int64;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Math Error: toHex(number) membutuhkan 1 argumen numerik.');
  
  Num := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateStr(IntToHex(Num, 2)); 
end;

function Native_ToBin(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Num: Int64;
  UNum: UInt64;
  Res: string;
  IsNeg: Boolean;
  Len: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Math Error: toBin(number) membutuhkan tepat 1 argumen numerik.');

  if (TValue(Args[0]).NumVal < MIN_INT64_DBL) or (TValue(Args[0]).NumVal > MAX_INT64_DBL) then
    raise EScriptRuntimeError.Create('Math Error: Nilai melampaui batas konversi biner.');

  Num := System.Trunc(TValue(Args[0]).NumVal);
  if Num = 0 then Exit(TValue.CreateStr('0'));

  IsNeg := Num < 0;
  
  if IsNeg then 
  begin
    if Num = Low(Int64) then
      UNum := UInt64(High(Int64)) + 1 
    else
      UNum := UInt64(-Num);
  end else
    UNum := UInt64(Num);

  // Optimasi string pre-allocation mencegah re-alokasi linear O(N^2)
  SetLength(Res, 64);
  Len := 64;
  
  while UNum > 0 do
  begin
    if (UNum and 1) = 1 then Res[Len] := '1' else Res[Len] := '0';
    UNum := UNum shr 1;
    Dec(Len);
  end;
  
  Res := Copy(Res, Len + 1, 64 - Len);
  if IsNeg then Res := '-' + Res; 

  Result := TValue.CreateStr(Res);
end;

function Native_Base64Encode(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Source: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('base64Encode(string) membutuhkan 1 argumen string.');
  
  Source := TValue(Args[0]).StrVal;
  if Source = '' then Exit(TValue.CreateStr(''));
  Result := TValue.CreateStr(EncodeStringBase64(Source));
end;

function Native_Base64Decode(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Source: string;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    raise EScriptRuntimeError.Create('base64Decode(string) membutuhkan 1 argumen string.');
  
  Source := TValue(Args[0]).StrVal;
  if Source = '' then Exit(TValue.CreateStr(''));
  
  try
    Result := TValue.CreateStr(DecodeStringBase64(Source));
  except
    on E: Exception do raise EScriptRuntimeError.Create('Base64 Decode Error: Format tidak valid.');
  end;
end;

procedure InitMath2Natives(Env: TSymbolTable);
var
  MathDef : TTypeDefinition;
  MathInst : TInstanceValue;
  GEnvv: TSymbolTable;
begin
  GEnvv := Env;

  MathDef := TTypeDefinition.Create('MathLib', tkClass);
  MathDef.Methods.Add('random', TVMFunction.Create);
  MathDef.Methods.Add('sin', TVMFunction.Create);
  MathDef.Methods.Add('cos', TVMFunction.Create);
  MathDef.Methods.Add('tan', TVMFunction.Create);
  MathDef.Methods.Add('asin', TVMFunction.Create);
  MathDef.Methods.Add('acos', TVMFunction.Create);
  MathDef.Methods.Add('atan', TVMFunction.Create);
  MathDef.Methods.Add('sqrt', TVMFunction.Create);
  MathDef.Methods.Add('abs', TVMFunction.Create);
  MathDef.Methods.Add('round', TVMFunction.Create);
  MathDef.Methods.Add('floor', TVMFunction.Create);
  MathDef.Methods.Add('ceil', TVMFunction.Create);
  MathDef.Methods.Add('pow', TVMFunction.Create);
  MathDef.Methods.Add('exp', TVMFunction.Create);
  MathDef.Methods.Add('log', TVMFunction.Create);
  MathDef.Methods.Add('log10', TVMFunction.Create);
  MathDef.Methods.Add('min', TVMFunction.Create);
  MathDef.Methods.Add('max', TVMFunction.Create);
  MathDef.Methods.Add('clamp', TVMFunction.Create);
  MathDef.Methods.Add('degToRad', TVMFunction.Create);
  MathDef.Methods.Add('radToDeg', TVMFunction.Create);
  MathDef.Methods.Add('atan2', TVMFunction.Create);
  MathDef.Methods.Add('sinh', TVMFunction.Create);
  MathDef.Methods.Add('cosh', TVMFunction.Create);
  MathDef.Methods.Add('tanh', TVMFunction.Create);
  MathDef.Methods.Add('log2', TVMFunction.Create);
  MathDef.Methods.Add('trunc', TVMFunction.Create);
  MathDef.Methods.Add('factorial', TVMFunction.Create);
  MathDef.Methods.Add('permutation', TVMFunction.Create);
  MathDef.Methods.Add('combination', TVMFunction.Create);
  MathDef.Methods.Add('randomChoice', TVMFunction.Create);
  MathDef.Methods.Add('logBase', TVMFunction.Create);
  MathDef.Methods.Add('hypot', TVMFunction.Create);
  MathDef.Methods.Add('sign', TVMFunction.Create);
  MathDef.Methods.Add('percent', TVMFunction.Create); 
  MathDef.Methods.Add('fsum', TVMFunction.Create); 
  MathDef.Methods.Add('prod', TVMFunction.Create); 
  MathDef.Methods.Add('dist', TVMFunction.Create); 
  MathDef.Methods.Add('modf', TVMFunction.Create); 
  MathDef.Methods.Add('frexp', TVMFunction.Create); 
  MathDef.Methods.Add('ldexp', TVMFunction.Create); 
  MathDef.Methods.Add('bitAnd', TVMFunction.Create);
  MathDef.Methods.Add('bitOr', TVMFunction.Create);
  MathDef.Methods.Add('bitXor', TVMFunction.Create);
  MathDef.Methods.Add('bitNot', TVMFunction.Create);
  MathDef.Methods.Add('shl', TVMFunction.Create);
  MathDef.Methods.Add('shr', TVMFunction.Create);
  MathDef.Methods.Add('bitGet', TVMFunction.Create);
  MathDef.Methods.Add('bitSet', TVMFunction.Create);
  MathDef.Methods.Add('bitClear', TVMFunction.Create);
  MathDef.Methods.Add('bitToggle', TVMFunction.Create);
  MathDef.Methods.Add('base64Encode', TVMFunction.Create);
  MathDef.Methods.Add('base64Decode', TVMFunction.Create);
  MathDef.Methods.Add('toHex', TVMFunction.Create);
  MathDef.Methods.Add('toBin', TVMFunction.Create);
  MathDef.Methods.Add('range', TVMFunction.Create);

  MathInst := TInstanceValue.Create(MathDef);
  MathInst.Members.DefineVar('random', TValue.CreateNative(@Native_MathRandom));
  MathInst.Members.DefineVar('sin', TValue.CreateNative(@Native_MathSin));
  MathInst.Members.DefineVar('cos', TValue.CreateNative(@Native_MathCos));
  MathInst.Members.DefineVar('tan', TValue.CreateNative(@Native_MathTan));
  MathInst.Members.DefineVar('asin', TValue.CreateNative(@Native_MathAsin));
  MathInst.Members.DefineVar('acos', TValue.CreateNative(@Native_MathAcos));
  MathInst.Members.DefineVar('atan', TValue.CreateNative(@Native_MathAtan));
  MathInst.Members.DefineVar('sqrt', TValue.CreateNative(@Native_MathSqrt));
  MathInst.Members.DefineVar('abs', TValue.CreateNative(@Native_MathAbs));
  MathInst.Members.DefineVar('round', TValue.CreateNative(@Native_MathRound));
  MathInst.Members.DefineVar('floor', TValue.CreateNative(@Native_MathFloor));
  MathInst.Members.DefineVar('ceil', TValue.CreateNative(@Native_MathCeil));
  MathInst.Members.DefineVar('pow', TValue.CreateNative(@Native_MathPow));
  MathInst.Members.DefineVar('exp', TValue.CreateNative(@Native_MathExp));
  MathInst.Members.DefineVar('log', TValue.CreateNative(@Native_MathLog));
  MathInst.Members.DefineVar('log10', TValue.CreateNative(@Native_MathLog10));
  MathInst.Members.DefineVar('min', TValue.CreateNative(@Native_MathMin));
  MathInst.Members.DefineVar('max', TValue.CreateNative(@Native_MathMax));
  MathInst.Members.DefineVar('clamp', TValue.CreateNative(@Native_MathClamp));
  MathInst.Members.DefineVar('degToRad', TValue.CreateNative(@Native_MathDegToRad));
  MathInst.Members.DefineVar('radToDeg', TValue.CreateNative(@Native_MathRadToDeg));
  MathInst.Members.DefineVar('atan2', TValue.CreateNative(@Native_MathAtan2));
  MathInst.Members.DefineVar('sinh', TValue.CreateNative(@Native_MathSinh));
  MathInst.Members.DefineVar('cosh', TValue.CreateNative(@Native_MathCosh));
  MathInst.Members.DefineVar('tanh', TValue.CreateNative(@Native_MathTanh));
  MathInst.Members.DefineVar('log2', TValue.CreateNative(@Native_MathLog2));
  MathInst.Members.DefineVar('trunc', TValue.CreateNative(@Native_MathTrunc));
  MathInst.Members.DefineVar('PI', TValue.CreateNum(Pi)); 
  MathInst.Members.DefineVar('E', TValue.CreateNum(Exp(1.0))); 
  MathInst.Members.DefineVar('factorial', TValue.CreateNative(@Native_MathFactorial));
  MathInst.Members.DefineVar('permutation', TValue.CreateNative(@Native_MathPermutation));
  MathInst.Members.DefineVar('combination', TValue.CreateNative(@Native_MathCombination));
  MathInst.Members.DefineVar('randomChoice', TValue.CreateNative(@Native_MathRandomChoice));
  MathInst.Members.DefineVar('logBase', TValue.CreateNative(@Native_MathLogBase));
  MathInst.Members.DefineVar('hypot', TValue.CreateNative(@Native_MathHypot));
  MathInst.Members.DefineVar('sign', TValue.CreateNative(@Native_MathSign));
  MathInst.Members.DefineVar('percent', TValue.CreateNative(@Native_MathPercent)); 
  MathInst.Members.DefineVar('fsum', TValue.CreateNative(@Native_MathFsum));
  MathInst.Members.DefineVar('prod', TValue.CreateNative(@Native_MathProd));
  MathInst.Members.DefineVar('dist', TValue.CreateNative(@Native_MathDist));
  MathInst.Members.DefineVar('modf', TValue.CreateNative(@Native_MathModf));
  MathInst.Members.DefineVar('frexp', TValue.CreateNative(@Native_MathFrexp));
  MathInst.Members.DefineVar('ldexp', TValue.CreateNative(@Native_MathLdexp));
  MathInst.Members.DefineVar('bitAnd', TValue.CreateNative(@Native_BitAnd));
  MathInst.Members.DefineVar('bitOr', TValue.CreateNative(@Native_BitOr));
  MathInst.Members.DefineVar('bitXor', TValue.CreateNative(@Native_BitXor));
  MathInst.Members.DefineVar('bitNot', TValue.CreateNative(@Native_BitNot));
  MathInst.Members.DefineVar('shl', TValue.CreateNative(@Native_Shl));
  MathInst.Members.DefineVar('shr', TValue.CreateNative(@Native_Shr));
  MathInst.Members.DefineVar('bitGet', TValue.CreateNative(@Native_BitGet));
  MathInst.Members.DefineVar('bitSet', TValue.CreateNative(@Native_BitSet));
  MathInst.Members.DefineVar('bitClear', TValue.CreateNative(@Native_BitClear));
  MathInst.Members.DefineVar('bitToggle', TValue.CreateNative(@Native_BitToggle));
  MathInst.Members.DefineVar('base64Encode', TValue.CreateNative(@Native_Base64Encode));
  MathInst.Members.DefineVar('base64Decode', TValue.CreateNative(@Native_Base64Decode));
  MathInst.Members.DefineVar('toHex', TValue.CreateNative(@Native_ToHex));
  MathInst.Members.DefineVar('toBin', TValue.CreateNative(@Native_ToBin));
  MathInst.Members.DefineVar('range', TValue.CreateNative(@Native_Range));

  GEnvv.DefineVar('math', TValue.CreateObj(MathInst));
end;

initialization
  pascak_engine.RegisterMath2Natives := @InitMath2Natives;
finalization
end.
