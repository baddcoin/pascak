unit pascak_time;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, DateUtils,contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_sandbox,
  pascak_vm_instruction_types;

type
  ETimeError = class(Exception);

// ─── ISO8601 ───
// Format: "2023-11-13T22:13:20Z" atau dengan offset "2023-11-13T22:13:20+07:00"
function TimeToISO8601(Ts: Int64; OffsetSec: Integer = 0): string;
function TimeFromISO8601(const S: string; out Ts: Int64): Boolean;

// ─── Custom format ───
// Token: yyyy yy MM dd HH mm ss
// Contoh: "yyyy-MM-dd HH:mm:ss"
function TimeFormat(Ts: Int64; const Fmt: string;
                     OffsetSec: Integer = 0): string;

// ─── Diff ───
procedure TimeDiffParts(Ts1, Ts2: Int64;
                        out Days, Hours, Minutes, Seconds, Total: Int64);

// ─── Arithmetic ───
function TimeAdd(Ts: Int64; DeltaSec: Int64): Int64;
function TimeAddDays(Ts: Int64; Days: Int64): Int64;
function TimeAddHours(Ts: Int64; Hours: Int64): Int64;
function TimeAddMinutes(Ts: Int64; Minutes: Int64): Int64;

// ─── Boundary helpers ───
function TimeStartOfDay(Ts: Int64; OffsetSec: Integer = 0): Int64;
function TimeStartOfMonth(Ts: Int64; OffsetSec: Integer = 0): Int64;
function TimeStartOfYear(Ts: Int64; OffsetSec: Integer = 0): Int64;

// ─── Timezone offset lookup (fixed offset, no DST) ───
function TimeZoneOffsetSeconds(const ZoneName: string): Integer;

procedure InitTime2Natives(Env: TSymbolTable);

implementation

// ════════════════════════════════════════════════════════════════
//  ISO8601
// ════════════════════════════════════════════════════════════════

function FormatOffset(OffsetSec: Integer): string;
var
  Sign: Char;
  AbsOff, H, M: Integer;
begin
  if OffsetSec = 0 then Exit('Z');
  if OffsetSec < 0 then
  begin
    Sign := '-';
    AbsOff := -OffsetSec;
  end
  else
  begin
    Sign := '+';
    AbsOff := OffsetSec;
  end;
  H := AbsOff div 3600;
  M := (AbsOff mod 3600) div 60;
  Result := Format('%s%.2d:%.2d', [Sign, H, M]);
end;

function TimeToISO8601(Ts: Int64; OffsetSec: Integer = 0): string;
var
  DT: TDateTime;
begin
  try
    DT := UnixToDateTime(Ts + OffsetSec, True);
    Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', DT) + FormatOffset(OffsetSec);
  except
    Result := '';
  end;
end;

function TimeFromISO8601(const S: string; out Ts: Int64): Boolean;
var
  W: string;
  Y, Mo, D, H, Mi, Se, TmpI: Integer;
  OffsetSec, Sign: Integer;
  DT: TDateTime;
  i: Integer;
begin
  Result := False;
  Ts := 0;
  OffsetSec := 0;

  W := Trim(S);
  if W = '' then Exit;

  // Strip timezone suffix
  if (Length(W) > 0) and ((W[Length(W)] = 'Z') or (W[Length(W)] = 'z')) then
    SetLength(W, Length(W) - 1)
  else if (Length(W) >= 6) and
          ((W[Length(W) - 5] = '+') or (W[Length(W) - 5] = '-')) then
  begin
    if W[Length(W) - 5] = '+' then Sign := 1 else Sign := -1;
    H := StrToIntDef(Copy(W, Length(W) - 4, 2), -1);
    Mi := StrToIntDef(Copy(W, Length(W) - 1, 2), -1);
    if (H >= 0) and (Mi >= 0) then
    begin
      OffsetSec := Sign * (H * 3600 + Mi * 60);
      SetLength(W, Length(W) - 6);
    end;
  end;

  // Replace T dengan space
  for i := 1 to Length(W) do
    if (W[i] = 'T') or (W[i] = 't') then
    begin
      W[i] := ' ';
      Break;
    end;

  // Parse components
  Y := StrToIntDef(Copy(W, 1, 4), -1);
  if Y < 0 then Exit;

  Mo := 1; D := 1; H := 0; Mi := 0; Se := 0;

  if Length(W) >= 7 then
  begin
    TmpI := StrToIntDef(Copy(W, 6, 2), 1);
    if TmpI >= 1 then Mo := TmpI;
  end;
  if Length(W) >= 10 then
  begin
    TmpI := StrToIntDef(Copy(W, 9, 2), 1);
    if TmpI >= 1 then D := TmpI;
  end;
  if Length(W) >= 13 then
    H := StrToIntDef(Copy(W, 12, 2), 0);
  if Length(W) >= 16 then
    Mi := StrToIntDef(Copy(W, 15, 2), 0);
  if Length(W) >= 19 then
    Se := StrToIntDef(Copy(W, 18, 2), 0);

  try
    DT := EncodeDateTime(Y, Mo, D, H, Mi, Se, 0);
    Ts := DateTimeToUnix(DT, True) - OffsetSec;
    Result := True;
  except
    Result := False;
  end;
