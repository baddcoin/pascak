unit pascak_http_h2;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_net,
  pascak_tls,
  pascak_h2,
  pascak_h2_hpack,
  pascak_h2_conn;

type
  TH2RateEntry = class
    Host: string;
    BackoffUntilTick: QWord;
    ConsecutiveErrors: Integer;
    LastAccessTick: QWord;
  end;

procedure InitHttpH2Natives(HttpInst: TInstanceValue);
procedure ShutdownHttpH2Subsystem;

implementation

var
  G_H2Pool: TH2Pool = nil;
  G_H2RateList: TList = nil;
  G_H2RateLock: TCriticalSection = nil;

{ ═══════════════════════════════════════════════════════════════
  Rate limiter — per-host backoff
  ═══════════════════════════════════════════════════════════════ }

procedure EnsureRateInit;
begin
  if not Assigned(G_H2RateLock) then
  begin
    G_H2RateLock := TCriticalSection.Create;
    G_H2RateList := TList.Create;
  end;
end;

function RateExtractHost(const URL: string): string;
var
  StartPos, EndPos: Integer;
begin
  Result := '';
  StartPos := Pos('://', URL);
  if StartPos = 0 then Exit;
  StartPos := StartPos + 3;
  EndPos := StartPos;
  while (EndPos <= Length(URL)) and (URL[EndPos] <> '/') do
    Inc(EndPos);
  if EndPos > StartPos then
    Result := LowerCase(Copy(URL, StartPos, EndPos - StartPos));
end;

function RateGetWaitMs(const Host: string): QWord;
var
  I: Integer;
  Entry: TH2RateEntry;
  NowTick: QWord;
begin
  Result := 0;
  if (Host = '') or (not Assigned(G_H2RateList)) then Exit;
  NowTick := GetTickCount64;
  G_H2RateLock.Acquire;
  try
    for I := 0 to G_H2RateList.Count - 1 do
    begin
      Entry := TH2RateEntry(G_H2RateList[I]);
      if Entry.Host = Host then
      begin
        Entry.LastAccessTick := NowTick;
        if Entry.BackoffUntilTick > NowTick then
          Result := Entry.BackoffUntilTick - NowTick
        else
          Result := 0;
        Exit;
      end;
    end;
  finally
    G_H2RateLock.Release;
  end;
end;

procedure RateRecordError(const Host: string);
var
  I: Integer;
  Entry: TH2RateEntry;
  NowTick, BackoffMs: QWord;
  ShiftAmt: Integer;
begin
  if Host = '' then Exit;
  EnsureRateInit;
  NowTick := GetTickCount64;
  G_H2RateLock.Acquire;
  try
    Entry := nil;
    for I := 0 to G_H2RateList.Count - 1 do
      if TH2RateEntry(G_H2RateList[I]).Host = Host then
      begin
        Entry := TH2RateEntry(G_H2RateList[I]);
        Break;
      end;
    if not Assigned(Entry) then
    begin
      Entry := TH2RateEntry.Create;
      Entry.Host := Host;
      G_H2RateList.Add(Entry);
    end;
    Inc(Entry.ConsecutiveErrors);
    Entry.LastAccessTick := NowTick;
    ShiftAmt := Entry.ConsecutiveErrors - 1;
    if ShiftAmt > 4 then ShiftAmt := 4;
    BackoffMs := QWord(1000) shl ShiftAmt;
    Entry.BackoffUntilTick := NowTick + BackoffMs;
  finally
    G_H2RateLock.Release;
  end;
end;

procedure RateReset(const Host: string);
var
  I: Integer;
begin
  if (Host = '') or (not Assigned(G_H2RateList)) then Exit;
  G_H2RateLock.Acquire;
  try
    for I := 0 to G_H2RateList.Count - 1 do
      if TH2RateEntry(G_H2RateList[I]).Host = Host then
      begin
        TH2RateEntry(G_H2RateList[I]).ConsecutiveErrors := 0;
        TH2RateEntry(G_H2RateList[I]).BackoffUntilTick := 0;
        Exit;
      end;
  finally
    G_H2RateLock.Release;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Native_Http_Get2Impl — main H2 request logic
  ═══════════════════════════════════════════════════════════════ }

