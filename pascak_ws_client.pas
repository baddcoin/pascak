unit pascak_ws_client;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_runtime_globals,
  pascak_net,
  pascak_tls,
  pascak_websocket,
  pascak_engine_constants,
  pascak_obfuscation,
  pascak_http;

type
  TWSClientConn = class
  public
    ID: string;
    URL: string;
    Host: string;
    Port: Integer;
    Path: string;
    IsTLS: Boolean;
    Verify: Boolean;
    Sock: Integer;
    TLSConn: TTLSConnection;
    TLSContext: TTLSContext;
    Parser: TWSFrameParser;
    State: TWSClientState;
    SendLock: TCriticalSection;
    FRefCount: LongInt;
    LastError: string;
    OnOpen: TValue;
    OnMessage: TValue;
    OnClose: TValue;
    OnError: TValue;
    AutoReconnect: Boolean;
    ReconnectMinMs: Integer;
    ReconnectMaxMs: Integer;
    ReconnectAttempts: Integer;
    Subprotocols: TStringList;
    NegotiatedProtocol: string;

    CompressionEnabled: Boolean;
    CompressionThreshold: Integer;
    CompressionNegotiated: Boolean;

    constructor Create(const AID: string);
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;

  TWSClientThread = class(TThread)
  private
    FConn: TWSClientConn;
  protected
    procedure Execute; override;
  public
    constructor Create(AConn: TWSClientConn);
    destructor Destroy; override;
  end;

{ Exported for engine dispatch (Step 14c) }
function BuildWSClientFrame(Opcode: TWSOpcode;
  const Payload: RawByteString; Fin: Boolean = True): RawByteString;
function BuildWSClientFrameCompressed(Opcode: TWSOpcode;
  const Payload: RawByteString; Fin: Boolean;
  Compress: Boolean; Threshold: Integer): RawByteString;
function BuildWSClientHandle(C: TWSClientConn): TValue;
function FindWSClientConn(const ID: string): TWSClientConn;
function WSClientSendRaw(C: TWSClientConn; const Data: RawByteString): Boolean;
function Native_WS_Connect(Args: TObjectList; CallEnv: TSymbolTable): TValue;

{ Hook }
procedure InitWSClientNatives(WSInst: TInstanceValue);
procedure ShutdownWSClientSubsystem;

implementation

uses
  base64,
  paszlib,
  pascak_ws_server;  // CallWSCallback

var
  GWSClientConns: TStringList = nil;
  GWSClientConnsLock: TCriticalSection = nil;
  GWSClientCounter: LongInt = 0;
  GWSClientWorkers: TList = nil;
  GWSClientWorkersLock: TCriticalSection = nil;

{ ═══════════════════════════════════════════════════════════════
  Client helpers
  ═══════════════════════════════════════════════════════════════ }

function GenerateWSClientID: string;
begin
  Result := 'wscl-' + IntToHex(InterlockedIncrement(GWSClientCounter), 8);
end;

procedure RegisterWSClientConn(C: TWSClientConn);
begin
  if (not Assigned(GWSClientConns)) or (not Assigned(C)) then Exit;
  GWSClientConnsLock.Acquire;
  try
    C.Retain;
    GWSClientConns.AddObject(C.ID, C);
  finally
    GWSClientConnsLock.Release;
  end;
end;

procedure UnregisterWSClientConn(C: TWSClientConn);
var
  Idx: Integer;
begin
  if (not Assigned(GWSClientConns)) or (not Assigned(C)) then Exit;
  GWSClientConnsLock.Acquire;
  try
    Idx := GWSClientConns.IndexOf(C.ID);
    if Idx >= 0 then GWSClientConns.Delete(Idx);
  finally
    GWSClientConnsLock.Release;
  end;
  C.Release;
end;

function FindWSClientConn(const ID: string): TWSClientConn;
var
  Idx: Integer;
begin
  Result := nil;
  if not Assigned(GWSClientConns) then Exit;
  GWSClientConnsLock.Acquire;
  try
    Idx := GWSClientConns.IndexOf(ID);
    if Idx >= 0 then
      Result := TWSClientConn(GWSClientConns.Objects[Idx]);
    if Assigned(Result) then Result.Retain;
  finally
    GWSClientConnsLock.Release;
  end;