end;

// ════════════════════════════════════════════════════════════════
//  Custom Format
// ════════════════════════════════════════════════════════════════

function TimeFormat(Ts: Int64; const Fmt: string; OffsetSec: Integer = 0): string;
var
  DT: TDateTime;
  Y, Mo, D, H, Mi, Se, MS: Word;
  i: Integer;
begin
  try
    DT := UnixToDateTime(Ts + OffsetSec, True);
    DecodeDateTime(DT, Y, Mo, D, H, Mi, Se, MS);
  except
    Exit('');
  end;

  Result := '';
  i := 1;
  while i <= Length(Fmt) do
  begin
    if (i + 3 <= Length(Fmt)) and (Copy(Fmt, i, 4) = 'yyyy') then
    begin
      Result := Result + Format('%.4d', [Y]);
      Inc(i, 4);
    end
    else if (i + 1 <= Length(Fmt)) and (Copy(Fmt, i, 2) = 'yy') then
    begin
      Result := Result + Format('%.2d', [Y mod 100]);
      Inc(i, 2);
    end
    else if (i + 1 <= Length(Fmt)) and (Copy(Fmt, i, 2) = 'MM') then
    begin
      Result := Result + Format('%.2d', [Mo]);
      Inc(i, 2);
    end
    else if (i + 1 <= Length(Fmt)) and (Copy(Fmt, i, 2) = 'dd') then
    begin
      Result := Result + Format('%.2d', [D]);
      Inc(i, 2);
    end
    else if (i + 1 <= Length(Fmt)) and (Copy(Fmt, i, 2) = 'HH') then
    begin
      Result := Result + Format('%.2d', [H]);
      Inc(i, 2);
    end
    else if (i + 1 <= Length(Fmt)) and (Copy(Fmt, i, 2) = 'mm') then
    begin
      Result := Result + Format('%.2d', [Mi]);
      Inc(i, 2);
    end
    else if (i + 1 <= Length(Fmt)) and (Copy(Fmt, i, 2) = 'ss') then
    begin
      Result := Result + Format('%.2d', [Se]);
      Inc(i, 2);
    end
    else
    begin
      Result := Result + Fmt[i];
      Inc(i);
    end;
  end;
end;

// ════════════════════════════════════════════════════════════════
//  Diff
// ════════════════════════════════════════════════════════════════

procedure TimeDiffParts(Ts1, Ts2: Int64;
                        out Days, Hours, Minutes, Seconds, Total: Int64);
var
  Diff: Int64;
begin
  Diff := Ts2 - Ts1;
  Total := Diff;
  if Diff < 0 then Diff := -Diff;

  Days := Diff div 86400;
  Diff := Diff mod 86400;
  Hours := Diff div 3600;
  Diff := Diff mod 3600;
  Minutes := Diff div 60;
  Seconds := Diff mod 60;
end;

// ════════════════════════════════════════════════════════════════
//  Arithmetic
// ════════════════════════════════════════════════════════════════

function TimeAdd(Ts: Int64; DeltaSec: Int64): Int64;
begin
  Result := Ts + DeltaSec;
end;

function TimeAddDays(Ts: Int64; Days: Int64): Int64;
begin
  Result := Ts + Days * 86400;
end;

