unit pascak_HTTPLib;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, fgl, contnrs, dynlibs,
  pascak_engine,
  pascak_error_handler,        
  pascak_runtime_types,
  pascak_sandbox,
  pascak_vm_instruction_types,
  
  pascak_string,
  pascak_tls,
  pascak_runtime_globals,
  pascak_net,
  pascak_http;


//type
  procedure InitHTTPLibNatives(Env: TSymbolTable);


implementation

// Native: http.serve(port, handler) → serverHandle
// Handler = lambda(req) → res dict
function Native_HTTP_Serve(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Port, Handle, Sock: Integer;
  Handler: TValue;
  E: PHTTPServerEntry;
begin
  if (Args.Count <> 2) or 
     (TValue(Args[0]).DataType <> dtNumeric) or
     not (TValue(Args[1]).DataType in [dtFunction, dtNative]) then
  begin
    errMSG.callerror(140, 'http.serve(port, handler) butuh (int, function)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Port := Trunc(TValue(Args[0]).NumVal);
  Handler := TValue(Args[1]);
  
  if (Port < 1) or (Port > 65535) then
  begin
    errMSG.callerror(138, 'http.serve: port harus 1..65535',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  // Listen on 0.0.0.0:Port
  if not NetListen('0.0.0.0', Port, Sock) then
  begin
    errMSG.callerror(145, 'http.serve: listen gagal — ' + NetLastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Handle := AllocHTTPServer;
  E := GetHTTPServer(Handle);
  E^.ListenSock := Sock;
  E^.Port := Port;
  E^.Handler := Handler.Clone;
  
  Result := TValue.CreateNum(Handle);
end;




function Native_HTTP_ServeTLS(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Port, Handle, Sock: Integer;
  CertPath, KeyPath, SafeCert, SafeKey, HomeDir: string;
  Handler: TValue;
  E: PHTTPServerEntry;
  Ctx: TLSServerContext;
  Msg:string;
begin
  if (Args.Count <> 4) or 
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) or
     not (TValue(Args[3]).DataType in [dtFunction, dtNative]) then
  begin
    errMSG.callerror(140, 'http.serveTLS(port, cert, key, handler) butuh (int, str, str, fn)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Port := Trunc(TValue(Args[0]).NumVal);
  CertPath := TValue(Args[1]).StrVal;
  KeyPath := TValue(Args[2]).StrVal;
  Handler := TValue(Args[3]);
  
  if (Port < 1) or (Port > 65535) then
  begin
    errMSG.callerror(138, 'http.serveTLS: port harus 1..65535',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  // Sandbox: absolute path di $HOME diizinkan (untuk cert dev)
  HomeDir := GetEnvironmentVariable('HOME');
  
  if (Length(CertPath) > 0) and (CertPath[1] = '/') and
     (HomeDir <> '') and (Copy(CertPath, 1, Length(HomeDir)) = HomeDir) then
    SafeCert := CertPath
  else
    SafeCert := GetSafeSandboxedPath(CertPath);
  
  if (Length(KeyPath) > 0) and (KeyPath[1] = '/') and
     (HomeDir <> '') and (Copy(KeyPath, 1, Length(HomeDir)) = HomeDir) then
    SafeKey := KeyPath
  else
    SafeKey := GetSafeSandboxedPath(KeyPath);
  
  if not TLSInit then
  begin
    errMSG.callerror(144, 'http.serveTLS: libssl tidak tersedia',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Ctx := TLSServerContext.Create(SafeCert, SafeKey);
  if not Ctx.IsValid then
  begin
    Msg := Ctx.LastError;
    Ctx.Release;
    errMSG.callerror(144, 'http.serveTLS: ' + Msg, errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  if not NetListen('0.0.0.0', Port, Sock) then
  begin
    Ctx.Release;
    errMSG.callerror(145, 'http.serveTLS: listen gagal — ' + NetLastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Handle := AllocHTTPServer;
  E := GetHTTPServer(Handle);
  E^.ListenSock := Sock;
  E^.Port := Port;
  E^.Handler := Handler.Clone;
  E^.IsTLS := True;
  E^.TLSContext := Pointer(Ctx);   // refcount = 1 (kami hold)
  E^.TLSCert := SafeCert;
  E^.TLSKey := SafeKey;
  
  Result := TValue.CreateNum(Handle);
end;

function Native_HTTP_Listen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle, Sock, ClientSock: Integer;
  LocalHandler: TValue;
  E: PHTTPServerEntry;
  Buffer, Chunk: RawByteString;
  ReqMethod, ReqPath, ReqQuery, ReqVersion: string;
  ReqBody: RawByteString;
  ReqNames, ReqValues: TStringList;
  RespStatus: Integer;
  RespStatusText: string;
  RespBody: RawByteString;
  RespNames, RespValues: TStringList;
  Parsed: Integer;
  ParseErr: string;
  RawRes, ReqVal: TValue;
  ResponseBytes: RawByteString;
  MiniVM: TVM;
  TempChunk: TChunk;
  RequestCount, ConnRequestCount: Int64;
  R, i: Integer;
  Keys: TStringArray;
  StatusVal, HeadersVal, BodyVal, HeaderItemVal: TValue;
  FileVal, CookiesVal, CKItemVal: TValue;
  CKKeys: TStringArray;
  CKNames, CKValues: TStringList;
  CookieHeader: string;
  SafePath: string;
  FileStream: TFileStream;
  CookiesDict, ReqDict, HeadersDict: TDictValue;
  ConnectionClose: Boolean;
  ConnIdleTimeout: Boolean;
  HandlerStart, RequestTick: QWord;
  Elapsed: QWord;
  RidValue: string;
  LogLine: string;
  j: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'http.listen(serverHandle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Handle := Trunc(TValue(Args[0]).NumVal);
  E := GetHTTPServer(Handle);
  if E = nil then
  begin
    errMSG.callerror(144, 'http.listen: server handle tidak valid',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Sock := E^.ListenSock;
  LocalHandler := E^.Handler;
  RequestCount := 0;

  ReqNames := TStringList.Create;
  ReqValues := TStringList.Create;
  RespNames := TStringList.Create;
  RespValues := TStringList.Create;
  CKNames := TStringList.Create;
  CKValues := TStringList.Create;

  try
    while True do
    begin
      if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
      if E^.StopRequested then Break;

      if not NetAcceptTimeout(Sock, 1000, ClientSock) then
        Continue;

      ConnRequestCount := 0;
      ConnectionClose := False;

      // ─── A.1c: keep-alive loop ───
      while (not ConnectionClose) and
            (ConnRequestCount < KEEPALIVE_MAX_REQUESTS) and
            (InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0) do
      begin
        Buffer := '';
        ParseErr := '';
        Parsed := 0;
        ReqMethod := '';
        ReqPath := '';
        ReqQuery := '';
        ReqVersion := '';
        ReqBody := '';
        ReqNames.Clear;
        ReqValues.Clear;
        RespStatus := 200;
        RespStatusText := 'OK';
        RespBody := '';
        RespNames.Clear;
        RespValues.Clear;
        CKNames.Clear;
        CKValues.Clear;
        RidValue := '';

        ConnIdleTimeout := False;
        RequestTick := GetTickCount64;

        // ─── Read request with idle timeout ───
        while Length(Buffer) < HTTP_MAX_HEADER_BYTES do
        begin
          R := NetRecvTimeout(ClientSock, 4096,
                              KEEPALIVE_TIMEOUT_MS, Chunk);
          if R = 0 then
          begin
            ConnIdleTimeout := True;
            Break;
          end;
          if R < 0 then
          begin
            ConnIdleTimeout := True;
            Break;
          end;
          Buffer := Buffer + Chunk;
          if ParseRawHTTPRequest(Buffer,
              ReqMethod, ReqPath, ReqQuery, ReqVersion,
              ReqNames, ReqValues, ReqBody,
              Parsed, ParseErr) then
            Break;
          if ParseErr <> 'incomplete headers' then
            Break;
        end;

        if ConnIdleTimeout then
          Break;   // back to accept

        if Parsed <= 0 then
        begin
          RespStatus := 400;
          RespStatusText := 'Bad Request';
          RespNames.Add('Content-Type');
          RespValues.Add('text/plain');
          RespBody := RawByteString('400 Bad Request: ' + ParseErr);
          ConnectionClose := True;
        end
        else
        begin
          // ─── Determine keep-alive vs close ───
          ConnectionClose := False;
          if ReqVersion = 'HTTP/1.0' then
          begin
            ConnectionClose := True;
            for i := 0 to ReqNames.Count - 1 do
              if SameText(ReqNames[i], 'Connection') and
                 SameText(ReqValues[i], 'keep-alive') then
              begin
                ConnectionClose := False;
                Break;
              end;
          end
          else
          begin
            for i := 0 to ReqNames.Count - 1 do
              if SameText(ReqNames[i], 'Connection') and
                 SameText(ReqValues[i], 'close') then
              begin
                ConnectionClose := True;
                Break;
              end;
          end;

          // ─── Build req dict ───
          ReqDict := TDictValue.Create;
          HeadersDict := TDictValue.Create;
          CookiesDict := TDictValue.Create;
          try
            for i := 0 to ReqNames.Count - 1 do
              HeadersDict.SetValue(ReqNames[i], TValue.CreateStr(ReqValues[i]));

            CookieHeader := '';
            for i := 0 to ReqNames.Count - 1 do
              if SameText(ReqNames[i], 'Cookie') then
              begin
                CookieHeader := ReqValues[i];
                Break;
              end;

            if CookieHeader <> '' then
            begin
              ParseCookieHeader(CookieHeader, CKNames, CKValues);
              for i := 0 to CKNames.Count - 1 do
                CookiesDict.SetValue(CKNames[i], TValue.CreateStr(CKValues[i]));
            end;

            // A.8 — Request ID
            if GHTTPTraceEnabled then
            begin
              RidValue := '';
              for i := 0 to ReqNames.Count - 1 do
                if SameText(ReqNames[i], GHTTPTraceHeader) then
                begin
                  RidValue := ReqValues[i];
                  Break;
                end;
              if RidValue = '' then
                RidValue := GenerateRequestID;
              ReqDict.SetValue('requestId', TValue.CreateStr(RidValue));
            end;

            ReqDict.SetValue('method', TValue.CreateStr(ReqMethod));
            ReqDict.SetValue('path', TValue.CreateStr(ReqPath));
            ReqDict.SetValue('query', TValue.CreateStr(ReqQuery));
            ReqDict.SetValue('version', TValue.CreateStr(ReqVersion));
            ReqDict.SetValue('headers', TValue.CreateDict(HeadersDict));
            ReqDict.SetValue('cookies', TValue.CreateDict(CookiesDict));
            ReqDict.SetValue('body', TValue.CreateStr(RawToStr(ReqBody)));
            ReqVal := TValue.CreateDict(ReqDict);
          except
            ReqDict.Free;
            raise;
          end;

          // ─── Invoke handler ───
          HandlerStart := GetTickCount64;
          RawRes := nil;
          MiniVM := TVM.Create(CallEnv);
          TempChunk := TChunk.Create;
          try
            TempChunk.AddInstruction(opcConstant,
              TempChunk.AddConstant(LocalHandler.Clone));
            TempChunk.AddInstruction(opcConstant,
              TempChunk.AddConstant(ReqVal.Clone));
            TempChunk.AddInstruction(opcCall, 1);
            TempChunk.AddInstruction(opcReturn);
            RawRes := MiniVM.Run(TempChunk);
          finally
            TempChunk.Free;
            MiniVM.Free;
            ReqVal.Free;
          end;

          Elapsed := GetTickCount64 - HandlerStart;

          // ─── Apply response ───
          if Assigned(RawRes) and (RawRes.DataType = dtDict) then
          begin
            StatusVal := RawRes.DictVal.GetValueClone('status');
            if Assigned(StatusVal) then
            begin
              if StatusVal.DataType = dtNumeric then
                RespStatus := Trunc(StatusVal.NumVal);
              StatusVal.Free;
            end;

            HeadersVal := RawRes.DictVal.GetValueClone('headers');
            if Assigned(HeadersVal) and (HeadersVal.DataType = dtDict) then
            begin
              Keys := HeadersVal.DictVal.GetKeys;
              for i := 0 to High(Keys) do
              begin
                HeaderItemVal := HeadersVal.DictVal.GetValueClone(Keys[i]);
                if Assigned(HeaderItemVal) and (HeaderItemVal.DataType = dtString) then
                begin
                  RespNames.Add(Keys[i]);
                  RespValues.Add(HeaderItemVal.StrVal);
                end;
                HeaderItemVal.Free;
              end;
            end;
            if Assigned(HeadersVal) then HeadersVal.Free;

            BodyVal := RawRes.DictVal.GetValueClone('body');
            if Assigned(BodyVal) then
            begin
              if BodyVal.DataType = dtString then
                RespBody := StrToRaw(BodyVal.StrVal);
              BodyVal.Free;
            end;

            FileVal := RawRes.DictVal.GetValueClone('file');
            if Assigned(FileVal) and (FileVal.DataType = dtString) then
            begin
              try
                SafePath := GetSafeSandboxedPath(FileVal.StrVal);
              except
                SafePath := '';
              end;

              if (SafePath <> '') and FileExists(SafePath) then
              begin
                try
                  FileStream := TFileStream.Create(SafePath,
                    fmOpenRead or fmShareDenyNone);
                  try
                    SetLength(RespBody, FileStream.Size);
                    if FileStream.Size > 0 then
                      FileStream.ReadBuffer(RespBody[1], FileStream.Size);
                  finally
                    FileStream.Free;
                  end;
                  if RespNames.IndexOf('Content-Type') < 0 then
                  begin
                    RespNames.Add('Content-Type');
                    RespValues.Add(MimeTypeFromExt(SafePath));
                  end;
                except
                  RespStatus := 500;
                  RespStatusText := 'Internal Server Error';
                  RespBody := RawByteString('500 File read error');
                end;
              end
              else
              begin
                RespStatus := 404;
                RespStatusText := 'Not Found';
                RespBody := RawByteString('404 File not found');
              end;
            end;
            if Assigned(FileVal) then FileVal.Free;

            CookiesVal := RawRes.DictVal.GetValueClone('cookies');
            if Assigned(CookiesVal) and (CookiesVal.DataType = dtDict) then
            begin
              CKKeys := CookiesVal.DictVal.GetKeys;
              for i := 0 to High(CKKeys) do
              begin
                CKItemVal := CookiesVal.DictVal.GetValueClone(CKKeys[i]);
                if Assigned(CKItemVal) and (CKItemVal.DataType = dtString) then
                begin
                  RespNames.Add('Set-Cookie');
                  RespValues.Add(CKKeys[i] + '=' + CKItemVal.StrVal + '; Path=/');
                end;
                if Assigned(CKItemVal) then CKItemVal.Free;
              end;
            end;
            if Assigned(CookiesVal) then CookiesVal.Free;
          end;
          if Assigned(RawRes) then RawRes.Free;

          // A.8 — Echo request ID
          if GHTTPTraceEnabled and GHTTPTraceResponseHeader and
             (RidValue <> '') then
          begin
            RespNames.Add(GHTTPTraceHeader);
            RespValues.Add(RidValue);
          end;

          // A.6 — Request logging
          if GHTTPLogEnabled and (GHTTPLogExclude.IndexOf(ReqPath) < 0) then
          begin
            LogLine := '';
            if GHTTPTraceEnabled and (RidValue <> '') then
              LogLine := '[' + RidValue + '] ';
            LogLine := LogLine + ReqMethod + ' ' + ReqPath + ' ' +
                       IntToStr(RespStatus) + ' ' +
                       IntToStr(Elapsed) + 'ms ' +
                       IntToStr(Length(RespBody)) + 'b';
            if (GHTTPLogSlowMs > 0) and (Elapsed >= QWord(GHTTPLogSlowMs)) then
              LogWriteInternal(2, LogLine + ' (SLOW)')
            else
              LogWriteInternal(1, LogLine);
          end;
        end;

        // ─── A.1c: Connection header ───
        // Strip any existing Connection header from handler
        j := 0;
        while j < RespNames.Count do
        begin
          if SameText(RespNames[j], 'Connection') or
             SameText(RespNames[j], 'Keep-Alive') then
          begin
            RespNames.Delete(j);
            RespValues.Delete(j);
          end
          else
            Inc(j);
        end;

        if ConnectionClose then
        begin
          RespNames.Add('Connection');
          RespValues.Add('close');
        end
        else
        begin
          RespNames.Add('Connection');
          RespValues.Add('keep-alive');
          RespNames.Add('Keep-Alive');
          RespValues.Add('timeout=' +
            IntToStr(KEEPALIVE_TIMEOUT_MS div 1000) +
            ', max=' + IntToStr(KEEPALIVE_MAX_REQUESTS));
        end;

        ResponseBytes := BuildHTTPResponseRaw(RespStatus, RespStatusText,
          RespNames, RespValues, RespBody);
        NetSend(ClientSock, ResponseBytes);

        Inc(ConnRequestCount);
        Inc(RequestCount);
      end;

      NetClose(ClientSock);
    end;
  finally
    ReqNames.Free;
    ReqValues.Free;
    RespNames.Free;
    RespValues.Free;
    CKNames.Free;
    CKValues.Free;
  end;

  Result := TValue.CreateNum(RequestCount);
end;

function Native_HTTP_ListenAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle, Sock, ClientSock: Integer;
  LocalHandler: TValue;
  E: PHTTPServerEntry;
  Ctx: TEngineContext;
  FuncVal, ArgsArr: TValue;
  ClientList: TValueList;
  RequestCount: Int64;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138,
      'http.listenAsync(serverHandle) butuh 1 argumen numeric',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Handle := Trunc(TValue(Args[0]).NumVal);
  E := GetHTTPServer(Handle);
  if E = nil then
  begin
    errMSG.callerror(144,
      'http.listenAsync: server handle tidak valid',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Sock := E^.ListenSock;
  LocalHandler := E^.Handler;
  RequestCount := 0;

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
  begin
    errMSG.callerror(144,
      'http.listenAsync: worker pool tidak tersedia',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  while True do
  begin
    if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
    if E^.StopRequested then Break;

    // Accept dengan timeout 500ms agar responsif ke stop flag
    if not NetAcceptTimeout(Sock, 500, ClientSock) then
      Continue;

    // Enqueue ke worker pool
    ClientList := TValueList.Create(True);
    try
      ClientList.Add(TValue.CreateNum(ClientSock));
      ClientList.Add(LocalHandler.Clone);
      ClientList.Add(TValue.CreateBool(E^.IsTLS));
      if E^.IsTLS and Assigned(E^.TLSContext) then
        ClientList.Add(TValue.CreatePtr(E^.TLSContext))
      else
        ClientList.Add(TValue.CreatePtr(nil));
      ArgsArr := TValue.CreateArray(ClientList);    
    except
      ClientList.Free;
      raise;
    end;

    FuncVal := TValue.CreateNative(@Worker_HandleClient);
    try
      try
        EnsureWorkerPoolForCtx(Ctx);
        Ctx.WorkerPool.EnqueueTask(FuncVal, ArgsArr, nil);
        Inc(RequestCount);
      except
        // Kalau enqueue gagal (mis. pool shutdown), tutup socket
        NetClose(ClientSock);
        raise;
      end;
    finally
      FuncVal.Free;
      ArgsArr.Free;
    end;
  end;

  Result := TValue.CreateNum(RequestCount);
end;

// Native: http.closeServer(handle) → bool
function Native_HTTP_CloseServer(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Handle: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'http.closeServer(handle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Handle := Trunc(TValue(Args[0]).NumVal);
  FreeHTTPServer(Handle);
  Result := TValue.CreateBool(True);
end;

// http.stop(handle) — graceful shutdown: selesaikan request aktif,
// lalu keluar dari listen loop
function Native_HTTP_Stop(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle: Integer;
  E: PHTTPServerEntry;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'http.stop(handle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Handle := Trunc(TValue(Args[0]).NumVal);
  E := GetHTTPServer(Handle);
  if E = nil then
    Exit(TValue.CreateBool(False));

  // ✅ S-4: hanya set flag. Listen loop akan cek dan exit
  // setelah request aktif selesai.
  E^.StopRequested := True;
  Result := TValue.CreateBool(True);
end;

// Native: http.get(url) → {status, headers, body}
// Only HTTP (no HTTPS yet)
function Native_HTTP_Request(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Method, URL, Host, Path, BodyStr: string;
  HeadersList: TStringList;
  Port, Sock: Integer;
  ColonPos, SlashPos, SchemeEnd: Integer;
  RawReq, RespBuf, Chunk, BodySlice: RawByteString;
  R, HeaderEnd, BodyStart: Integer;
  ResultDict, HeadersDict: TDictValue;
  StatusLine, HeaderBlock: string;
  Lines: TStringArray;
  i, Space1, Space2, Colon: Integer;
  HdrName, HdrValue: string;

  Keys: TStringArray;
  HV: TValue;
  Rest: string;
  StatusText2: string;
  OldHeaderVal: TValue;
  
  UseTLS: Boolean;
  DefaultPort: Integer;
  TLSConn: TTLSConnection;
  TLSContextLocal: TTLSContext;
  
  // ✅ TLS verify + header override
  NoVerifyEnv: string;
  VerifyEnabled: Boolean;
  hIdx: Integer;
  hLine, hName, hVal: string;
        
  ErrDetail: string; 

  // A.1 — Pool
  PoolKey: string;
  PooledConn: PHTTPPooledConn;
  ContentLength: integer;
  ResContentLength: Integer;
  ResConnClose: Boolean;
  ResChunked: Boolean;
  ZeroReads: Integer;
  ChunkBody: RawByteString;
  ChunkComplete: Boolean;
  Reusable: Boolean;
  HeaderParsed: Boolean;
  hdrLines: TStringArray;
  hdrIdx: Integer;
  hdrLine: string;
  
  procedure DBG_HTTP(const Msg: string);
  begin
    {$IFDEF HTTP_DEBUG}
    WriteLn(ErrOutput, '[http] ', Msg);
    Flush(ErrOutput);
    {$ENDIF}
  end;

begin
  if (Args.Count < 2) or (Args.Count > 4) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 
      'http.request(method, url, [headers], [body])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  Method := UpperCase(TValue(Args[0]).StrVal);
  URL := TValue(Args[1]).StrVal;
  HeadersList := nil;
  BodyStr := '';
  
  if Args.Count >= 3 then
    if TValue(Args[2]).DataType = dtDict then
    begin
      HeadersList := TStringList.Create;
      Keys := TValue(Args[2]).DictVal.GetKeys;              // ← assignment biasa
      for i := 0 to High(Keys) do
      begin
        HV := TValue(Args[2]).DictVal.GetValueClone(Keys[i]);  // ← assignment biasa
        if Assigned(HV) and (HV.DataType = dtString) then
          HeadersList.Add(Keys[i] + ': ' + HV.StrVal);
        HV.Free;
      end;
    end;
  
  if Args.Count >= 4 then
    if TValue(Args[3]).DataType = dtString then
      BodyStr := TValue(Args[3]).StrVal;
  
  try
    SchemeEnd := Pos('://', URL);
    if SchemeEnd = 0 then
    begin
      errMSG.callerror(139, 'http.request: URL harus http://... atau https://...',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNull);
    end;
    
    UseTLS := (Copy(URL, 1, 5) = 'https') or (Copy(URL, 1, 5) = 'HTTPS');
    DefaultPort := 80;
    if UseTLS then DefaultPort := 443;
    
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
    
    ColonPos := Pos(':', Host);
    if ColonPos > 0 then
    begin
      Port := StrToIntDef(Copy(Host, ColonPos + 1, Length(Host)), DefaultPort);
      Host := Copy(Host, 1, ColonPos - 1);
    end
    else
      Port := DefaultPort;
    
    DBG_HTTP('URL parsed: host=' + Host + ' port=' + IntToStr(Port) + ' path=' + Path);
    
    // Determine verify BEFORE pool key (affects pool identity)
    if UseTLS then
    begin
      if GDangerousEnvAllowed then
        NoVerifyEnv := GetEnvironmentVariable('PASCAK_TLS_NO_VERIFY')
      else
        NoVerifyEnv := '';
      VerifyEnabled := NoVerifyEnv <> '1';
      if VerifyEnabled and Assigned(HeadersList) then
      begin
        hIdx := 0;
        while hIdx < HeadersList.Count do
        begin
          hLine := HeadersList[hIdx];
          ColonPos := Pos(':', hLine);
          if ColonPos > 0 then
          begin
            hName := Trim(Copy(hLine, 1, ColonPos - 1));
            hVal := Trim(Copy(hLine, ColonPos + 1, Length(hLine)));
            if (LowerCase(hName) = 'x-pascak-no-verify') and (hVal = '1') then
            begin
              VerifyEnabled := False;
              Break;
            end;
          end;
          Inc(hIdx);
        end;
      end;
    end
    else
      VerifyEnabled := True;
    
    // Build pool key
    PoolKey := Host + ':' + IntToStr(Port) + ':' +
               IfThen(UseTLS, 'T', 'P') + ':' +
               IfThen(VerifyEnabled, 'V', 'N');
 
    Sock := -1;
    // Try pool first
    PooledConn := nil;
    if Assigned(GHTTPPoolLock) then
      PooledConn := HTTPPoolGet(PoolKey);

    if Assigned(PooledConn) then
    begin
      Sock := PooledConn^.Sock;
      TLSConn := PooledConn^.TLSConn;
      TLSContextLocal := PooledConn^.TLSContextRef;
      PooledConn^.TLSConn := nil;
      PooledConn^.TLSContextRef := nil;
      PooledConn^.Sock := -1;
      Dispose(PooledConn);
      Inc(GHTTPPoolHits);
      DBG_HTTP('pool HIT — reusing conn');
    end
    else
    begin
      Inc(GHTTPPoolMisses);
      DBG_HTTP('pool MISS — new connect');
      if not NetConnect(Host, Port, HTTP_CLIENT_TIMEOUT, Sock) then
      begin
        errMSG.callerror(145, 'http.request: connect gagal — ' + NetLastError,
                         errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
    end;
    
    // ✅ E-2: wrap dengan TLS jika https://
    // A.1: skip handshake kalau pool hit (TLSConn sudah connected)
    if UseTLS and (not Assigned(TLSConn)) then
    begin
      if not TLSInit then
      begin
        NetClose(Sock);
        errMSG.callerror(144, 'http.request: TLS tidak tersedia (libssl belum di-load)',
                         errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
    
      TLSContextLocal := GetSharedTLSContext(VerifyEnabled);
      if not Assigned(TLSContextLocal) then
      begin
        NetClose(Sock);
        errMSG.callerror(144, 'http.request: gagal buat TLS context',
                         errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
    
      if not TLSConnect(TLSContextLocal, Sock, Host, TLSConn) then
      begin
        ErrDetail := 'http.request: TLS handshake gagal — ' + TLSConn.LastError;
    
        if Assigned(TLSConn) then
        begin
          TLSConn.Release;
          TLSConn := nil;
        end;
        if Assigned(TLSContextLocal) then
        begin
          TLSContextLocal.Release;
          TLSContextLocal := nil;
        end;
        NetClose(Sock);
    
        errMSG.callerror(144, ErrDetail, errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
    
      DBG_HTTP('TLS handshake OK');
    end;
    
    // A.1: force keep-alive for pooling
    if not Assigned(HeadersList) then
      HeadersList := TStringList.Create;
    HeadersList.Add('Connection: keep-alive');
    HeadersList.Add('Accept-Encoding: identity');
   
    try
      RawReq := BuildHTTPRequest(Method, Path, Host, HeadersList, StrToRaw(BodyStr));
      DBG_HTTP('sending request, len=' + IntToStr(Length(RawReq)));
      if UseTLS then
      begin
        if TLSSend(TLSConn, RawReq) < 0 then
        begin
          errMSG.callerror(144, 'http.request: TLS send gagal — ' + TLSConn.LastError,
                           errMSG.xrow, errMSG.xcol);
          Exit(TValue.CreateNull);
        end;
      end
      else
      begin
        if NetSend(Sock, RawReq) < 0 then
        begin
          errMSG.callerror(144, 'http.request: send gagal', errMSG.xrow, errMSG.xcol);
          Exit(TValue.CreateNull);
        end;
      end;
      
      RespBuf := '';
      HeaderEnd := -1;
      ContentLength := -1;
      ResContentLength := -1;
      ResConnClose := False;
      ResChunked := False;
      ChunkComplete := False;
      HeaderParsed := False; 
      
      ZeroReads := 0;
      while True do
      begin
        if UseTLS then
          R := TLSRecv(TLSConn, 4096, Chunk)
        else
          R := NetRecvTimeout(Sock, 4096, HTTP_CLIENT_TIMEOUT, Chunk);
        if R <= 0 then
        begin
          if HeaderParsed and (ResContentLength >= 0) then
            if Length(RespBuf) >= HeaderEnd + 3 + ResContentLength then
              Break;
          Inc(ZeroReads);
          if ZeroReads >= 5 then Break;
          Sleep(100);
          Continue;
        end;
        ZeroReads := 0;
        RespBuf := RespBuf + Chunk;
        
        // Parse headers once we have full header block
        if not HeaderParsed then
        begin
          HeaderEnd := LocalFindCRLFCRLF(RespBuf);
          if HeaderEnd > 0 then
          begin
            HeaderParsed := True;
            HeaderBlock := Copy(RespBuf, 1, HeaderEnd - 1);
            hdrLines := HeaderBlock.Split([#13#10]);
            for hdrIdx := 1 to High(hdrLines) do
            begin
              hdrLine := hdrLines[hdrIdx];
              if (Length(hdrLine) >= 15) and
                 SameText(Copy(hdrLine, 1, 15), 'Content-Length:') then
                ResContentLength := StrToIntDef(
                  Trim(Copy(hdrLine, 16, Length(hdrLine))), -1)
              
              else if (Length(hdrLine) >= 18) and
                      SameText(Copy(hdrLine, 1, 18), 'Transfer-Encoding:') then
              begin
                if Pos('chunked', LowerCase(hdrLine)) > 0 then
                begin
                  ResContentLength := -1;
                  ResChunked := True;
                end;
              end
              
              else if (Length(hdrLine) >= 11) and
                      SameText(Copy(hdrLine, 1, 11), 'Connection:') then
              begin
                if Pos('close', LowerCase(hdrLine)) > 0 then
                  ResConnClose := True;
              end;
            end;
          end;
        end;
        
        // Stop early: Content-Length known
        if HeaderParsed and (ResContentLength >= 0) then
        begin
          if Length(RespBuf) >= HeaderEnd + 3 + ResContentLength then
            Break;
        end;
        
        // Stop early: chunked, cek terminator '0\r\n'
        if HeaderParsed and ResChunked then
        begin
          if DecodeChunkedBody(RespBuf, HeaderEnd + 4, ChunkBody) then
          begin
            ChunkComplete := True;
            Break;
          end;
        end;
        
      end;
      DBG_HTTP('read done, total=' + IntToStr(Length(RespBuf)) + ' bytes');
      
      HeaderEnd := LocalFindCRLFCRLF(RespBuf);
      DBG_HTTP('HeaderEnd=' + IntToStr(HeaderEnd) + ' BodyStart=' + IntToStr(HeaderEnd + 4));
      if HeaderEnd < 0 then
      begin
        errMSG.callerror(144, 'http.request: response malformed', 
                         errMSG.xrow, errMSG.xcol);
        Exit(TValue.CreateNull);
      end;
      
      HeaderBlock := Copy(RespBuf, 1, HeaderEnd - 1);
      BodyStart := HeaderEnd + 4;
      
      // A.1b — De-chunk body kalau chunked
      if ResChunked then
      begin
        if not ChunkComplete then
        begin
          // Fallback: coba decode sekali lagi
          if not DecodeChunkedBody(RespBuf, BodyStart, ChunkBody) then
          begin
            // Incomplete — tutup socket, tidak reusable
            ChunkBody := '';
            ResConnClose := True;
          end
          else
            ChunkComplete := True;
        end;
      end;      
      
      Lines := HeaderBlock.Split([#13#10]);
      DBG_HTTP('header lines=' + IntToStr(Length(Lines)));
      
      StatusLine := Lines[0];
      Space1 := Pos(' ', StatusLine);
      StatusText2 := Copy(StatusLine, Space1 + 1, Length(StatusLine));  // ← assignment biasa
      Space2 := Pos(' ', StatusText2);
      
      ResultDict := TDictValue.Create;
      HeadersDict := TDictValue.Create;
      
      ResultDict.SetValue('status', 
        TValue.CreateNum(StrToIntDef(Copy(StatusText2, 1, Space2 - 1), 0)));
      
      ResultDict.SetValue('tls_verify',
        TValue.CreateBool(VerifyEnabled));
  
      for i := 1 to High(Lines) do
      begin
        if Lines[i] = '' then Continue;
        Colon := Pos(':', Lines[i]);
        if Colon <= 0 then Continue;
        DBG_HTTP('  hdr[' + IntToStr(i) + ']');
        HdrName := Trim(Copy(Lines[i], 1, Colon - 1));
        HdrValue := Trim(Copy(Lines[i], Colon + 1, Length(Lines[i])));
        
        // ✅ E-1b-2: accumulate duplicate headers (Set-Cookie, etc.)
        if HeadersDict.HasKey(HdrName) then
        begin
          OldHeaderVal := HeadersDict.GetValueClone(HdrName);
          if Assigned(OldHeaderVal) and (OldHeaderVal.DataType = dtString) then
            HeadersDict.SetValue(HdrName,
              TValue.CreateStr(OldHeaderVal.StrVal + ', ' + HdrValue))
          else
            HeadersDict.SetValue(HdrName, TValue.CreateStr(HdrValue));
          if Assigned(OldHeaderVal) then OldHeaderVal.Free;
        end
        else
          HeadersDict.SetValue(HdrName, TValue.CreateStr(HdrValue));
      end;
      
      ResultDict.SetValue('headers', TValue.CreateDict(HeadersDict));
      
      DBG_HTTP('building body from ' + IntToStr(BodyStart) + ' to ' + IntToStr(Length(RespBuf)));
      
      // A.1b — pakai de-chunked body kalau chunked
      if ResChunked then
      begin
        if ChunkComplete then
          BodySlice := ChunkBody
        else
          BodySlice := '';
      end
      else
      begin
        if (BodyStart >= 1) and (BodyStart <= Length(RespBuf)) then
        begin
          SetLength(BodySlice, Length(RespBuf) - BodyStart + 1);
          if Length(BodySlice) > 0 then
            Move(RespBuf[BodyStart], BodySlice[1], Length(BodySlice));
        end
        else
          BodySlice := '';
      end;
      
      if Length(BodySlice) > 0 then
      begin
        SetLength(BodyStr, Length(BodySlice));
        Move(BodySlice[1], BodyStr[1], Length(BodySlice));
      end
      else
        BodyStr := '';
      
      ResultDict.SetValue('body', TValue.CreateStr(BodyStr));      
      
      Result := TValue.CreateDict(ResultDict);
    finally
      // A.1 + A.1b: Decide pool vs close
      Reusable := HeaderParsed and (not ResConnClose) and (Sock >= 0) and
                  (((ResContentLength >= 0)) or
                   (ResChunked and ChunkComplete));     
                   
      if Reusable and Assigned(GHTTPPoolLock) then
      begin
        if HTTPPoolPut(PoolKey, Host, Port, Sock, TLSConn, TLSContextLocal) then
        begin
          DBG_HTTP('pool RETURN — conn back to pool');
          Sock := -1;
          TLSConn := nil;
          TLSContextLocal := nil;
        end
        else
        begin
          DBG_HTTP('pool REJECT — pool full, closing');
          if UseTLS and Assigned(TLSConn) then
          begin
            TLSClose(TLSConn);
            TLSConn.Release;
            TLSConn := nil;
          end;
          if Assigned(TLSContextLocal) then
          begin
            TLSContextLocal.Release;
            TLSContextLocal := nil;
          end;
          if Sock >= 0 then NetClose(Sock);
        end;
      end
      else
      begin
        if UseTLS and Assigned(TLSConn) then
        begin
          TLSClose(TLSConn);
          TLSConn.Release;
          TLSConn := nil;
        end;
        if Assigned(TLSContextLocal) then
        begin
          TLSContextLocal.Release;
          TLSContextLocal := nil;
        end;
        if Sock >= 0 then NetClose(Sock);
      end;
    end;
  finally
    if Assigned(HeadersList) then HeadersList.Free;
  end;
end;

function Native_HTTP_TraceRequests(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Config, V: TValue;
  Enabled: Boolean;
begin
  // No arg = disable
  if Args.Count = 0 then
  begin
    GHTTPTraceEnabled := False;
    Exit(TValue.CreateBool(False));
  end;

  if TValue(Args[0]).DataType <> dtDict then
  begin
    errMSG.callerror(140, 'http.traceRequests([config])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Config := TValue(Args[0]);
  Enabled := True;

  V := Config.DictVal.GetValueClone('enabled');
  if Assigned(V) then
  begin
    Enabled := V.IsTrue;
    V.Free;
  end;

  V := Config.DictVal.GetValueClone('header');
  if Assigned(V) and (V.DataType = dtString) and (V.StrVal <> '') then
    GHTTPTraceHeader := V.StrVal
  else
    GHTTPTraceHeader := 'X-Request-ID';
  if Assigned(V) then V.Free;

  V := Config.DictVal.GetValueClone('responseHeader');
  if Assigned(V) then
  begin
    GHTTPTraceResponseHeader := V.IsTrue;
    V.Free;
  end;

  V := Config.DictVal.GetValueClone('prefix');
  if Assigned(V) and (V.DataType = dtString) then
    GHTTPTracePrefix := V.StrVal
  else
    GHTTPTracePrefix := 'req-';
  if Assigned(V) then V.Free;

  GHTTPTraceEnabled := Enabled;

  Result := TValue.CreateBool(True);
end;

// Convenience wrappers
function Native_HTTP_Get(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  NewArgs: TObjectList;
  MethodVal: TValue;
begin
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'http.get(url, [headers]) butuh 1-2 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  NewArgs := TObjectList.Create(False);
  MethodVal := TValue.CreateStr('GET');
  try
    NewArgs.Add(MethodVal);
    NewArgs.Add(Args[0]);
    if Args.Count >= 2 then NewArgs.Add(Args[1]);
    Result := Native_HTTP_Request(NewArgs, CallEnv);
  finally
    MethodVal.Free;
    NewArgs.Free;
  end;
end;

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
    { v1.11.11: cap worker sleep to 5s to prevent worker pool starvation
      under concurrent async requests to rate-limited hosts. Callers
      should implement higher-level retry with backoff instead of
      blocking a worker thread for up to 60s. }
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

// Worker-side: blocking HTTPS dengan error handling → dict
function Native_HTTPSync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  InnerArgs: TObjectList;
  UrlArg: TValue;
  ErrDict: TDictValue;
begin
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    ErrDict := TDictValue.Create;
    ErrDict.SetValue('error', TValue.CreateStr('Native_HTTPSync: URL harus string'));
    Exit(TValue.CreateDict(ErrDict));
  end;
  
  UrlArg := TValue(Args[0]);
  InnerArgs := TObjectList.Create(False);
  try
    InnerArgs.Add(UrlArg);
    
    try
      Result := Native_HTTP_Get(InnerArgs, CallEnv);
    except
      on E: Exception do
      begin
        ErrDict := TDictValue.Create;
        ErrDict.SetValue('error', TValue.CreateStr(E.Message));
        // ✅ FASE 1.5: marker reserved
        ErrDict.SetValue('__worker_crash', TValue.CreateBool(True));
        ErrDict.SetValue('__worker_kind', TValue.CreateStr(E.ClassName));
        Result := TValue.CreateDict(ErrDict);
      end;
    end;
  finally
    InnerArgs.Free;
  end;
end;

{ H2 Session 3: worker-safe wrapper — unpacks array, calls Native_HTTP_Get2 }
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

{ H2 Session 3: async enqueue — packs non-callback args, dispatches to worker }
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

  Result := TValue.CreateNull;
end;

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

function Native_HTTP_Post(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var 
  NewArgs: TObjectList;
  MethodVal: TValue;
begin
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'http.post(url, [headers], [body]) butuh 1-3 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  NewArgs := TObjectList.Create(False);
  MethodVal := TValue.CreateStr('POST');
  try
    NewArgs.Add(MethodVal);
    NewArgs.Add(Args[0]);
    if Args.Count >= 2 then NewArgs.Add(Args[1]);
    if Args.Count >= 3 then NewArgs.Add(Args[2]);
    Result := Native_HTTP_Request(NewArgs, CallEnv);
  finally
    MethodVal.Free;
    NewArgs.Free;
  end;
end;

function Native_HTTP_GetAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Url: string;
  Callback: TValue;
  Ctx: TEngineContext;
  FuncVal, UrlVal: TValue;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtFunction) then
  begin
    errMSG.callerror(140,
      'http.getAsync(url, callback) butuh (string, function)',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  Url := TValue(Args[0]).StrVal;
  Callback := TValue(Args[1]);
  
  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
  begin
    errMSG.callerror(144, 'http.getAsync: worker pool tidak tersedia',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  
  FuncVal := TValue.CreateNative(@Native_HTTPSync);
  UrlVal := TValue.CreateStr(Url);
  try
    EnsureWorkerPoolForCtx(Ctx);
    Ctx.WorkerPool.EnqueueTask(FuncVal, UrlVal, Callback);
  finally
    FuncVal.Free;
    UrlVal.Free;
  end;
  
  Result := TValue.CreateNull;
end;

function Native_HTTP_LogRequests(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Config: TValue;
  V, Item: TValue;
  Keys: TStringArray;
  i: Integer;
  Enabled: Boolean;
  SlowMs: Integer;
begin
  // No arg = disable
  if Args.Count = 0 then
  begin
    GHTTPLogEnabled := False;
    Exit(TValue.CreateBool(False));
  end;

  if TValue(Args[0]).DataType <> dtDict then
  begin
    errMSG.callerror(140, 'http.logRequests([config])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Config := TValue(Args[0]);
  Enabled := True;
  SlowMs := 1000;

  V := Config.DictVal.GetValueClone('enabled');
  if Assigned(V) then
  begin
    Enabled := V.IsTrue;
    V.Free;
  end;

  V := Config.DictVal.GetValueClone('slowMs');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then SlowMs := Trunc(V.NumVal);
    V.Free;
  end;

  GHTTPLogExclude.Clear;

  V := Config.DictVal.GetValueClone('excludePaths');
  if Assigned(V) and (V.DataType = dtArray) then
  begin
    V.ArrayVal.FLock.Acquire;
    try
      for i := 0 to V.ArrayVal.Count - 1 do
      begin
        Item := V.ArrayVal[i];
        if Assigned(Item) and (Item.DataType = dtString) then
          GHTTPLogExclude.Add(Item.StrVal);
      end;
    finally
      V.ArrayVal.FLock.Release;
    end;
    V.Free;
  end
  else if Assigned(V) then
    V.Free;

  GHTTPLogEnabled := Enabled;
  GHTTPLogSlowMs := SlowMs;

  Result := TValue.CreateBool(True);
end;

function Native_HTTP_PoolStats(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var D: TDictValue;
begin
  D := TDictValue.Create;
  try
    D.SetValue('hits', TValue.CreateNum(GHTTPPoolHits));
    D.SetValue('misses', TValue.CreateNum(GHTTPPoolMisses));
    D.SetValue('maxPerHost', TValue.CreateNum(GHTTPPoolMaxPerHost));
    D.SetValue('idleMs', TValue.CreateNum(GHTTPPoolIdleMs));
    GHTTPPoolLock.Acquire;
    try
      D.SetValue('idle', TValue.CreateNum(GHTTPPool.Count));
    finally
      GHTTPPoolLock.Release;
    end;
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function Native_HTTP_PoolConfig(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count < 1) or (Args.Count > 2) then
  begin
    errMSG.callerror(140, 'http.poolConfig(maxPerHost, [idleMs])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  if TValue(Args[0]).DataType = dtNumeric then
    GHTTPPoolMaxPerHost := Trunc(TValue(Args[0]).NumVal);
  if (Args.Count = 2) and (TValue(Args[1]).DataType = dtNumeric) then
    GHTTPPoolIdleMs := Trunc(TValue(Args[1]).NumVal);
  Result := TValue.CreateBool(True);
end;

function Native_HTTP_PoolClear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  HTTPPoolClearAll;
  Result := TValue.CreateBool(True);
end;

procedure InitHTTPLibNatives(Env: TSymbolTable);
var
  HTTPDef: TTypeDefinition;
  HTTPInst: TInstanceValue;
  GEnvv: TSymbolTable;
begin
  GEnvv := Env;

  HTTPDef := TTypeDefinition.Create('HTTPLib', tkClass);
  HTTPDef.Methods.Add('serve', TVMFunction.Create);
  HTTPDef.Methods.Add('listen', TVMFunction.Create);
  HTTPDef.Methods.Add('listenAsync', TVMFunction.Create);
  HTTPDef.Methods.Add('closeServer', TVMFunction.Create);
  HTTPDef.Methods.Add('stop', TVMFunction.Create);
  HTTPDef.Methods.Add('request', TVMFunction.Create);
  HTTPDef.Methods.Add('get', TVMFunction.Create);
  HTTPDef.Methods.Add('get2', TVMFunction.Create);
  HTTPDef.Methods.Add('get2Async', TVMFunction.Create);
  HTTPDef.Methods.Add('get2PoolStats', TVMFunction.Create);
  HTTPDef.Methods.Add('get2PoolConfig', TVMFunction.Create);
  HTTPDef.Methods.Add('get2PoolClear', TVMFunction.Create);
  HTTPDef.Methods.Add('post', TVMFunction.Create);
  HTTPDef.Methods.Add('getAsync', TVMFunction.Create);
  HTTPDef.Methods.Add('serveTLS', TVMFunction.Create);
  HTTPDef.Methods.Add('logRequests', TVMFunction.Create);
  HTTPDef.Methods.Add('traceRequests', TVMFunction.Create);
  HTTPDef.Methods.Add('poolStats', TVMFunction.Create);
  HTTPDef.Methods.Add('poolConfig', TVMFunction.Create);
  HTTPDef.Methods.Add('poolClear', TVMFunction.Create);

  HTTPInst := TInstanceValue.Create(HTTPDef);
  HTTPInst.Members.DefineVar('serve', TValue.CreateNative(@Native_HTTP_Serve));
  HTTPInst.Members.DefineVar('listen', TValue.CreateNative(@Native_HTTP_Listen));
  HTTPInst.Members.DefineVar('listenAsync',TValue.CreateNative(@Native_HTTP_ListenAsync));
  HTTPInst.Members.DefineVar('closeServer', TValue.CreateNative(@Native_HTTP_CloseServer));
  HTTPInst.Members.DefineVar('stop', TValue.CreateNative(@Native_HTTP_Stop));
  HTTPInst.Members.DefineVar('request', TValue.CreateNative(@Native_HTTP_Request));
  HTTPInst.Members.DefineVar('traceRequests', TValue.CreateNative(@Native_HTTP_TraceRequests));
  HTTPInst.Members.DefineVar('get', TValue.CreateNative(@Native_HTTP_Get));
  HTTPInst.Members.DefineVar('get2', TValue.CreateNative(@Native_HTTP_Get2));
  HTTPInst.Members.DefineVar('get2Async', TValue.CreateNative(@Native_HTTP_Get2Async));
  HTTPInst.Members.DefineVar('get2PoolStats', TValue.CreateNative(@Native_HTTP_Get2PoolStats));
  HTTPInst.Members.DefineVar('get2PoolConfig', TValue.CreateNative(@Native_HTTP_Get2PoolConfig));
  HTTPInst.Members.DefineVar('get2PoolClear', TValue.CreateNative(@Native_HTTP_Get2PoolClear));
  HTTPInst.Members.DefineVar('post', TValue.CreateNative(@Native_HTTP_Post));
  HTTPInst.Members.DefineVar('getAsync',TValue.CreateNative(@Native_HTTP_GetAsync));
  HTTPInst.Members.DefineVar('serveTLS',TValue.CreateNative(@Native_HTTP_ServeTLS));
  HTTPInst.Members.DefineVar('logRequests', TValue.CreateNative(@Native_HTTP_LogRequests));
  HTTPInst.Members.DefineVar('poolStats', TValue.CreateNative(@Native_HTTP_PoolStats));
  HTTPInst.Members.DefineVar('poolConfig', TValue.CreateNative(@Native_HTTP_PoolConfig));
  HTTPInst.Members.DefineVar('poolClear', TValue.CreateNative(@Native_HTTP_PoolClear));  
  GEnvv.DefineVar('http', TValue.CreateObj(HTTPInst));
end;

initialization
  pascak_engine.RegisterHTTPLibNatives := @InitHTTPLibNatives;
finalization

end.