function Native_Http_Get2Impl(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  URL, Host, Path, BodyStr, Rest, PoolKey: string;
  ExtraHeaders: THPACKHeaderArray;
  Port, Sock, ColonPos, SlashPos, SchemeEnd: Integer;
  Keys: TStringArray;
  i: Integer;
  HV: TValue;
  Ctx: TTLSContext;
  TLSConn: TTLSConnection;
  Negotiated: string;
  H2: TH2Connection;
  Resp: TH2Response;
  ResultDict, HeadersDict: TDictValue;
  Slot: TPoolSlot;
  IsCreator: Boolean;
  SlotErrMsg: string;
  WaitStart: QWord;
  TLSNoVerify: Boolean;
begin
  TLSNoVerify := GetEnvironmentVariable('PASCAK_TLS_NO_VERIFY') = '1';
  if (Args.Count < 1) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'http.get2(url, [headers], [body])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  URL := TValue(Args[0]).StrVal;
  BodyStr := '';
  SetLength(ExtraHeaders, 0);

  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtDict then
    begin
      Keys := TValue(Args[1]).DictVal.GetKeys;
      SetLength(ExtraHeaders, Length(Keys));
      for i := 0 to High(Keys) do
      begin
        ExtraHeaders[i].Name := LowerCase(Keys[i]);
        HV := TValue(Args[1]).DictVal.GetValueClone(Keys[i]);
        if Assigned(HV) then
        begin
          try
            if HV.DataType = dtString then
              ExtraHeaders[i].Value := HV.StrVal
            else
              ExtraHeaders[i].Value := TValueToString(HV, False);
          finally
            HV.Free;
          end;
        end
        else
          ExtraHeaders[i].Value := '';
      end;
    end;

  if Args.Count >= 3 then
    if TValue(Args[2]).DataType = dtString then
      BodyStr := TValue(Args[2]).StrVal;

  if Copy(LowerCase(URL), 1, 8) <> 'https://' then
  begin
    errMSG.callerror(139, 'http.get2: hanya https:// supported untuk h2',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;

  SchemeEnd := Pos('://', URL);
  Rest := Copy(URL, SchemeEnd + 3, Length(URL));
  SlashPos := Pos('/', Rest);
  if SlashPos = 0 then
  begin
    Host := Rest;
    Path := '/';
  end
  else
  begin
    Host := Copy(Rest, 1, SlashPos - 1);
    Path := Copy(Rest, SlashPos, Length(Rest));
  end;

  Port := 443;
  ColonPos := Pos(':', Host);
  if ColonPos > 0 then
  begin
    Port := StrToIntDef(Copy(Host, ColonPos + 1, Length(Host)), 443);
    Host := Copy(Host, 1, ColonPos - 1);
  end;

  PoolKey := LowerCase(Host) + ':' + IntToStr(Port);
  Sock := -1;
  Ctx := nil;
  TLSConn := nil;
  H2 := nil;
  Slot := nil;
  IsCreator := False;

  try
    if Assigned(G_H2Pool) then
      Slot := G_H2Pool.Acquire(PoolKey, IsCreator);

    if Assigned(Slot) and IsCreator then
    begin
      try
        if not NetConnect(Host, Port, 10000, Sock) then
          errMSG.callerror(145, 'http.get2: connect gagal - ' + NetLastError,
                           errMSG.xrow, errMSG.xcol);
        if not TLSInit then
          errMSG.callerror(144, 'http.get2: TLS tidak tersedia',
                           errMSG.xrow, errMSG.xcol);
        Ctx := GetSharedTLSContext(not TLSNoVerify);
        if not TLSConnectALPN(Ctx, Sock, Host, ['h2'], TLSConn, Negotiated) then
          errMSG.callerror(144, 'http.get2: TLS handshake gagal - ' + TLSConn.LastError,
                           errMSG.xrow, errMSG.xcol);
        if Negotiated <> 'h2' then
          errMSG.callerror(144, 'http.get2: server tidak support h2 (negotiated: ' + Negotiated + ')',
                           errMSG.xrow, errMSG.xcol);
        H2 := TH2Connection.Create(TLSConn, Host);
        if not H2.Open(10000) then
          errMSG.callerror(144, 'http.get2: H2 handshake gagal',
                           errMSG.xrow, errMSG.xcol);

        G_H2Pool.Publish(Slot, H2, TLSConn, Sock);
      except
        on E: Exception do
        begin
          SlotErrMsg := E.Message;
          G_H2Pool.FailCreate(Slot, SlotErrMsg);
          Slot.Release;
          Slot := nil;
          if Assigned(H2) then begin try H2.Free; except end; H2 := nil; end;
          if Assigned(TLSConn) then begin try TLSConn.Free; except end; TLSConn := nil; end;
          if Sock >= 0 then begin try NetClose(Sock); except end; Sock := -1; end;
          if Assigned(Ctx) then begin try Ctx.Release; except end; Ctx := nil; end;
          raise;
        end;
      end;
    end
    else if Assigned(Slot) and not IsCreator then
    begin
      if Slot.Creating then
      begin
        WaitStart := GetTickCount64;
        while Slot.Creating do
        begin
          if (GetTickCount64 - WaitStart) > 30000 then Break;
          Sleep(1);
        end;
      end;

      if Slot.Failed then
      begin
        SlotErrMsg := Slot.ErrorMsg;
        Slot.Release;
        Slot := nil;
        errMSG.callerror(144, 'http.get2: pool creation failed: ' + SlotErrMsg,
                         errMSG.xrow, errMSG.xcol);
      end;

      if not Assigned(Slot.Conn) then
      begin
        Slot.Release;
        Slot := nil;
        errMSG.callerror(144, 'http.get2: pool slot invalid',
                         errMSG.xrow, errMSG.xcol);
      end;

      H2 := Slot.Conn;
      TLSConn := Slot.TLSConn;
      Sock := Slot.Sock;
    end
    else
    begin
      if not NetConnect(Host, Port, 10000, Sock) then
        errMSG.callerror(145, 'http.get2: connect gagal - ' + NetLastError,
                         errMSG.xrow, errMSG.xcol);
      if not TLSInit then
        errMSG.callerror(144, 'http.get2: TLS tidak tersedia',
                         errMSG.xrow, errMSG.xcol);
      Ctx := GetSharedTLSContext(not TLSNoVerify);
      if not TLSConnectALPN(Ctx, Sock, Host, ['h2'], TLSConn, Negotiated) then
        errMSG.callerror(144, 'http.get2: TLS handshake gagal - ' + TLSConn.LastError,
                         errMSG.xrow, errMSG.xcol);
      if Negotiated <> 'h2' then
        errMSG.callerror(144, 'http.get2: server tidak support h2 (negotiated: ' + Negotiated + ')',
                         errMSG.xrow, errMSG.xcol);
      H2 := TH2Connection.Create(TLSConn, Host);
      if not H2.Open(10000) then
        errMSG.callerror(144, 'http.get2: H2 handshake gagal',
                         errMSG.xrow, errMSG.xcol);
    end;

    Resp := H2.Request('GET', Path, ExtraHeaders, BodyStr, 30000);

    if Resp.HasError then
    begin
      if Resp.Retryable then
        errMSG.callerror(144,
          'http.get2: request gagal (retryable, code=' + IntToStr(Resp.ErrorCode) +
          ') - ' + Resp.Error + ' — hint: retry on fresh connection',
          errMSG.xrow, errMSG.xcol)
      else
        errMSG.callerror(144,
          'http.get2: request gagal (fatal, code=' + IntToStr(Resp.ErrorCode) +
          ') - ' + Resp.Error,
          errMSG.xrow, errMSG.xcol);
    end;

    ResultDict := TDictValue.Create;
    try
      ResultDict.SetValue('status', TValue.CreateNum(Resp.Status));
      HeadersDict := TDictValue.Create;
      try
        for i := 0 to High(Resp.Headers) do
          HeadersDict.SetValue(Resp.Headers[i].Name,
            TValue.CreateStr(Resp.Headers[i].Value));
        ResultDict.SetValue('headers', TValue.CreateDict(HeadersDict));
      except
        HeadersDict.Free;
        raise;
      end;
      ResultDict.SetValue('body', TValue.CreateStr(string(Resp.Body)));
      ResultDict.SetValue('version', TValue.CreateStr('h2'));
      Result := TValue.CreateDict(ResultDict);
    except
      ResultDict.Free;
      raise;
    end;

  finally
    if Assigned(Slot) then
    begin
      Slot.Release;
      Slot := nil;
    end
    else
    begin
      if Assigned(H2) then begin try H2.Free; except end; H2 := nil; end;
      if Assigned(TLSConn) then begin try TLSConn.Free; except end; TLSConn := nil; end;
      if Sock >= 0 then begin try NetClose(Sock); except end; Sock := -1; end;
      if Assigned(Ctx) then begin try Ctx.Release; except end; Ctx := nil; end;
    end;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Native_HTTP_Get2 — retry wrapper
  ═══════════════════════════════════════════════════════════════ }

function Native_HTTP_Get2(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Attempt, MaxAttempts: Integer;
  Host: string;
  WaitMs: QWord;
  IsEnhance, IsRetryable: Boolean;
begin
  MaxAttempts := 3;
  Result := nil;

  Host := '';
  if (Args.Count >= 1) and Assigned(Args[0]) and
     (TValue(Args[0]).DataType = dtString) then
    Host := RateExtractHost(TValue(Args[0]).StrVal);

  for Attempt := 1 to MaxAttempts do
  begin
    WaitMs := RateGetWaitMs(Host);
    if WaitMs > QWord(5000) then
      raise Exception.Create(
        'http.get2: rate limited (backoff ' +
        IntToStr(Int64(WaitMs div 1000)) + 's > 5s cap) — ' +
        'retry from caller with backoff');
    if WaitMs > 0 then
      Sleep(Cardinal(WaitMs));

    try
      Result := Native_Http_Get2Impl(Args, CallEnv);
      RateReset(Host);
      Exit;
    except
      on E: Exception do
      begin
        IsEnhance := (Pos('ENHANCE_YOUR_CALM', E.Message) > 0) or
                     (Pos('code=11', E.Message) > 0);
        if IsEnhance then
          RateRecordError(Host);

        IsRetryable := (Pos('(retryable,', E.Message) > 0) or
                        (Pos('connection closed', E.Message) > 0) or
                        (Pos('GOAWAY received', E.Message) > 0);

        if IsRetryable and (Attempt < MaxAttempts) then
        begin
          if not IsEnhance then
            Sleep(100 shl (Attempt - 1));
          Continue;
        end;
        raise;
      end;
    end;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Native_HTTPSync2 — worker-safe wrapper
  ═══════════════════════════════════════════════════════════════ }

function Native_HTTPSync2(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  PackedArgs: TValue;
  ErrDict: TDictValue;
  RealArgs: TObjectList;
  I: Integer;
begin
  Result := TValue.CreateNull;
  if (Args.Count < 1) or (not Assigned(Args[0])) or
     (TValue(Args[0]).DataType <> dtArray) then Exit;

  PackedArgs := TValue(Args[0]);
  RealArgs := TObjectList.Create(False);
  try
    PackedArgs.ArrayVal.FLock.Acquire;
    try
      for I := 0 to PackedArgs.ArrayVal.Count - 1 do
        RealArgs.Add(PackedArgs.ArrayVal[I]);
    finally
      PackedArgs.ArrayVal.FLock.Release;
    end;
    try
      Result := Native_HTTP_Get2(RealArgs, CallEnv);
    except
      on E: Exception do
      begin
        ErrDict := TDictValue.Create;
        try
          ErrDict.SetValue('error', TValue.CreateStr(E.Message));
          ErrDict.SetValue('__worker_crash', TValue.CreateBool(True));
          ErrDict.SetValue('__worker_kind', TValue.CreateStr(E.ClassName));
          Result := TValue.CreateDict(ErrDict);
        except
          ErrDict.Free;
          raise;
        end;
      end;
    end;
  finally
    RealArgs.Free;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Native_HTTP_Get2Async — enqueue to worker pool
  ═══════════════════════════════════════════════════════════════ }

function Native_HTTP_Get2Async(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Callback, PackedArgs, FuncVal: TValue;
  Ctx: TEngineContext;
  I, NonCbCount: Integer;
  PackList: TValueList;
begin
  Result := TValue.CreateNull;
  if (Args.Count < 2) or (Args.Count > 4) then
  begin
    errMSG.callerror(140,
      'http.get2Async(url, [headers], [body], callback)',
      errMSG.xrow, errMSG.xcol);
    Exit;
  end;

  if (not Assigned(Args[0])) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'http.get2Async: url harus string',
                     errMSG.xrow, errMSG.xcol);
    Exit;
  end;

  Callback := TValue(Args[Args.Count - 1]);
  if (not Assigned(Callback)) or (Callback.DataType <> dtFunction) then
  begin
    errMSG.callerror(140,
      'http.get2Async: argumen terakhir harus function callback',
      errMSG.xrow, errMSG.xcol);
    Exit;
  end;

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
  begin
    errMSG.callerror(144, 'http.get2Async: worker pool tidak tersedia',
                     errMSG.xrow, errMSG.xcol);
    Exit;
  end;
  EnsureWorkerPoolForCtx(Ctx);

  NonCbCount := Args.Count - 1;
  PackList := TValueList.Create(True);
  try
    for I := 0 to NonCbCount - 1 do
      if Assigned(Args[I]) then
        PackList.Add(TValue(Args[I]).Clone)
      else
        PackList.Add(TValue.CreateNull);
    PackedArgs := TValue.CreateArray(PackList);
  except
    PackList.Free;
    raise;
  end;

  FuncVal := TValue.CreateNative(@Native_HTTPSync2);
  try
    EnsureWorkerPoolForCtx(Ctx);
    Ctx.WorkerPool.EnqueueTask(FuncVal, PackedArgs, Callback);
  finally
    FuncVal.Free;
    PackedArgs.Free;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Pool stats/config/clear
  ═══════════════════════════════════════════════════════════════ }

