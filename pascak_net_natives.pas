unit pascak_net_natives;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, Contnrs,
  pascak_engine,
  pascak_net,
  pascak_error_handler,
  pascak_runtime_types;

{ Registrasi natives net.* (listen, accept, connect, send, recv, recvTimeout,
  close, isOpen, setNoDelay, peerIP, peerPort, diagnoseDNS) ke environment
  engine. Di-wire via initialization di bawah. }
procedure InitNetNatives(Env: TSymbolTable);

implementation

function Native_NetListen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Host: string;
  Port, Sock: Integer;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'net.listen(host: string, port: int)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Host := TValue(Args[0]).StrVal;
  Port := Trunc(TValue(Args[1]).NumVal);

  if not NetListen(Host, Port, Sock) then
  begin
    errMSG.callerror(145, 'net.listen gagal: ' + NetLastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Result := TValue.CreateNum(Sock);
end;

function Native_NetAccept(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ServerSock, ClientSock: Integer;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.accept(serverHandle: int, [timeoutMs: int])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  ServerSock := Trunc(TValue(Args[0]).NumVal);

  if Args.Count = 2 then
  begin
    if TValue(Args[1]).DataType <> dtNumeric then
    begin
      errMSG.callerror(138, 'net.accept: timeout harus numerik',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNum(-1));
    end;

    if not NetAcceptTimeout(ServerSock, Trunc(TValue(Args[1]).NumVal), ClientSock) then
    begin
      // Timeout bukan error fatal — return -1 dengan last error
      Exit(TValue.CreateNum(-1));
    end;
  end
  else
  begin
    // Blocking accept
    if not NetAcceptTimeout(ServerSock, 0, ClientSock) then
    begin
      errMSG.callerror(148, 'net.accept gagal: ' + NetLastError,
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNum(-1));
    end;
  end;

  Result := TValue.CreateNum(ClientSock);
end;

function Native_NetConnect(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Host: string;
  Port, TimeoutMs, Sock: Integer;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtString) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'net.connect(host: string, port: int, [timeoutMs: int])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Host := TValue(Args[0]).StrVal;
  Port := Trunc(TValue(Args[1]).NumVal);

  TimeoutMs := NET_CONNECT_TIMEOUT;
  if Args.Count = 3 then
  begin
    if TValue(Args[2]).DataType <> dtNumeric then
    begin
      errMSG.callerror(138, 'net.connect: timeout harus numerik',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateNum(-1));
    end;
    TimeoutMs := Trunc(TValue(Args[2]).NumVal);
  end;

  if not NetConnect(Host, Port, TimeoutMs, Sock) then
  begin
    errMSG.callerror(145, 'net.connect gagal: ' + NetLastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Result := TValue.CreateNum(Sock);
end;

function Native_NetSend(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Sock, Sent: Integer;
  DataStr: string;
  Raw: RawByteString;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'net.send(handle: int, data: string)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Sock := Trunc(TValue(Args[0]).NumVal);
  DataStr := TValue(Args[1]).StrVal;
  Raw := RawByteString(DataStr);

  Sent := NetSend(Sock, Raw);
  Result := TValue.CreateNum(Sent);
end;

function Native_NetRecv(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Sock, MaxBytes, ReadCount: Integer;
  Raw: RawByteString;
begin
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.recv(handle: int, [maxBytes: int])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Sock := Trunc(TValue(Args[0]).NumVal);
  MaxBytes := 4096;
  if Args.Count = 2 then
  begin
    if TValue(Args[1]).DataType <> dtNumeric then
    begin
      errMSG.callerror(138, 'net.recv: maxBytes harus numerik',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateStr(''));
    end;
    MaxBytes := Trunc(TValue(Args[1]).NumVal);
  end;

  ReadCount := NetRecv(Sock, MaxBytes, Raw);
  if ReadCount <= 0 then
    Exit(TValue.CreateStr(''));   // closed atau error — return empty

  Result := TValue.CreateStr(string(Raw));
end;

function Native_NetRecvTimeout(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Sock, MaxBytes, TimeoutMs, ReadCount: Integer;
  Raw: RawByteString;
begin
  if (Args.Count < 2) or (Args.Count > 3) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(139, 'net.recvTimeout(handle: int, maxBytes: int, [timeoutMs: int])',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;

  Sock := Trunc(TValue(Args[0]).NumVal);
  MaxBytes := Trunc(TValue(Args[1]).NumVal);
  TimeoutMs := 1000;
  if Args.Count = 3 then
  begin
    if TValue(Args[2]).DataType <> dtNumeric then
    begin
      errMSG.callerror(138, 'net.recvTimeout: timeout harus numerik',
                       errMSG.xrow, errMSG.xcol);
      Exit(TValue.CreateStr(''));
    end;
    TimeoutMs := Trunc(TValue(Args[2]).NumVal);
  end;

  ReadCount := NetRecvTimeout(Sock, MaxBytes, TimeoutMs, Raw);
  if ReadCount <= 0 then
    Exit(TValue.CreateStr(''));

  Result := TValue.CreateStr(string(Raw));
end;

function Native_NetClose(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Sock: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.close(handle: int)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Sock := Trunc(TValue(Args[0]).NumVal);
  NetClose(Sock);
  Result := TValue.CreateBool(True);
end;

function Native_NetIsOpen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Sock: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.isOpen(handle: int)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Sock := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateBool(NetIsOpen(Sock));
end;

function Native_NetSetNoDelay(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Sock: Integer; Enabled: Boolean;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.setNoDelay(handle: int, enabled: bool)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNull);
  end;
  Sock := Trunc(TValue(Args[0]).NumVal);
  Enabled := TValue(Args[1]).IsTrue;
  NetSetNoDelay(Sock, Enabled);
  Result := TValue.CreateNull;
end;

function Native_NetDiagnoseDNS(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
  begin
    errMSG.callerror(139, 'net.diagnoseDNS(host) butuh 1 argumen string',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Result := TValue.CreateStr(NetDiagnoseDNS(TValue(Args[0]).StrVal));
end;

function Native_NetPeerIP(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Sock: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.peerIP(handle: int)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateStr(''));
  end;
  Sock := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateStr(NetPeerIP(Sock));
end;

function Native_NetPeerPort(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Sock: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'net.peerPort(handle: int)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;
  Sock := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateNum(NetPeerPort(Sock));
end;

{ ═══════════════════════════════════════════════════════════════
  Registration
  ═══════════════════════════════════════════════════════════════ }

procedure InitNetNatives(Env: TSymbolTable);
var
  NetDef: TTypeDefinition;
  NetInst: TInstanceValue;
begin
  NetDef := TTypeDefinition.Create('NetLib', tkClass);
  NetDef.Methods.Add('listen', TVMFunction.Create);
  NetDef.Methods.Add('accept', TVMFunction.Create);
  NetDef.Methods.Add('connect', TVMFunction.Create);
  NetDef.Methods.Add('send', TVMFunction.Create);
  NetDef.Methods.Add('recv', TVMFunction.Create);
  NetDef.Methods.Add('recvTimeout', TVMFunction.Create);
  NetDef.Methods.Add('close', TVMFunction.Create);
  NetDef.Methods.Add('isOpen', TVMFunction.Create);
  NetDef.Methods.Add('setNoDelay', TVMFunction.Create);
  NetDef.Methods.Add('peerIP', TVMFunction.Create);
  NetDef.Methods.Add('peerPort', TVMFunction.Create);
  NetDef.Methods.Add('diagnoseDNS', TVMFunction.Create);

  NetInst := TInstanceValue.Create(NetDef);
  NetInst.Members.DefineVar('listen',      TValue.CreateNative(@Native_NetListen));
  NetInst.Members.DefineVar('accept',      TValue.CreateNative(@Native_NetAccept));
  NetInst.Members.DefineVar('connect',     TValue.CreateNative(@Native_NetConnect));
  NetInst.Members.DefineVar('send',        TValue.CreateNative(@Native_NetSend));
  NetInst.Members.DefineVar('recv',        TValue.CreateNative(@Native_NetRecv));
  NetInst.Members.DefineVar('recvTimeout', TValue.CreateNative(@Native_NetRecvTimeout));
  NetInst.Members.DefineVar('close',       TValue.CreateNative(@Native_NetClose));
  NetInst.Members.DefineVar('isOpen',      TValue.CreateNative(@Native_NetIsOpen));
  NetInst.Members.DefineVar('setNoDelay',  TValue.CreateNative(@Native_NetSetNoDelay));
  NetInst.Members.DefineVar('peerIP',      TValue.CreateNative(@Native_NetPeerIP));
  NetInst.Members.DefineVar('peerPort',    TValue.CreateNative(@Native_NetPeerPort));
  NetInst.Members.DefineVar('diagnoseDNS', TValue.CreateNative(@Native_NetDiagnoseDNS));

  Env.DefineVar('net', TValue.CreateObj(NetInst));
end;

initialization
  pascak_engine.RegisterNetNatives := @InitNetNatives;

finalization

end.