end;

function BuildWSClientFrame(Opcode: TWSOpcode;
  const Payload: RawByteString; Fin: Boolean = True): RawByteString;
var
  Header: RawByteString;
  B0: Byte;
  Len: Int64;
  MaskKey: array[0..3] of Byte;
  RandBytes: RawByteString;
  i: Integer;
begin
  RandBytes := SecureRandomBytes(4);
  for i := 0 to 3 do
    MaskKey[i] := Byte(RandBytes[i + 1]);

  Len := Length(Payload);
  B0 := Byte(Opcode);
  if Fin then B0 := B0 or $80;

  if Len < 126 then
  begin
    SetLength(Header, 6);
    Header[1] := Char(B0);
    Header[2] := Char($80 or Byte(Len));
    Header[3] := Char(MaskKey[0]);
    Header[4] := Char(MaskKey[1]);
    Header[5] := Char(MaskKey[2]);
    Header[6] := Char(MaskKey[3]);
  end
  else if Len <= 65535 then
  begin
    SetLength(Header, 8);
    Header[1] := Char(B0);
    Header[2] := Char($80 or 126);
    Header[3] := Char((Len shr 8) and $FF);
    Header[4] := Char(Len and $FF);
    Header[5] := Char(MaskKey[0]);
    Header[6] := Char(MaskKey[1]);
    Header[7] := Char(MaskKey[2]);
    Header[8] := Char(MaskKey[3]);
  end
  else
  begin
    SetLength(Header, 14);
    Header[1]  := Char(B0);
    Header[2]  := Char($80 or 127);
    Header[3]  := Char((Len shr 56) and $FF);
    Header[4]  := Char((Len shr 48) and $FF);
    Header[5]  := Char((Len shr 40) and $FF);
    Header[6]  := Char((Len shr 32) and $FF);
    Header[7]  := Char((Len shr 24) and $FF);
    Header[8]  := Char((Len shr 16) and $FF);
    Header[9]  := Char((Len shr 8)  and $FF);
    Header[10] := Char(Len and $FF);
    Header[11] := Char(MaskKey[0]);
    Header[12] := Char(MaskKey[1]);
    Header[13] := Char(MaskKey[2]);
    Header[14] := Char(MaskKey[3]);
  end;

  SetLength(Result, Length(Header) + Length(Payload));
  Move(Header[1], Result[1], Length(Header));
  for i := 1 to Length(Payload) do
    Result[Length(Header) + i] := Char(
      Byte(Payload[i]) xor MaskKey[(i - 1) mod 4]);
end;

function BuildWSClientFrameCompressed(Opcode: TWSOpcode;
  const Payload: RawByteString; Fin: Boolean;
  Compress: Boolean; Threshold: Integer): RawByteString;
var
  WirePayload: RawByteString;
  UseRSV1: Boolean;
  Compressed: RawByteString;
  Base: RawByteString;
begin
  UseRSV1 := False;
  WirePayload := Payload;

  if Compress and (Length(Payload) >= Threshold) and (Length(Payload) > 0) then
  begin
    try
      Compressed := DeflateRaw(Payload);
      if Length(Compressed) < Length(Payload) then
      begin
        WirePayload := Compressed;
        UseRSV1 := True;
      end;
    except
      UseRSV1 := False;
      WirePayload := Payload;
    end;
  end;

  Base := BuildWSClientFrame(Opcode, WirePayload, Fin);

  if UseRSV1 and (Length(Base) > 0) then
    Base[1] := Char(Byte(Base[1]) or $40);

  Result := Base;
end;

function BuildWSClientHandle(C: TWSClientConn): TValue;
var D: TDictValue;
begin
  D := TDictValue.Create;
  try
    D.SetValue('id', TValue.CreateStr(C.ID));
    D.SetValue('url', TValue.CreateStr(C.URL));
    D.SetValue('host', TValue.CreateStr(C.Host));
    D.SetValue('port', TValue.CreateNum(C.Port));
    D.SetValue('path', TValue.CreateStr(C.Path));
    D.SetValue('tls', TValue.CreateBool(C.IsTLS));
    D.SetValue('__ws_id', TValue.CreateStr(C.ID));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function WSClientSendRaw(C: TWSClientConn; const Data: RawByteString): Boolean;