function Native_HTTP_Get2PoolStats(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  D: TDictValue;
begin
  D := TDictValue.Create;
  try
    if Assigned(G_H2Pool) then
    begin
      D.SetValue('hits', TValue.CreateNum(G_H2Pool.GetHits));
      D.SetValue('misses', TValue.CreateNum(G_H2Pool.GetMisses));
      D.SetValue('idle', TValue.CreateNum(G_H2Pool.GetIdleCount));
      D.SetValue('maxPerHost', TValue.CreateNum(G_H2Pool.MaxPerHost));
      D.SetValue('idleMs', TValue.CreateNum(G_H2Pool.IdleMs));
    end
    else
    begin
      D.SetValue('hits', TValue.CreateNum(0));
      D.SetValue('misses', TValue.CreateNum(0));
      D.SetValue('idle', TValue.CreateNum(0));
      D.SetValue('maxPerHost', TValue.CreateNum(0));
      D.SetValue('idleMs', TValue.CreateNum(0));
    end;
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function Native_HTTP_Get2PoolConfig(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'http.get2PoolConfig(maxPerHost, [idleMs])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  if Assigned(G_H2Pool) then
  begin
    G_H2Pool.MaxPerHost := Trunc(TValue(Args[0]).NumVal);
    if (Args.Count = 2) and (TValue(Args[1]).DataType = dtNumeric) then
      G_H2Pool.IdleMs := Trunc(TValue(Args[1]).NumVal);
  end;
  Result := TValue.CreateBool(True);
end;

function Native_HTTP_Get2PoolClear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Assigned(G_H2Pool) then
    G_H2Pool.Clear;
  Result := TValue.CreateBool(True);
end;

{ ═══════════════════════════════════════════════════════════════
  Hook implementation
  ═══════════════════════════════════════════════════════════════ }

procedure InitHttpH2Natives(HttpInst: TInstanceValue);
begin
  if not Assigned(HttpInst) then Exit;

  // Lazy init G_H2Pool
  if not Assigned(G_H2Pool) then
    G_H2Pool := TH2Pool.Create(8, 30000);

  HttpInst.Members.DefineVar('get2',          TValue.CreateNative(@Native_HTTP_Get2));
  HttpInst.Members.DefineVar('get2Async',     TValue.CreateNative(@Native_HTTP_Get2Async));
  HttpInst.Members.DefineVar('get2PoolStats', TValue.CreateNative(@Native_HTTP_Get2PoolStats));
  HttpInst.Members.DefineVar('get2PoolConfig',TValue.CreateNative(@Native_HTTP_Get2PoolConfig));
  HttpInst.Members.DefineVar('get2PoolClear', TValue.CreateNative(@Native_HTTP_Get2PoolClear));
end;

procedure ShutdownHttpH2Subsystem;
begin
  if Assigned(G_H2Pool) then
  begin
    try G_H2Pool.Clear; except end;
    try G_H2Pool.Free; except end;
    G_H2Pool := nil;
  end;
end;


var
  i: Integer;

initialization
  pascak_engine.RegisterHttpH2Natives := @InitHttpH2Natives;
  pascak_engine.ShutdownHttpH2Subsystem := @ShutdownHttpH2Subsystem;

finalization
  if Assigned(G_H2RateList) then
  begin
    for i := 0 to G_H2RateList.Count - 1 do
      if Assigned(G_H2RateList[i]) then
        TH2RateEntry(G_H2RateList[i]).Free;
    try G_H2RateList.Free; except end;
    G_H2RateList := nil;
  end;
  if Assigned(G_H2RateLock) then
  begin
    try G_H2RateLock.Free; except end;
    G_H2RateLock := nil;
  end;
end.