function TimeAddHours(Ts: Int64; Hours: Int64): Int64;
begin
  Result := Ts + Hours * 3600;
end;

function TimeAddMinutes(Ts: Int64; Minutes: Int64): Int64;
begin
  Result := Ts + Minutes * 60;
end;

// ════════════════════════════════════════════════════════════════
//  Boundary helpers
// ════════════════════════════════════════════════════════════════

function TimeStartOfDay(Ts: Int64; OffsetSec: Integer = 0): Int64;
var
  Local, DayStart: Int64;
begin
  Local := Ts + OffsetSec;
  // Round down to nearest 86400
  DayStart := Local - (Local mod 86400);
  if (Local < 0) and (Local mod 86400 <> 0) then
    Dec(DayStart, 86400);
  Result := DayStart - OffsetSec;
end;

function TimeStartOfMonth(Ts: Int64; OffsetSec: Integer = 0): Int64;
var
  DT: TDateTime;
  Y, Mo, D, H, Mi, Se, MS: Word;
begin
  try
    DT := UnixToDateTime(Ts + OffsetSec, True);
    DecodeDateTime(DT, Y, Mo, D, H, Mi, Se, MS);
    DT := EncodeDateTime(Y, Mo, 1, 0, 0, 0, 0);
    Result := DateTimeToUnix(DT, True) - OffsetSec;
  except
    Result := Ts;
  end;
end;

function TimeStartOfYear(Ts: Int64; OffsetSec: Integer = 0): Int64;
var
  DT: TDateTime;
  Y, Mo, D, H, Mi, Se, MS: Word;
begin
  try
    DT := UnixToDateTime(Ts + OffsetSec, True);
    DecodeDateTime(DT, Y, Mo, D, H, Mi, Se, MS);
    DT := EncodeDateTime(Y, 1, 1, 0, 0, 0, 0);
    Result := DateTimeToUnix(DT, True) - OffsetSec;
  except
    Result := Ts;
  end;
end;

// ════════════════════════════════════════════════════════════════
//  Timezone offset (fixed, no DST)
// ════════════════════════════════════════════════════════════════

function TimeZoneOffsetSeconds(const ZoneName: string): Integer;
var
  U: string;
begin
  U := UpperCase(Trim(ZoneName));
  if (U = '') or (U = 'UTC') or (U = 'GMT') then Exit(0);

  // Indonesia
  if (U = 'WIB') or (U = 'ASIA/JAKARTA') or (U = 'JAKARTA') then Exit(7 * 3600);
  if (U = 'WITA') or (U = 'ASIA/MAKASSAR') or (U = 'MAKASSAR') then Exit(8 * 3600);
  if (U = 'WIT') or (U = 'ASIA/JAYAPURA') or (U = 'JAYAPURA') then Exit(9 * 3600);

  // Asia
  if (U = 'ASIA/SINGAPORE') or (U = 'SINGAPORE') or (U = 'SGT') then Exit(8 * 3600);
  if (U = 'ASIA/TOKYO') or (U = 'TOKYO') or (U = 'JST') then Exit(9 * 3600);
  if (U = 'ASIA/SHANGHAI') or (U = 'SHANGHAI') then Exit(8 * 3600);
  if (U = 'ASIA/HONG_KONG') or (U = 'HONG_KONG') then Exit(8 * 3600);
  if (U = 'ASIA/KOLKATA') or (U = 'KOLKATA') or (U = 'IST') then Exit(5 * 3600 + 30 * 60);
  if (U = 'ASIA/DUBAI') or (U = 'DUBAI') then Exit(4 * 3600);
  if (U = 'ASIA/SEOUL') or (U = 'SEOUL') then Exit(9 * 3600);

  // Eropa
  if (U = 'EUROPE/LONDON') or (U = 'LONDON') then Exit(0);
  if (U = 'EUROPE/PARIS') or (U = 'PARIS') or (U = 'CET') then Exit(1 * 3600);
  if (U = 'EUROPE/BERLIN') or (U = 'BERLIN') then Exit(1 * 3600);
  if (U = 'EUROPE/MOSCOW') or (U = 'MOSCOW') then Exit(3 * 3600);

  // Amerika
  if (U = 'AMERICA/NEW_YORK') or (U = 'NEW_YORK') or (U = 'EST') then Exit(-5 * 3600);
  if (U = 'AMERICA/CHICAGO') or (U = 'CHICAGO') or (U = 'CST') then Exit(-6 * 3600);
  if (U = 'AMERICA/DENVER') or (U = 'DENVER') or (U = 'MST') then Exit(-7 * 3600);
  if (U = 'AMERICA/LOS_ANGELES') or (U = 'LOS_ANGELES') or (U = 'PST') then Exit(-8 * 3600);
  if (U = 'AMERICA/SAO_PAULO') or (U = 'SAO_PAULO') then Exit(-3 * 3600);

  // Oceania
  if (U = 'AUSTRALIA/SYDNEY') or (U = 'SYDNEY') or (U = 'AEST') then Exit(10 * 3600);
  if (U = 'AUSTRALIA/PERTH') or (U = 'PERTH') then Exit(8 * 3600);
  if (U = 'PACIFIC/AUCKLAND') or (U = 'AUCKLAND') then Exit(12 * 3600);

  Result := 0;