var Sent: Integer;
begin
  Result := False;
  if (not Assigned(C)) or (Length(Data) = 0) then Exit;
  C.SendLock.Acquire;
  try
    if Assigned(C.TLSConn) then
      Sent := TLSSend(C.TLSConn, Data)
    else if C.Sock >= 0 then
      Sent := NetSend(C.Sock, Data)
    else
      Sent := -1;
    Result := Sent > 0;
  finally
    C.SendLock.Release;
  end;
end;

function BuildWSClientHandshake(const Host, Path: string;
  Port: Integer; IsTLS: Boolean;
  OfferedProtocols: TStringList;
  CompressionEnabled: Boolean;
  out ClientKey: string): RawByteString;
var
  RandBytes: RawByteString;
  KeyB64: string;
  HostHdr, ProtoHdr, ExtHdr: string;
  i: Integer;
begin
  RandBytes := SecureRandomBytes(16);
  KeyB64 := Base64Encode(RandBytes);
  ClientKey := KeyB64;

  if ((not IsTLS) and (Port = 80)) or (IsTLS and (Port = 443)) then
    HostHdr := Host
  else
    HostHdr := Host + ':' + IntToStr(Port);

  ProtoHdr := '';
  if Assigned(OfferedProtocols) and (OfferedProtocols.Count > 0) then
  begin
    ProtoHdr := 'Sec-WebSocket-Protocol: ';
    for i := 0 to OfferedProtocols.Count - 1 do
    begin
      if i > 0 then ProtoHdr := ProtoHdr + ', ';
      ProtoHdr := ProtoHdr + OfferedProtocols[i];
    end;
    ProtoHdr := ProtoHdr + #13#10;
  end;

  ExtHdr := '';
  if CompressionEnabled then
    ExtHdr := 'Sec-WebSocket-Extensions: permessage-deflate; client_max_window_bits' + #13#10;

  Result := RawByteString(
    'GET ' + Path + ' HTTP/1.1' + #13#10 +
    'Host: ' + HostHdr + #13#10 +
    'Upgrade: websocket' + #13#10 +
    'Connection: Upgrade' + #13#10 +
    'Sec-WebSocket-Key: ' + KeyB64 + #13#10 +
    'Sec-WebSocket-Version: 13' + #13#10 +
    ProtoHdr +
    ExtHdr +
    #13#10);
end;

{ ═══════════════════════════════════════════════════════════════
  TWSClientConn
  ═══════════════════════════════════════════════════════════════ }

constructor TWSClientConn.Create(const AID: string);
begin
  inherited Create;
  ID := AID;
  URL := '';
  Host := '';
  Port := 0;
  Path := '/';
  IsTLS := False;
  Verify := True;
  Sock := -1;
  TLSConn := nil;
  TLSContext := nil;
  Parser := TWSFrameParser.Create(False);
  State := wscsConnecting;
  SendLock := TCriticalSection.Create;
  FRefCount := 1;
  LastError := '';
  OnOpen := nil;
  OnMessage := nil;
  OnClose := nil;
  OnError := nil;

  AutoReconnect := False;
  ReconnectMinMs := 1000;
  ReconnectMaxMs := 30000;
  ReconnectAttempts := 0;

  Subprotocols := TStringList.Create;
  NegotiatedProtocol := '';

  CompressionEnabled := False;
  CompressionThreshold := 128;
  CompressionNegotiated := False;
end;

destructor TWSClientConn.Destroy;
begin
  if Assigned(TLSConn) then
  begin
    try TLSClose(TLSConn); except end;
    try TLSConn.Release; except end;
    TLSConn := nil;
  end;
  if Assigned(TLSContext) then
  begin
    try TLSContext.Release; except end;
    TLSContext := nil;
  end;
  if Sock >= 0 then
  begin
    try NetClose(Sock); except end;
    Sock := -1;
  end;
  if Assigned(Parser) then Parser.Free;
  if Assigned(SendLock) then SendLock.Free;
  if Assigned(Subprotocols) then Subprotocols.Free;
  if Assigned(OnOpen) then OnOpen.Free;
  if Assigned(OnMessage) then OnMessage.Free;
  if Assigned(OnClose) then OnClose.Free;
  if Assigned(OnError) then OnError.Free;
  inherited;
end;

procedure TWSClientConn.Retain;
begin
  InterlockedIncrement(FRefCount);
end;

procedure TWSClientConn.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

{ ═══════════════════════════════════════════════════════════════
  TWSClientThread — retry loop
  ═══════════════════════════════════════════════════════════════ }

constructor TWSClientThread.Create(AConn: TWSClientConn);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FConn := AConn;
  FConn.Retain;
end;

destructor TWSClientThread.Destroy;
begin
  inherited;
end;

procedure TWSClientThread.Execute;
var
  ClientKey, ExpectedAccept, AcceptVal: string;
  Handshake, Buf, BufAccum: RawByteString;
  R, HdrEnd, i: Integer;
  StatusLine, HeaderBlock: string;
  HdrLines: TStringArray;
  HdrLine: string;
  Frame: TWSFrame;
  FragActive: Boolean;
  FragBuf: RawByteString;
  FragOpcode: TWSOpcode;
  CloseCode: Word;
  CloseReason: string;
  ConnHandle, MsgVal, CodeVal: TValue;
  SavedContext: TEngineContext;
  ShouldExit: Boolean;
  Attempts, BackoffMs: Integer;
  ShouldRetry: Boolean;

  procedure CleanupForRetry;
  begin
    if Assigned(FConn.TLSConn) then
    begin
      try TLSClose(FConn.TLSConn); except end;
      try FConn.TLSConn.Release; except end;
      FConn.TLSConn := nil;
    end;
    if Assigned(FConn.TLSContext) then
    begin
      try FConn.TLSContext.Release; except end;
      FConn.TLSContext := nil;
    end;
    if FConn.Sock >= 0 then
    begin
      try NetClose(FConn.Sock); except end;
      FConn.Sock := -1;
    end;
    if Assigned(FConn.Parser) then
      FConn.Parser.Free;
    FConn.Parser := TWSFrameParser.Create(False);
  end;

begin
  SavedContext := GCurrentContext;
  if not Assigned(errMSG) then errMSG := Terror.Create;

  Attempts := 0;
  BackoffMs := FConn.ReconnectMinMs;
  if BackoffMs < 100 then BackoffMs := 100;

  try
    repeat
      ShouldRetry := False;
      ShouldExit := False;
      FragActive := False;
      FragBuf := '';

      try
        // 1. TCP connect
        if not NetConnect(FConn.Host, FConn.Port, 10000, FConn.Sock) then
        begin
          FConn.LastError := 'connect gagal: ' + NetLastError;
          FConn.State := wscsClosed;
          if Assigned(FConn.OnError) then
          begin
            MsgVal := TValue.CreateStr(FConn.LastError);
            try CallWSCallback(FConn.OnError, [TValue.CreateNull, MsgVal]);
            finally MsgVal.Free; end;
          end;
        end
        else
        begin
          // 2. TLS handshake
          if FConn.IsTLS then
          begin
            if not TLSInit then
            begin
              FConn.LastError := 'libssl tidak tersedia';
              FConn.State := wscsClosed;
            end
            else
            begin
              FConn.TLSContext := GetSharedTLSContext(FConn.Verify);
              if not Assigned(FConn.TLSContext) then
              begin
                FConn.LastError := 'TLS context gagal dibuat';
                FConn.State := wscsClosed;
              end
              else if not TLSConnect(FConn.TLSContext, FConn.Sock,
                                     FConn.Host, FConn.TLSConn) then
              begin
                FConn.LastError := 'TLS handshake gagal: ' +
                                   FConn.TLSConn.LastError;
                FConn.State := wscsClosed;
              end;
            end;
          end;

          // 3. Send handshake + read response
          if FConn.State <> wscsClosed then
          begin
            Handshake := BuildWSClientHandshake(FConn.Host, FConn.Path,
                          FConn.Port, FConn.IsTLS, FConn.Subprotocols,
                          FConn.CompressionEnabled, ClientKey);

            if not WSClientSendRaw(FConn, Handshake) then
            begin
              FConn.LastError := 'send handshake gagal';
              FConn.State := wscsClosed;
            end
            else
            begin
              FConn.State := wscsHandshake;

              BufAccum := '';
              HdrEnd := 0;
              while Length(BufAccum) < HTTP_MAX_HEADER_BYTES do
              begin
                if Assigned(FConn.TLSConn) then
                  R := TLSRecvTimeout(FConn.TLSConn, 4096, 10000, Buf)
                else
                  R := NetRecvTimeout(FConn.Sock, 4096, 10000, Buf);
                if R <= 0 then Break;
                BufAccum := BufAccum + Buf;
                for i := 1 to Length(BufAccum) - 3 do
                  if (BufAccum[i] = #13) and (BufAccum[i+1] = #10) and
                     (BufAccum[i+2] = #13) and (BufAccum[i+3] = #10) then
                  begin
                    HdrEnd := i + 3;
                    Break;
                  end;
                if HdrEnd > 0 then Break;
              end;

              if HdrEnd = 0 then
              begin
                FConn.LastError := 'handshake response tidak lengkap';
                FConn.State := wscsClosed;
              end
              else
              begin
                HeaderBlock := Copy(BufAccum, 1, HdrEnd - 3);
                HdrLines := HeaderBlock.Split([#13#10]);
                if Length(HdrLines) = 0 then
                begin
                  FConn.LastError := 'handshake response kosong';
                  FConn.State := wscsClosed;
                end
                else
                begin
                  StatusLine := HdrLines[0];
                  if Pos(' 101 ', StatusLine) = 0 then
                  begin
                    FConn.LastError := 'handshake gagal: ' + StatusLine;
                    FConn.State := wscsClosed;
                  end
                  else
                  begin
                    ExpectedAccept := ComputeWSAccept(ClientKey);
                    AcceptVal := '';
                    FConn.NegotiatedProtocol := '';
                    FConn.CompressionNegotiated := False;
                    for i := 1 to High(HdrLines) do
                    begin
                      HdrLine := HdrLines[i];
                      if (Length(HdrLine) >= 21) and
                         SameText(Copy(HdrLine, 1, 21), 'Sec-WebSocket-Accept:') then
                        AcceptVal := Trim(Copy(HdrLine, 22, Length(HdrLine)))
                      else if (Length(HdrLine) >= 23) and
                              SameText(Copy(HdrLine, 1, 23), 'Sec-WebSocket-Protocol:') then
                        FConn.NegotiatedProtocol := Trim(Copy(HdrLine, 24, Length(HdrLine)))
                      else if (Length(HdrLine) >= 25) and
                              SameText(Copy(HdrLine, 1, 25), 'Sec-WebSocket-Extensions:') then
                      begin
                        if Pos('permessage-deflate', LowerCase(HdrLine)) > 0 then
                          FConn.CompressionNegotiated := True;
                      end;
                    end;

                    if FConn.NegotiatedProtocol <> '' then
                    begin
                      if FConn.Subprotocols.IndexOf(FConn.NegotiatedProtocol) < 0 then
                      begin
                        FConn.LastError := 'server pilih subprotocol yang tidak di-offer: ' +
                                           FConn.NegotiatedProtocol;
                        FConn.State := wscsClosed;
                        Break;
                      end;
                    end;

                    if AcceptVal <> ExpectedAccept then
                    begin
                      FConn.LastError := 'handshake accept mismatch';
                      FConn.State := wscsClosed;
                    end
                    else
                    begin
                      if FConn.CompressionNegotiated then
                        FConn.Parser.AllowRSV1 := True;

                      if Length(BufAccum) > HdrEnd then
                        FConn.Parser.Append(Copy(BufAccum, HdrEnd + 1,
                          Length(BufAccum) - HdrEnd));

                      FConn.State := wscsOpen;

                      if Assigned(FConn.OnOpen) then
                      begin
                        ConnHandle := BuildWSClientHandle(FConn);
                        try CallWSCallback(FConn.OnOpen, [ConnHandle]);
                        finally ConnHandle.Free; end;
                      end;

                      while not ShouldExit do
                      begin
                        if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
                        if FConn.State in [wscsClosing, wscsClosed] then Break;

                        while FConn.Parser.TryParse(Frame) do
                        begin
                          case Frame.Opcode of
                            wsText, wsBinary:
                              begin
                                if FragActive then
                                begin
                                  ShouldExit := True;
                                  Break;
                                end;
                                if Frame.Fin then
                                begin
                                  if Assigned(FConn.OnMessage) then
                                  begin
                                    if Frame.RSV1 and FConn.CompressionNegotiated then
                                    begin
                                      try
                                        MsgVal := TValue.CreateStr(string(
                                          InflateRaw(Frame.Payload + #0#0#$FF#$FF)));
                                      except
                                        MsgVal := TValue.CreateStr(string(Frame.Payload));
                                      end;
                                    end
                                    else
                                      MsgVal := TValue.CreateStr(string(Frame.Payload));

                                    ConnHandle := BuildWSClientHandle(FConn);
                                    try
                                      CallWSCallback(FConn.OnMessage, [ConnHandle, MsgVal]);
                                    finally
                                      MsgVal.Free;
                                      ConnHandle.Free;
                                    end;
                                  end;
                                end
                                else
                                begin
                                  FragActive := True;
                                  FragOpcode := Frame.Opcode;
                                  FragBuf := Frame.Payload;
                                end;
                              end;

                            wsContinuation:
                              begin
                                if not FragActive then
                                begin
                                  ShouldExit := True;
                                  Break;
                                end;
                                FragBuf := FragBuf + Frame.Payload;
                                if Frame.Fin then
                                begin
                                  if Assigned(FConn.OnMessage) then
                                  begin
                                    ConnHandle := BuildWSClientHandle(FConn);
                                    MsgVal := TValue.CreateStr(string(FragBuf));
                                    try
                                      CallWSCallback(FConn.OnMessage, [ConnHandle, MsgVal]);
                                    finally
                                      MsgVal.Free;
                                      ConnHandle.Free;
                                    end;
                                  end;
                                  FragActive := False;
                                  FragBuf := '';
                                end;
                              end;
                            wsPing:
                              WSClientSendRaw(FConn, BuildWSClientFrame(wsPong,
                                Frame.Payload, True));
                            wsPong: ;
                            wsClose:
                              begin
                                ParseClosePayload(Frame.Payload, CloseCode, CloseReason);
                                WSClientSendRaw(FConn, BuildWSClientFrame(wsClose,
                                  Copy(BuildWSClose(WS_CLOSE_NORMAL, ''),
                                       3, 2), True));
                                ShouldExit := True;
                                Break;
                              end;
                          end;
                        end;

                        if ShouldExit then Break;

                        if Assigned(FConn.TLSConn) then
                          R := TLSRecvTimeout(FConn.TLSConn, 8192, 1000, Buf)
                        else
                          R := NetRecvTimeout(FConn.Sock, 8192, 1000, Buf);

                        if R > 0 then
                          FConn.Parser.Append(Buf)
                        else if R = 0 then
                          Break;
                      end;

                      FConn.State := wscsClosed;
                      if Assigned(FConn.OnClose) then
                      begin
                        ConnHandle := BuildWSClientHandle(FConn);
                        CodeVal := TValue.CreateNum(WS_CLOSE_NORMAL);
                        try CallWSCallback(FConn.OnClose, [ConnHandle, CodeVal]);
                        finally
                          CodeVal.Free;
                          ConnHandle.Free;
                        end;
                      end;
                    end;
                  end;
                end;
              end;
            end;
          end;
        end;
      except
        on E: Exception do
        begin
          FConn.LastError := E.Message;
          FConn.State := wscsClosed;
          PushThreadError('WSClient ' + E.ClassName + ': ' + E.Message);
        end;
      end;

      if FConn.AutoReconnect and
         (InterlockedCompareExchange(IsShuttingDown, 0, 0) = 0) and
         (not Terminated) then
        ShouldRetry := True;

      if ShouldRetry then
      begin
        CleanupForRetry;
        Inc(Attempts);
        FConn.ReconnectAttempts := Attempts;

        if Assigned(IOLock) then
        begin
          IOLock.Acquire;
          try
            Writeln(ErrOutput, '[ws-client] ', FConn.ID,
                    ' reconnecting in ', BackoffMs, 'ms (attempt ', Attempts, ')');
            Flush(ErrOutput);
          finally IOLock.Release; end;
        end;

        Sleep(BackoffMs);
        BackoffMs := BackoffMs * 2;
        if BackoffMs > FConn.ReconnectMaxMs then
          BackoffMs := FConn.ReconnectMaxMs;

        FConn.State := wscsConnecting;
      end;
    until not ShouldRetry;
  finally
    UnregisterWSClientConn(FConn);
    FConn.Release;
    FlushThreadTLAB;
    if Assigned(errMSG) then begin errMSG.Free; errMSG := nil; end;
    GCurrentContext := SavedContext;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Native_WS_Connect
  ═══════════════════════════════════════════════════════════════ }

function Native_WS_Connect(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  URL, Scheme, Rest, Host, Path, PortStr: string;
  Port, ColonPos, SlashPos, SchemeEnd: Integer;
  Config: TValue;
  Conn: TWSClientConn;
  Thread: TWSClientThread;
  IsTLS: Boolean;
  V: TValue;
  i: integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'ws.connect(url, [config])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  URL := TValue(Args[0]).StrVal;
  SchemeEnd := Pos('://', URL);
  if SchemeEnd = 0 then
  begin
    errMSG.callerror(144, 'ws.connect: URL harus ws:// atau wss://',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Scheme := LowerCase(Copy(URL, 1, SchemeEnd - 1));
  if Scheme = 'wss' then
  begin
    IsTLS := True;
    Port := 443;
  end
  else if Scheme = 'ws' then
  begin
    IsTLS := False;
    Port := 80;
  end
  else
  begin
    errMSG.callerror(144, 'ws.connect: scheme harus ws:// atau wss://',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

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
    PortStr := Copy(Host, ColonPos + 1, Length(Host));
    Port := StrToIntDef(PortStr, Port);
    Host := Copy(Host, 1, ColonPos - 1);
  end;

  if (Host = '') or (Port < 1) or (Port > 65535) then
  begin
    errMSG.callerror(144, 'ws.connect: host/port tidak valid',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Conn := TWSClientConn.Create(GenerateWSClientID);
  Conn.URL := URL;
  Conn.Host := Host;
  Conn.Port := Port;
  Conn.Path := Path;
  Conn.IsTLS := IsTLS;
  Conn.Verify := True;

  if Args.Count >= 2 then
  begin
    if TValue(Args[1]).DataType = dtDict then
    begin
      Config := TValue(Args[1]);
      V := Config.DictVal.GetValueClone('onOpen');
      if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Conn.OnOpen := V
      else if Assigned(V) then V.Free;

      V := Config.DictVal.GetValueClone('onMessage');
      if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Conn.OnMessage := V
      else if Assigned(V) then V.Free;

      V := Config.DictVal.GetValueClone('onClose');
      if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Conn.OnClose := V
      else if Assigned(V) then V.Free;

      V := Config.DictVal.GetValueClone('onError');
      if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Conn.OnError := V
      else if Assigned(V) then V.Free;

      V := Config.DictVal.GetValueClone('verify');
      if Assigned(V) then
      begin
        Conn.Verify := V.IsTrue;
        V.Free;
      end;

      V := Config.DictVal.GetValueClone('subprotocols');
      if Assigned(V) and (V.DataType = dtArray) then
      begin
        V.ArrayVal.FLock.Acquire;
        try
          for i := 0 to V.ArrayVal.Count - 1 do
          begin
            if Assigned(V.ArrayVal[i]) and
               (V.ArrayVal[i].DataType = dtString) and
               (Trim(V.ArrayVal[i].StrVal) <> '') then
              Conn.Subprotocols.Add(Trim(V.ArrayVal[i].StrVal));
          end;
        finally
          V.ArrayVal.FLock.Release;
        end;
      end;
      if Assigned(V) then V.Free;

      V := Config.DictVal.GetValueClone('compression');
      if Assigned(V) then
      begin
        if V.DataType = dtString then
          Conn.CompressionEnabled := LowerCase(V.StrVal) = 'on';
        V.Free;
      end;

      V := Config.DictVal.GetValueClone('compressionThreshold');
      if Assigned(V) then
      begin
        if V.DataType = dtNumeric then
          Conn.CompressionThreshold := Trunc(V.NumVal);
        V.Free;
      end;

      V := Config.DictVal.GetValueClone('autoReconnect');
      if Assigned(V) then
      begin
        Conn.AutoReconnect := V.IsTrue;
        V.Free;
      end;

      V := Config.DictVal.GetValueClone('reconnectMinMs');
      if Assigned(V) then
      begin
        if V.DataType = dtNumeric then
          Conn.ReconnectMinMs := Trunc(V.NumVal);
        V.Free;
      end;

      V := Config.DictVal.GetValueClone('reconnectMaxMs');
      if Assigned(V) then
      begin
        if V.DataType = dtNumeric then
          Conn.ReconnectMaxMs := Trunc(V.NumVal);
        V.Free;
      end;
    end;
  end;

  RegisterWSClientConn(Conn);
  Thread := TWSClientThread.Create(Conn);

  if Assigned(GWSClientWorkersLock) then
  begin
    GWSClientWorkersLock.Acquire;
    try GWSClientWorkers.Add(Thread);
    finally GWSClientWorkersLock.Release; end;
  end;

  Thread.Start;
  Result := BuildWSClientHandle(Conn);
end;

{ ═══════════════════════════════════════════════════════════════
  Hook + Shutdown
  ═══════════════════════════════════════════════════════════════ }

procedure InitWSClientNatives(WSInst: TInstanceValue);
begin
  if not Assigned(WSInst) then Exit;

  // Lazy init globals (once)
  if not Assigned(GWSClientConnsLock) then
  begin
    GWSClientConnsLock := TCriticalSection.Create;
    GWSClientConns := TStringList.Create;
    GWSClientConns.Sorted := True;
    GWSClientConns.Duplicates := dupIgnore;
    GWSClientWorkersLock := TCriticalSection.Create;
    GWSClientWorkers := TList.Create;
    GWSClientCounter := 0;
  end;

  WSInst.Members.DefineVar('connect', TValue.CreateNative(@Native_WS_Connect));
end;

procedure ShutdownWSClientSubsystem;
var
  i: Integer;
begin
  if Assigned(GWSClientWorkersLock) then
  begin
    GWSClientWorkersLock.Acquire;
    try
      for i := 0 to GWSClientWorkers.Count - 1 do
      begin
        if Assigned(GWSClientWorkers[i]) then
          try TThread(GWSClientWorkers[i]).WaitFor; except end;
      end;
    finally
      GWSClientWorkersLock.Release;
    end;
    for i := 0 to GWSClientWorkers.Count - 1 do
      if Assigned(GWSClientWorkers[i]) then
        try TThread(GWSClientWorkers[i]).Free; except end;
    GWSClientWorkers.Free;      GWSClientWorkers := nil;
    GWSClientWorkersLock.Free;  GWSClientWorkersLock := nil;
  end;

  if Assigned(GWSClientConnsLock) then
  begin
    GWSClientConnsLock.Acquire;
    try
      if Assigned(GWSClientConns) then
      begin
        for i := 0 to GWSClientConns.Count - 1 do
          if Assigned(GWSClientConns.Objects[i]) then
            try TWSClientConn(GWSClientConns.Objects[i]).Release; except end;
        GWSClientConns.Clear;
      end;
    finally
      GWSClientConnsLock.Release;
    end;
    if Assigned(GWSClientConns) then
    begin
      GWSClientConns.Free;
      GWSClientConns := nil;
    end;
    GWSClientConnsLock.Free;    GWSClientConnsLock := nil;
  end;
end;

initialization
  pascak_engine.RegisterWSClientNatives := @InitWSClientNatives;
  pascak_engine.ShutdownWSClientSubsystem := @ShutdownWSClientSubsystem;

finalization
  ShutdownWSClientSubsystem;
end.