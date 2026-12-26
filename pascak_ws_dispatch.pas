unit pascak_ws_dispatch;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_websocket,
  pascak_ws_server,
  pascak_ws_client,
  pascak_wsevloop,
  paszlib;

{ Dispatch WS connection method call — used by ExecuteNativeTypeMethod.
  Exported for engine. }
function DispatchNBSConnMethod(ConnID: Int64;
  const MethodName: string; const Args: array of TValue): TValue;
function DispatchWSConnMethod(const ConnID, MethodName: string;
  const Args: array of TValue): TValue;

implementation

function DispatchNBSConnMethod(ConnID: Int64;
  const MethodName: string; const Args: array of TValue): TValue;
var
  Payload, Frame, Compressed: RawByteString;
  Code: Word;
  Conn: TWSNBConn;
  UseComp: Boolean;
begin
  Result := nil;
  if not Assigned(GWSEventLoop) then
  begin
    Result := TValue.CreateBool(False);
    Exit;
  end;

  Conn := GWSEventLoop.FindConn(ConnID);
  if not Assigned(Conn) then
  begin
    Result := TValue.CreateBool(False);
    Exit;
  end;

  if MethodName = 'send' then
  begin
    if Length(Args) <> 1 then Exit(TValue.CreateBool(False));
    if Args[0].DataType = dtString then
      Payload := RawByteString(Args[0].StrVal)
    else
      Payload := RawByteString(TValueToString(Args[0], False));

    UseComp := False;
    Frame := '';
    if Conn.CompressionNegotiated and
       (Length(Payload) >= Conn.CompressionThreshold) then
    begin
      try
        Compressed := DeflateRaw(Payload);
        if Length(Compressed) < Length(Payload) then
        begin
          Frame := BuildWSFrame(wsText, Compressed, True);
          if Length(Frame) > 0 then
            Frame[1] := Char(Byte(Frame[1]) or $40);
          UseComp := True;
        end;
      except
      end;
    end;
    if not UseComp then
      Frame := BuildWSFrame(wsText, Payload, True);

    Result := TValue.CreateBool(GWSEventLoop.SendToConn(ConnID, Frame));
  end
  else if MethodName = 'sendBytes' then
  begin
    if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
      Exit(TValue.CreateBool(False));
    Payload := RawByteString(Args[0].StrVal);
    Frame := BuildWSFrame(wsBinary, Payload, True);
    Result := TValue.CreateBool(GWSEventLoop.SendToConn(ConnID, Frame));
  end
  else if MethodName = 'close' then
  begin
    Code := WS_CLOSE_NORMAL;
    if (Length(Args) >= 1) and (Args[0].DataType = dtNumeric) then
      Code := Word(Trunc(Args[0].NumVal));
    Result := TValue.CreateBool(GWSEventLoop.SendCloseToConn(ConnID, Code));
  end
  else
    Result := TValue.CreateBool(False);
end;

function DispatchWSConnMethod(const ConnID, MethodName: string;
  const Args: array of TValue): TValue;
var
  ServerConn: TWSConnection;
  ClientConn: TWSClientConn;
  Payload: RawByteString;
  ClosePayload: RawByteString;
  Code: Word;
begin
  Result := nil;

  // Client path — prefix 'wscl-'
  if Copy(ConnID, 1, 5) = 'wscl-' then
  begin
    ClientConn := FindWSClientConn(ConnID);
    if not Assigned(ClientConn) then
    begin
      Result := TValue.CreateBool(False);
      Exit;
    end;
    try
      if MethodName = 'send' then
      begin
        if Length(Args) <> 1 then Exit(TValue.CreateBool(False));
        if Args[0].DataType = dtString then
          Payload := RawByteString(Args[0].StrVal)
        else
          Payload := RawByteString(TValueToString(Args[0], False));
        Result := TValue.CreateBool(
          WSClientSendRaw(ClientConn,
            BuildWSClientFrameCompressed(wsText, Payload, True,
              ClientConn.CompressionNegotiated,
              ClientConn.CompressionThreshold)));
      end
      else if MethodName = 'sendBytes' then
      begin
        if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
          Exit(TValue.CreateBool(False));
        Payload := RawByteString(Args[0].StrVal);
        Result := TValue.CreateBool(
          WSClientSendRaw(ClientConn,
            BuildWSClientFrameCompressed(wsBinary, Payload, True,
              ClientConn.CompressionNegotiated,
              ClientConn.CompressionThreshold)));
      end
      else if MethodName = 'close' then
      begin
        ClientConn.AutoReconnect := False;
        Code := WS_CLOSE_NORMAL;
        if (Length(Args) >= 1) and (Args[0].DataType = dtNumeric) then
          Code := Word(Trunc(Args[0].NumVal));
        SetLength(ClosePayload, 2);
        ClosePayload[1] := Char((Code shr 8) and $FF);
        ClosePayload[2] := Char(Code and $FF);
        WSClientSendRaw(ClientConn, BuildWSClientFrame(wsClose,
          ClosePayload, True));
        ClientConn.State := wscsClosing;
        Result := TValue.CreateBool(True);
      end
      else if MethodName = 'isOpen' then
        Result := TValue.CreateBool(ClientConn.State = wscsOpen)
      else if MethodName = 'attempts' then
        Result := TValue.CreateNum(ClientConn.ReconnectAttempts)
      else if MethodName = 'protocol' then
        Result := TValue.CreateStr(ClientConn.NegotiatedProtocol)
      else if MethodName = 'id' then
        Result := TValue.CreateStr(ClientConn.ID)
      else if MethodName = 'state' then
      begin
        case ClientConn.State of
          wscsConnecting: Result := TValue.CreateStr('connecting');
          wscsHandshake:  Result := TValue.CreateStr('handshake');
          wscsOpen:       Result := TValue.CreateStr('open');
          wscsClosing:    Result := TValue.CreateStr('closing');
          wscsClosed:     Result := TValue.CreateStr('closed');
        else
          Result := TValue.CreateStr('unknown');
        end;
      end
      else
        Result := TValue.CreateBool(False);
    finally
      ClientConn.Release;
    end;
    Exit;
  end;

  // Server path
  ServerConn := FindWSConn(ConnID);
  if not Assigned(ServerConn) then
  begin
    Result := TValue.CreateBool(False);
    Exit;
  end;

  try
    if MethodName = 'send' then
    begin
      if Length(Args) <> 1 then
        Exit(TValue.CreateBool(False));
      if Args[0].DataType = dtString then
        Payload := RawByteString(Args[0].StrVal)
      else
        Payload := RawByteString(TValueToString(Args[0], False));
      Result := TValue.CreateBool(WSSendTextFrame(ServerConn, Payload));
    end
    else if MethodName = 'sendBytes' then
    begin
      if (Length(Args) <> 1) or (Args[0].DataType <> dtString) then
        Exit(TValue.CreateBool(False));
      Payload := RawByteString(Args[0].StrVal);
      Result := TValue.CreateBool(WSSendBinaryFrame(ServerConn, Payload));
    end
    else if MethodName = 'close' then
    begin
      Code := WS_CLOSE_NORMAL;
      if (Length(Args) >= 1) and (Args[0].DataType = dtNumeric) then
        Code := Word(Trunc(Args[0].NumVal));
      WSSendClose(ServerConn, Code, '');
      Result := TValue.CreateBool(True);
    end
    else
      Result := TValue.CreateBool(False);
  finally
    ServerConn.Release;
  end;
end;

initialization
  // No hooks — pure function exports
finalization
end.