end;

function Native_DateTimeNow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  // Mengembalikan Unix Timestamp akurat (Detik sejak 1970)
  Result := TValue.CreateNum(DateTimeToUnix(Now)); 
end;

function Native_DateTimeFormat(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ts: Int64;
  Fmt: string;
  OffsetSec: Integer;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'time.format(ts, fmt, [offsetSec])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Ts := Trunc(TValue(Args[0]).NumVal);
  Fmt := TValue(Args[1]).StrVal;
  OffsetSec := 0;
  if Args.Count = 3 then
  begin
    if TValue(Args[2]).DataType = dtNumeric then
      OffsetSec := Trunc(TValue(Args[2]).NumVal);
  end;

  // ✅ Delegate ke TimeFormat (literal separator, tidak locale-aware).
  // FPC FormatDateTime mengganti '/' dengan date separator locale → '-' di Termux.
  Result := TValue.CreateStr(TimeFormat(Ts, Fmt, OffsetSec));
end;

function Native_DateTimeGetPart(Args: TObjectList; CallEnv: TSymbolTable; PartType: Integer): TValue;
var
  DT: TDateTime;
  Y, M, D, H, Min, S, MS: Word;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    raise EScriptRuntimeError.Create('Fungsi ekstraksi waktu membutuhkan 1 argumen timestamp numerik.');
    
  try
    DT := UnixToDateTime(Trunc(TValue(Args[0]).NumVal));
    DecodeDateTime(DT, Y, M, D, H, Min, S, MS);
  except
    on E: Exception do
      raise EScriptRuntimeError.Create('Date/Time Error: Nilai timestamp tidak valid.');
  end;
  
  case PartType of
    1: Result := TValue.CreateNum(Y);
    2: Result := TValue.CreateNum(M);
    3: Result := TValue.CreateNum(D);
    4: Result := TValue.CreateNum(H);
    5: Result := TValue.CreateNum(Min);
    6: Result := TValue.CreateNum(S);
    else Result := TValue.CreateNum(0);
  end;
end;

function Native_DTYear(Args: TObjectList; CallEnv: TSymbolTable): TValue; begin Result := Native_DateTimeGetPart(Args, CallEnv, 1); end;
function Native_DTMonth(Args: TObjectList; CallEnv: TSymbolTable): TValue; begin Result := Native_DateTimeGetPart(Args, CallEnv, 2); end;
function Native_DTDay(Args: TObjectList; CallEnv: TSymbolTable): TValue; begin Result := Native_DateTimeGetPart(Args, CallEnv, 3); end;
function Native_DTHour(Args: TObjectList; CallEnv: TSymbolTable): TValue; begin Result := Native_DateTimeGetPart(Args, CallEnv, 4); end;
function Native_DTMinute(Args: TObjectList; CallEnv: TSymbolTable): TValue; begin Result := Native_DateTimeGetPart(Args, CallEnv, 5); end;
function Native_DTSecond(Args: TObjectList; CallEnv: TSymbolTable): TValue; begin Result := Native_DateTimeGetPart(Args, CallEnv, 6); end;

// time.iso8601(ts, [offsetSec]) → string
function Native_Time_ISO8601(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ts: Int64;
  OffsetSec: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'time.iso8601(ts, [offsetSec])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Ts := Trunc(TValue(Args[0]).NumVal);
  OffsetSec := 0;
  if Args.Count = 2 then
  begin
    if TValue(Args[1]).DataType = dtNumeric then
      OffsetSec := Trunc(TValue(Args[1]).NumVal);
  end;

  Result := TValue.CreateStr(TimeToISO8601(Ts, OffsetSec));
end;

// time.parseISO(s) → timestamp atau null
function Native_Time_ParseISO(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ts: Int64;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'time.parseISO(s)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  if TimeFromISO8601(TValue(Args[0]).StrVal, Ts) then
    Result := TValue.CreateNum(Ts)
  else
    Result := TValue.CreateNull;
end;

// time.format(ts, fmt, [offsetSec]) → string
function Native_Time_Format(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ts: Int64;
  Fmt: string;
  OffsetSec: Integer;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'time.format(ts, fmt, [offsetSec])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Ts := Trunc(TValue(Args[0]).NumVal);
  Fmt := TValue(Args[1]).StrVal;
  OffsetSec := 0;
  if Args.Count = 3 then
  begin
    if TValue(Args[2]).DataType = dtNumeric then
      OffsetSec := Trunc(TValue(Args[2]).NumVal);
  end;

  Result := TValue.CreateStr(TimeFormat(Ts, Fmt, OffsetSec));
end;

// time.diff(a, b) → dict {days, hours, minutes, seconds, total}
function Native_Time_Diff(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ts1, Ts2: Int64;
  Days, Hours, Minutes, Seconds, Total: Int64;
  D: TDictValue;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(140, 'time.diff(a, b) butuh 2 argumen numerik',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  Ts1 := Trunc(TValue(Args[0]).NumVal);
  Ts2 := Trunc(TValue(Args[1]).NumVal);
  TimeDiffParts(Ts1, Ts2, Days, Hours, Minutes, Seconds, Total);

  D := TDictValue.Create;
  try
    D.SetValue('days', TValue.CreateNum(Days));
    D.SetValue('hours', TValue.CreateNum(Hours));
    D.SetValue('minutes', TValue.CreateNum(Minutes));
    D.SetValue('seconds', TValue.CreateNum(Seconds));
    D.SetValue('total', TValue.CreateNum(Total));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

// time.add(ts, sec) → ts
function Native_Time_Add(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ts, Delta: Int64;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(140, 'time.add(ts, sec)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  Delta := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeAdd(Ts, Delta));
end;

function Native_Time_AddDays(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Ts, N: Int64;
begin
  if (Args.Count <> 2) then
  begin
    errMSG.callerror(140, 'time.addDays(ts, n)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  N := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeAddDays(Ts, N));
end;

function Native_Time_AddHours(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Ts, N: Int64;
begin
  if (Args.Count <> 2) then
  begin
    errMSG.callerror(140, 'time.addHours(ts, n)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  N := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeAddHours(Ts, N));
end;

function Native_Time_AddMinutes(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Ts, N: Int64;
begin
  if (Args.Count <> 2) then
  begin
    errMSG.callerror(140, 'time.addMinutes(ts, n)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  N := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeAddMinutes(Ts, N));
end;

// time.startOfDay(ts, [offsetSec]) → ts
function Native_Time_StartOfDay(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Ts: Int64; Off: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
  begin
    errMSG.callerror(138, 'time.startOfDay(ts, [offsetSec])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  Off := 0;
  if Args.Count = 2 then Off := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeStartOfDay(Ts, Off));
end;

function Native_Time_StartOfMonth(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Ts: Int64; Off: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
  begin
    errMSG.callerror(138, 'time.startOfMonth(ts, [offsetSec])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  Off := 0;
  if Args.Count = 2 then Off := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeStartOfMonth(Ts, Off));
end;

function Native_Time_StartOfYear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Ts: Int64; Off: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
  begin
    errMSG.callerror(138, 'time.startOfYear(ts, [offsetSec])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Ts := Trunc(TValue(Args[0]).NumVal);
  Off := 0;
  if Args.Count = 2 then Off := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateNum(TimeStartOfYear(Ts, Off));
end;

// time.zoneOffset(zone) → int (seconds)
function Native_Time_ZoneOffset(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'time.zoneOffset(zone) butuh 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Result := TValue.CreateNum(TimeZoneOffsetSeconds(TValue(Args[0]).StrVal));
end;

procedure InitTime2Natives(Env: TSymbolTable);
var TimeDef : TTypeDefinition;
TimeInst : TInstanceValue;
GEnvv: TSymbolTable;
begin
  GEnvv := Env;
  TimeDef := TTypeDefinition.Create('DateTimeLib', tkClass);
  TimeDef.Methods.Add('now', TVMFunction.Create);
  TimeDef.Methods.Add('format', TVMFunction.Create);
  TimeDef.Methods.Add('year', TVMFunction.Create);
  TimeDef.Methods.Add('month', TVMFunction.Create);
  TimeDef.Methods.Add('day', TVMFunction.Create);
  TimeDef.Methods.Add('hour', TVMFunction.Create);
  TimeDef.Methods.Add('minute', TVMFunction.Create);
  TimeDef.Methods.Add('second', TVMFunction.Create); // : Method ini sebelumnya hilang!
  TimeDef.Methods.Add('iso8601', TVMFunction.Create);
  TimeDef.Methods.Add('parseISO', TVMFunction.Create);
  TimeDef.Methods.Add('diff', TVMFunction.Create);
  TimeDef.Methods.Add('add', TVMFunction.Create);
  TimeDef.Methods.Add('addDays', TVMFunction.Create);
  TimeDef.Methods.Add('addHours', TVMFunction.Create);
  TimeDef.Methods.Add('addMinutes', TVMFunction.Create);
  TimeDef.Methods.Add('startOfDay', TVMFunction.Create);
  TimeDef.Methods.Add('startOfMonth', TVMFunction.Create);
  TimeDef.Methods.Add('startOfYear', TVMFunction.Create);
  TimeDef.Methods.Add('zoneOffset', TVMFunction.Create);
  
  TimeInst := TInstanceValue.Create(TimeDef);
  TimeInst.Members.DefineVar('now', TValue.CreateNative(@Native_DateTimeNow));
  TimeInst.Members.DefineVar('format', TValue.CreateNative(@Native_DateTimeFormat));
  TimeInst.Members.DefineVar('year', TValue.CreateNative(@Native_DTYear));
  TimeInst.Members.DefineVar('month', TValue.CreateNative(@Native_DTMonth));
  TimeInst.Members.DefineVar('day', TValue.CreateNative(@Native_DTDay));
  TimeInst.Members.DefineVar('hour', TValue.CreateNative(@Native_DTHour));
  TimeInst.Members.DefineVar('minute', TValue.CreateNative(@Native_DTMinute));
  TimeInst.Members.DefineVar('second', TValue.CreateNative(@Native_DTSecond));
  TimeInst.Members.DefineVar('iso8601', TValue.CreateNative(@Native_Time_ISO8601));
  TimeInst.Members.DefineVar('parseISO', TValue.CreateNative(@Native_Time_ParseISO));
  TimeInst.Members.DefineVar('diff', TValue.CreateNative(@Native_Time_Diff));
  TimeInst.Members.DefineVar('add', TValue.CreateNative(@Native_Time_Add));
  TimeInst.Members.DefineVar('addDays', TValue.CreateNative(@Native_Time_AddDays));
  TimeInst.Members.DefineVar('addHours', TValue.CreateNative(@Native_Time_AddHours));
  TimeInst.Members.DefineVar('addMinutes', TValue.CreateNative(@Native_Time_AddMinutes));
  TimeInst.Members.DefineVar('startOfDay', TValue.CreateNative(@Native_Time_StartOfDay));
  TimeInst.Members.DefineVar('startOfMonth', TValue.CreateNative(@Native_Time_StartOfMonth));
  TimeInst.Members.DefineVar('startOfYear', TValue.CreateNative(@Native_Time_StartOfYear));
  TimeInst.Members.DefineVar('zoneOffset', TValue.CreateNative(@Native_Time_ZoneOffset));
  GEnvv.DefineVar('time', TValue.CreateObj(TimeInst)); // 
end;

initialization
  pascak_engine.RegisterTime2Natives := @InitTime2Natives;
finalization

end.