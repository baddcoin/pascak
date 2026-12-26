unit pascak_ws_server;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, contnrs,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_vm_instruction_types,
  pascak_net,
  pascak_tls,
  pascak_websocket,
  pascak_wsevloop,
  pascak_http,
  pascak_engine_constants,
  pascak_runtime_globals,
  paszlib;

type
  TWSServerEntry = record
    Used: Boolean;
    ListenSock: Integer;
    Port: Integer;
    IsTLS: Boolean;
    TLSContext: Pointer;      // TLSServerContext*
    TLSCert: string;
    TLSKey: string;
    StopRequested: Boolean;
    OnOpen: TValue;
    OnMessage: TValue;
    OnClose: TValue;
    OnError: TValue;
    PingIntervalMs: Integer;
    MaxPayloadBytes: Integer;
    ListenerThread: TThread;
    Subprotocols: TStringList;
    PongTimeoutMs: Integer;
    PingEnabled: Boolean;
    CompressionEnabled: Boolean;
    CompressionThreshold: Integer;
    NBSConfig: Pointer;
  end;
  PWSServerEntry = ^TWSServerEntry;

  TWSConnection = class
  public
    ConnID: string;
    Sock: Integer;
    TLSConn: TTLSConnection;
    ServerHandle: Integer;
    Path: string;
    Query: string;
    Protocol: string;
    HeaderNames: TStringList;
    HeaderValues: TStringList;
    PeerIP: string;
    PeerPort: Integer;
    State: TWSClientState;
    FRefCount: LongInt;
    SendLock: TCriticalSection;
    LastActivity: QWord;
    PendingPingSentAt: QWord;
    PendingPingPending: Boolean;
    PingIntervalMs: Integer;
    PongTimeoutMs: Integer;
    PingEnabled: Boolean;
    CompressionNegotiated: Boolean;
    CompressionThreshold: Integer;

    constructor Create;
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;
  
  TWSWorkerThread = class(TThread)
  private
    FClientSock: Integer;
    FServerHandle: Integer;
    FIsTLS: Boolean;
    FTLSContext: Pointer;
    FOwnerContext: TEngineContext;
    FConn: TWSConnection;
    FRefCount: LongInt;
  protected
    procedure Execute; override;
  public
    constructor Create(AClientSock, AServerHandle: Integer;
        AIsTLS: Boolean; ATLSContext: Pointer;
        AContext: TEngineContext);
    destructor Destroy; override;
    procedure Retain;
    procedure Release;
  end;

  TWSListenerThread = class(TThread)
  private
    FServerHandle: Integer;
    FOwnerContext: TEngineContext;
  protected
    procedure Execute; override;
  public
    constructor Create(AServerHandle: Integer; AContext: TEngineContext);
  end;

  TWSSinkBridge = class
  public
    procedure HandleOnOpen(Ctx: Pointer; ConnID: Int64; ConnHandle: Pointer);
    procedure HandleOnMessage(Ctx: Pointer; ConnID: Int64;
                              const Payload: RawByteString);
    procedure HandleOnClose(Ctx: Pointer; ConnID: Int64; Code: Word);
  end;

var
  GWSServers: TList = nil;                     // of PWSServerEntry
  GWSServersLock: TCriticalSection = nil;
  GWSConnections: TStringList = nil;           // ConnID → TWSConnection
  GWSConnectionsLock: TCriticalSection = nil;
  GWSConnCounter: LongInt = 0;
  GWSWorkers: TList = nil;                     // of TWSWorkerThread
  GWSWorkersLock: TCriticalSection = nil;
  GWSEventLoop: TWSEventLoop = nil;
  GWSSinkBridge: TWSSinkBridge = nil;

procedure InitWSServers;
procedure FreeWSServers;
function AllocWSServer: Integer;
function GetWSServer(Handle: Integer): PWSServerEntry;
procedure MarkWSServers;
procedure WSExtractHandlers(Server: PWSServerEntry; Config: TValue);
function WSSendRaw(Conn: TWSConnection; const Data: RawByteString): Boolean;


{ Export for GUI Path C }
function Native_WS_ListenAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;

{ Used by VM DispatchWSConnMethod — exported for engine }
function FindWSConn(const ConnID: string): TWSConnection;
procedure WSSendClose(Conn: TWSConnection; Code: Word; const Reason: string);
procedure CallWSCallback(Cb: TValue; const Args: array of TValue);   
function WSSendTextFrame(Conn: TWSConnection; const Payload: RawByteString): Boolean;
function WSSendBinaryFrame(Conn: TWSConnection; const Payload: RawByteString): Boolean;
  
{ Hook registration }
procedure InitWSNatives(WSInst: TInstanceValue);

implementation

uses
  pascak_sandbox;

function GenerateWSConnID: string;
var
  N: LongInt;
begin
  N := InterlockedIncrement(GWSConnCounter);
  Result := 'ws-' + IntToHex(N, 8);
end;

procedure RegisterWSConn(Conn: TWSConnection);
begin
  if (not Assigned(GWSConnections)) or (not Assigned(Conn)) then Exit;
  GWSConnectionsLock.Acquire;
  try
    Conn.Retain;
    GWSConnections.AddObject(Conn.ConnID, Conn);
  finally
    GWSConnectionsLock.Release;
  end;
end;

procedure UnregisterWSConn(Conn: TWSConnection);
var
  Idx: Integer;
begin
  if (not Assigned(GWSConnections)) or (not Assigned(Conn)) then Exit;
  GWSConnectionsLock.Acquire;
  try
    Idx := GWSConnections.IndexOf(Conn.ConnID);
    if Idx >= 0 then
      GWSConnections.Delete(Idx);
  finally
    GWSConnectionsLock.Release;
  end;
  Conn.Release;
end;

function FindWSConn(const ConnID: string): TWSConnection;
var
  Idx: Integer;
begin
  Result := nil;
  if not Assigned(GWSConnections) then Exit;
  GWSConnectionsLock.Acquire;
  try
    Idx := GWSConnections.IndexOf(ConnID);
    if Idx >= 0 then
      Result := TWSConnection(GWSConnections.Objects[Idx]);
    if Assigned(Result) then
      Result.Retain;
  finally
    GWSConnectionsLock.Release;
  end;
end;

function SelectSubprotocol(const ClientList: string;
  ServerList: TStringList): string;
var
  ClientParts: TStringArray;
  i, j: Integer;
  C: string;
begin
  Result := '';
  if (ClientList = '') or (not Assigned(ServerList)) or
     (ServerList.Count = 0) then Exit;
  
  ClientParts := ClientList.Split([',']);
  for i := 0 to High(ClientParts) do
  begin
    C := Trim(ClientParts[i]);
    if C = '' then Continue;
    for j := 0 to ServerList.Count - 1 do
      if ServerList[j] = C then
        Exit(C);
  end;
end;

function WSSendRaw(Conn: TWSConnection; const Data: RawByteString): Boolean;
var
  Sent: Integer;
begin
  Result := False;
  if (not Assigned(Conn)) or (Length(Data) = 0) then Exit;

  Conn.SendLock.Acquire;
  try
    if Assigned(Conn.TLSConn) then
      Sent := TLSSend(Conn.TLSConn, Data)
    else if Conn.Sock >= 0 then
      Sent := NetSend(Conn.Sock, Data)
    else
      Sent := -1;
    Result := Sent > 0;
  finally
    Conn.SendLock.Release;
  end;
end;

function WSEmitHandshakeEx(Conn: TWSConnection;
    const ClientKey, Protocol: string;
    Compression: Boolean): Boolean;
var
  Response: RawByteString;
begin
  Response := BuildWSHandshakeResponse(ClientKey, Protocol);
  
  // Sisipkan extensions header sebelum baris kosong terakhir
  if Compression then
  begin
    // Response format: "...header\r\n\r\n"
    // Kita sisipkan "Sec-WebSocket-Extensions: permessage-deflate; server_no_context_takeover; client_no_context_takeover\r\n"
    // sebelum "\r\n\r\n"
    if Length(Response) >= 2 then
    begin
      // Hapus hanya blank-line terminator (\r\n terakhir, 2 byte).
      // Pertahankan \r\n setelah header Sec-WebSocket-Accept.
      Delete(Response, Length(Response) - 1, 2);
      Response := Response +
        'Sec-WebSocket-Extensions: permessage-deflate; server_no_context_takeover; client_no_context_takeover' + #13#10 +
        #13#10;
    end;
    
  end;
  
  Result := WSSendRaw(Conn, Response);
end;

procedure WSSweepFinishedWorkers;
var
  i: Integer;
  W: TWSWorkerThread;
  Snapshot: TList;
begin
  if not Assigned(GWSWorkers) or not Assigned(GWSWorkersLock) then Exit;
  if GWSWorkers.Count = 0 then Exit;
  
  Snapshot := TList.Create;
  try
    GWSWorkersLock.Acquire;
    try
      for i := GWSWorkers.Count - 1 downto 0 do
      begin
        W := TWSWorkerThread(GWSWorkers[i]);
        if Assigned(W) and W.Finished then
          Snapshot.Add(W);
      end;
    finally
      GWSWorkersLock.Release;
    end;
    
    for i := 0 to Snapshot.Count - 1 do
    begin
      W := TWSWorkerThread(Snapshot[i]);
      if not Assigned(W) then Continue;
      try W.WaitFor; except end;
      try W.Free;    except end;
    end;
  finally
    Snapshot.Free;
  end;
end;

function BuildNBSConnHandle(ConnID: Int64; Conn: TWSNBConn): TValue;
var
  D, HeadersDict: TDictValue;
  I: Integer;
begin
  D := TDictValue.Create;
  try
    D.SetValue('id', TValue.CreateStr('nbs-' + IntToStr(ConnID)));
    D.SetValue('__nbs_id', TValue.CreateNum(ConnID));
    
    if Assigned(Conn) then
    begin
      D.SetValue('path',     TValue.CreateStr(Conn.Path));
      D.SetValue('query',    TValue.CreateStr(Conn.Query));
      D.SetValue('protocol', TValue.CreateStr(Conn.Protocol));
      D.SetValue('peerIP',   TValue.CreateStr(Conn.PeerIP));
      D.SetValue('peerPort', TValue.CreateNum(Conn.PeerPort));
      
      HeadersDict := TDictValue.Create;
      try
        for I := 0 to Conn.HeaderNames.Count - 1 do
          HeadersDict.SetValue(Conn.HeaderNames[I],
            TValue.CreateStr(Conn.HeaderValues[I]));
        D.SetValue('headers', TValue.CreateDict(HeadersDict));
      except
        HeadersDict.Free;
        raise;
      end;
    end
    else
    begin
      D.SetValue('path',     TValue.CreateStr(''));
      D.SetValue('query',    TValue.CreateStr(''));
      D.SetValue('protocol', TValue.CreateStr(''));
      D.SetValue('peerIP',   TValue.CreateStr(''));
      D.SetValue('peerPort', TValue.CreateNum(0));
    end;
    
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function BuildConnHandle(Conn: TWSConnection): TValue;
var
  D, HeadersDict: TDictValue;
  i: Integer;
begin
  D := TDictValue.Create;
  try
    D.SetValue('id',       TValue.CreateStr(Conn.ConnID));
    D.SetValue('path',     TValue.CreateStr(Conn.Path));
    D.SetValue('query',    TValue.CreateStr(Conn.Query));
    D.SetValue('peerIP',   TValue.CreateStr(Conn.PeerIP));
    D.SetValue('peerPort', TValue.CreateNum(Conn.PeerPort));
    D.SetValue('protocol', TValue.CreateStr(Conn.Protocol));
    D.SetValue('__ws_id',  TValue.CreateStr(Conn.ConnID));

    HeadersDict := TDictValue.Create;
    try
      for i := 0 to Conn.HeaderNames.Count - 1 do
        HeadersDict.SetValue(Conn.HeaderNames[i],
          TValue.CreateStr(Conn.HeaderValues[i]));
      D.SetValue('headers', TValue.CreateDict(HeadersDict));
    except
      HeadersDict.Free;
      raise;
    end;

    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

// Dispatch pesan ke onMessage ───
procedure WSDispatchMessage(Server: PWSServerEntry; Conn: TWSConnection;
  const Payload: RawByteString);
var
  ConnHandle, MsgVal: TValue;
begin
  if (not Assigned(Server)) or (not Assigned(Server^.OnMessage)) then Exit;
  ConnHandle := BuildConnHandle(Conn);
  MsgVal := TValue.CreateStr(string(Payload));
  try
    CallWSCallback(Server^.OnMessage, [ConnHandle, MsgVal]);
  finally
    MsgVal.Free;
    ConnHandle.Free;
  end;
end;

function WSInflatePayload(const Payload: RawByteString): RawByteString;
begin
  // RFC 7692 §7.2.2: append trailing 4 octets 0x00 0x00 0xFF 0xFF
  // before decompressing. Client (Python websockets) strips them on send.
  Result := InflateRaw(Payload + #0#0#$FF#$FF);
end;

//Server entry management
procedure InitWSServers;
begin
  if Assigned(GWSServersLock) then Exit;
  GWSServersLock := TCriticalSection.Create;
  GWSServers := TList.Create;
  GWSConnectionsLock := TCriticalSection.Create;
  GWSConnections := TStringList.Create;
  GWSConnections.Sorted := True;
  GWSConnections.Duplicates := dupIgnore;
  GWSConnCounter := 0;
  
  // B.1.4: init event loop + sink bridge
  GWSSinkBridge := TWSSinkBridge.Create;
  GWSEventLoop := TWSEventLoop.Create;
  GWSEventLoop.SetSink(
    @GWSSinkBridge.HandleOnOpen,
    @GWSSinkBridge.HandleOnMessage,
    @GWSSinkBridge.HandleOnClose);
end;

procedure FreeWSServers;
var
  i: Integer;
  E: PWSServerEntry;
  ConnList: TList;
begin
  if not Assigned(GWSServersLock) then Exit;
  
  // ── 1. Stop & free semua server ──
  GWSServersLock.Acquire;
  try
    for i := 0 to GWSServers.Count - 1 do
    begin
      E := PWSServerEntry(GWSServers[i]);
      if Assigned(E) then
      begin
        if E^.ListenSock >= 0 then
        begin
          try NetClose(E^.ListenSock); except end;
          E^.ListenSock := -1;
        end;
        
        if Assigned(E^.ListenerThread) then
        begin
          try E^.ListenerThread.WaitFor; except end;
          try E^.ListenerThread.Free;    except end;
          E^.ListenerThread := nil;
        end;        
        
        if Assigned(E^.Subprotocols) then
        begin
          E^.Subprotocols.Free;
          E^.Subprotocols := nil;
        end;      
        
        // B.1.4: dispose NBSConfig (dibuat di Native_WS_ListenAsync)
        if Assigned(E^.NBSConfig) then
        begin
          Dispose(PNBServerConfig(E^.NBSConfig));
          E^.NBSConfig := nil;
        end;        
        
        if Assigned(E^.OnOpen)    then begin E^.OnOpen.Free;    E^.OnOpen := nil; end;
        if Assigned(E^.OnMessage) then begin E^.OnMessage.Free; E^.OnMessage := nil; end;
        if Assigned(E^.OnClose)   then begin E^.OnClose.Free;   E^.OnClose := nil; end;
        if Assigned(E^.OnError)   then begin E^.OnError.Free;   E^.OnError := nil; end;
        if Assigned(E^.TLSContext) then
        begin
          try TLSServerContext(E^.TLSContext).Release; except end;
          E^.TLSContext := nil;
        end;
        Dispose(E);
      end;
    end;
    GWSServers.Clear;
  finally
    GWSServersLock.Release;
  end;
  
  // ── 2. Kumpulkan semua koneksi yang masih hidup ──
  //    Worker thread mungkin masih blocked di recv. Kita Release
  //    referensi registry; worker akan Release miliknya sendiri
  //    saat frame loop-nya exit.
  if Assigned(GWSConnectionsLock) then
  begin
    ConnList := TList.Create;
    try
      GWSConnectionsLock.Acquire;
      try
        for i := 0 to GWSConnections.Count - 1 do
          if Assigned(GWSConnections.Objects[i]) then
            ConnList.Add(GWSConnections.Objects[i]);
        GWSConnections.Clear;
      finally
        GWSConnectionsLock.Release;
      end;
      
      // Drop registry ref di luar lock. Koneksi akan tetap hidup
      // kalau worker thread masih pegang ref — akan free sendiri
      // setelah frame loop exit.
      for i := 0 to ConnList.Count - 1 do
        try TWSConnection(ConnList[i]).Release; except end;
    finally
      ConnList.Free;
    end;
  end;
  
  // ── 3. Free lock & list ──
  GWSServers.Free;      GWSServers := nil;
  GWSServersLock.Free;  GWSServersLock := nil;
  GWSConnections.Free;  GWSConnections := nil;
  GWSConnectionsLock.Free; GWSConnectionsLock := nil;
  
  // B.1.4: free event loop + sink bridge
  if Assigned(GWSEventLoop) then
  begin
    try GWSEventLoop.Free; except end;
    GWSEventLoop := nil;
  end;
  if Assigned(GWSSinkBridge) then
  begin
    try GWSSinkBridge.Free; except end;
    GWSSinkBridge := nil;
  end;
end;

function AllocWSServer: Integer;
var
  E: PWSServerEntry;
begin
  InitWSServers;
  New(E);
  FillChar(E^, SizeOf(E^), 0);
  E^.Used := True;
  E^.ListenSock := -1;
  E^.Port := 0;
  E^.IsTLS := False;
  E^.TLSContext := nil;
  E^.StopRequested := False;
  E^.PingIntervalMs := 30000;         // default 30s
  E^.MaxPayloadBytes := 16 * 1024 * 1024;
  E^.ListenerThread := nil;
  E^.OnOpen := nil;
  E^.OnMessage := nil;
  E^.OnClose := nil;
  E^.OnError := nil;
  E^.Subprotocols := TStringList.Create;
  E^.PongTimeoutMs := 10000;
  E^.PingEnabled := True;  
  E^.CompressionEnabled := False;
  E^.CompressionThreshold := 128;  
  GWSServersLock.Acquire;
  try
    Result := GWSServers.Add(E);
  finally
    GWSServersLock.Release;
  end;
end;

function GetWSServer(Handle: Integer): PWSServerEntry;
begin
  Result := nil;
  if not Assigned(GWSServers) then Exit;
  if (Handle < 0) or (Handle >= GWSServers.Count) then Exit;
  Result := PWSServerEntry(GWSServers[Handle]);
  if Assigned(Result) and (not Result^.Used) then
    Result := nil;
end;

procedure MarkWSServers;
var
  i: Integer;
  E: PWSServerEntry;
  Snapshot: array of TValue;
  SnapCount: Integer;
begin
  if not Assigned(GWSServers) then Exit;
  
  SetLength(Snapshot, 0);
  SnapCount := 0;
  
  GWSServersLock.Acquire;
  try
    if GWSServers.Count = 0 then Exit;
    SetLength(Snapshot, GWSServers.Count * 4);
    for i := 0 to GWSServers.Count - 1 do
    begin
      E := PWSServerEntry(GWSServers[i]);
      if (not Assigned(E)) or (not E^.Used) then Continue;
      if Assigned(E^.OnOpen)    then begin Snapshot[SnapCount] := E^.OnOpen;    Inc(SnapCount); end;
      if Assigned(E^.OnMessage) then begin Snapshot[SnapCount] := E^.OnMessage; Inc(SnapCount); end;
      if Assigned(E^.OnClose)   then begin Snapshot[SnapCount] := E^.OnClose;   Inc(SnapCount); end;
      if Assigned(E^.OnError)   then begin Snapshot[SnapCount] := E^.OnError;   Inc(SnapCount); end;
    end;
  finally
    GWSServersLock.Release;
  end;
  
  SetLength(Snapshot, SnapCount);
  for i := 0 to SnapCount - 1 do
    Snapshot[i].Mark;
  SetLength(Snapshot, 0);
end;

procedure WSExtractHandlers(Server: PWSServerEntry; Config: TValue);
var
  V, Item: TValue;
  i: Integer;
begin
  V := Config.DictVal.GetValueClone('onOpen');
  if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Server^.OnOpen := V
  else if Assigned(V) then V.Free;
  
  V := Config.DictVal.GetValueClone('onMessage');
  if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Server^.OnMessage := V
  else if Assigned(V) then V.Free;
  
  V := Config.DictVal.GetValueClone('onClose');
  if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Server^.OnClose := V
  else if Assigned(V) then V.Free;
  
  V := Config.DictVal.GetValueClone('onError');
  if Assigned(V) and (V.DataType in [dtFunction, dtNative]) then Server^.OnError := V
  else if Assigned(V) then V.Free;
  
  V := Config.DictVal.GetValueClone('pingInterval');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then
      Server^.PingIntervalMs := Trunc(V.NumVal);
    V.Free;
  end;
  
  V := Config.DictVal.GetValueClone('maxPayload');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then
      Server^.MaxPayloadBytes := Trunc(V.NumVal);
    V.Free;
  end;
  
  // ✅ A.2.2: parse subprotocols array
  V := Config.DictVal.GetValueClone('subprotocols');
  if Assigned(V) and (V.DataType = dtArray) then
  begin
    V.ArrayVal.FLock.Acquire;
    try
      for i := 0 to V.ArrayVal.Count - 1 do
      begin
        Item := V.ArrayVal[i];
        if Assigned(Item) and (Item.DataType = dtString) and
           (Trim(Item.StrVal) <> '') then
          Server^.Subprotocols.Add(Trim(Item.StrVal));
      end;
    finally
      V.ArrayVal.FLock.Release;
    end;
    V.Free;
  end
  else if Assigned(V) then
    V.Free;
  
  // ✅ A.2.3: ping/pong config
  V := Config.DictVal.GetValueClone('pongTimeout');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then
      Server^.PongTimeoutMs := Trunc(V.NumVal);
    V.Free;
  end;
  
  V := Config.DictVal.GetValueClone('pingEnabled');
  if Assigned(V) then
  begin
    Server^.PingEnabled := V.IsTrue;
    V.Free;
  end;
  
  // ✅ A.2.4: compression config
  V := Config.DictVal.GetValueClone('compression');
  if Assigned(V) then
  begin
    if V.DataType = dtString then
      Server^.CompressionEnabled := LowerCase(V.StrVal) = 'on';
    V.Free;
  end;
  
  V := Config.DictVal.GetValueClone('compressionThreshold');
  if Assigned(V) then
  begin
    if V.DataType = dtNumeric then
      Server^.CompressionThreshold := Trunc(V.NumVal);
    V.Free;
  end;
end;

procedure WSSendBadRequest(Conn: TWSConnection; const Msg: string);
var
  Names, Values: TStringList;
  Resp: RawByteString;
begin
  Names := TStringList.Create;
  Values := TStringList.Create;
  try
    Names.Add('Content-Type');   Values.Add('text/plain');
    Resp := BuildHTTPResponseRaw(400, 'Bad Request', Names, Values,
                                 RawByteString(Msg));
    WSSendRaw(Conn, Resp);
  finally
    Names.Free;
    Values.Free;
  end;
end;

procedure CallWSCallback(Cb: TValue; const Args: array of TValue);
var
  MiniVM: TVM;
  TmpChunk: TChunk;
  Env: TSymbolTable;
  i: Integer;
  ResVal: TValue;
begin
  if (not Assigned(Cb)) or not (Cb.DataType in [dtFunction, dtNative]) then Exit;

  Env := Cb.ClosureEnv;
  if not Assigned(Env) then
  begin
    if Assigned(GCurrentContext) then Env := GCurrentContext.GlobalEnv
    else Exit;
  end;

  MiniVM := nil;
  TmpChunk := nil;
  ResVal := nil;
  try
    MiniVM := TVM.Create(Env);
    TmpChunk := TChunk.Create;
    TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(Cb.Clone));
    for i := 0 to High(Args) do
      TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(Args[i].Clone));
    TmpChunk.AddInstruction(opcCall, Length(Args));
    TmpChunk.AddInstruction(opcReturn);
    ResVal := MiniVM.Run(TmpChunk);
    if Assigned(ResVal) then ResVal.Free;
  except
    on E: Exception do
      PushThreadError('WS callback: ' + E.ClassName + ': ' + E.Message);
  end;
  if Assigned(TmpChunk) then TmpChunk.Free;
  if Assigned(MiniVM) then MiniVM.Free;
end;

constructor TWSConnection.Create;
begin
  inherited Create;
  ConnID := '';
  Sock := -1;
  TLSConn := nil;
  ServerHandle := -1;
  Path := '';
  Query := '';
  Protocol := '';
  HeaderNames := TStringList.Create;
  HeaderValues := TStringList.Create;
  PeerIP := '';
  PeerPort := 0;
  State := wscsHandshake;
  FRefCount := 1;
  SendLock := TCriticalSection.Create;
  LastActivity := GetTickCount64;
  PendingPingSentAt := 0;
  PendingPingPending := False;
  PingIntervalMs := 30000;
  PongTimeoutMs := 10000;
  PingEnabled := True;
  CompressionNegotiated := False;
  CompressionThreshold := 128;
end;

destructor TWSConnection.Destroy;
begin
  if Assigned(TLSConn) then
  begin
    try TLSClose(TLSConn); except end;
    try TLSConn.Release; except end;
    TLSConn := nil;
  end;
  if Sock >= 0 then
  begin
    try NetClose(Sock); except end;
    Sock := -1;
  end;
  if Assigned(HeaderNames) then HeaderNames.Free;
  if Assigned(HeaderValues) then HeaderValues.Free;
  if Assigned(SendLock) then SendLock.Free;
  inherited;
end;

procedure TWSConnection.Retain;
begin
  InterlockedIncrement(FRefCount);
end;

procedure TWSConnection.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

function BuildWSFrameEx(Opcode: TWSOpcode; const Payload: RawByteString;
  RSV1: Boolean): RawByteString;
begin
  Result := BuildWSFrame(Opcode, Payload, True);
  if RSV1 and (Length(Result) > 0) then
    Result[1] := Char(Byte(Result[1]) or $40);
end;

function WSSendTextFrame(Conn: TWSConnection;
  const Payload: RawByteString): Boolean;
var
  Compressed, WirePayload: RawByteString;
  UseRSV1: Boolean;
begin
  UseRSV1 := False;
  WirePayload := Payload;

  if Conn.CompressionNegotiated and
     (Length(Payload) >= Conn.CompressionThreshold) then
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

  Result := WSSendRaw(Conn, BuildWSFrameEx(wsText, WirePayload, UseRSV1));
end;

function WSSendBinaryFrame(Conn: TWSConnection;
  const Payload: RawByteString): Boolean;
var
  Compressed, WirePayload: RawByteString;
  UseRSV1: Boolean;
begin
  UseRSV1 := False;
  WirePayload := Payload;

  if Conn.CompressionNegotiated and
     (Length(Payload) >= Conn.CompressionThreshold) then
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

  Result := WSSendRaw(Conn, BuildWSFrameEx(wsBinary, WirePayload, UseRSV1));
end;

function Native_WS_ListenAsync(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle: Integer;
  Server: PWSServerEntry;
  Cfg: PNBServerConfig;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'ws.listenAsync(serverHandle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  Handle := Trunc(TValue(Args[0]).NumVal);
  Server := GetWSServer(Handle);
  if not Assigned(Server) then
  begin
    errMSG.callerror(144, 'ws.listenAsync: server handle tidak valid',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  if Assigned(Server^.ListenerThread) then
  begin
    errMSG.callerror(144, 'ws.listenAsync: server sudah dalam mode listening',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  if Assigned(Server^.NBSConfig) then
  begin
    errMSG.callerror(144, 'ws.listenAsync: server sudah listenAsync',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  // B.2: TLS sekarang didukung di event mode
  if Server^.IsTLS and (not Assigned(Server^.TLSContext)) then
  begin
    errMSG.callerror(144,
      'ws.listenAsync: TLS server context tidak valid',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  if not Assigned(GWSEventLoop) then
  begin
    errMSG.callerror(144, 'ws.listenAsync: event loop belum di-init',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  // Bangun PNBServerConfig (borrow Subprotocols dari Server)
  New(Cfg);
  Cfg^.Handle := Handle;
  Cfg^.ListenSock := Server^.ListenSock;
  Cfg^.Subprotocols := Server^.Subprotocols;
  Cfg^.MaxPayloadBytes := Server^.MaxPayloadBytes;
  Cfg^.PingIntervalMs := Server^.PingIntervalMs;
  Cfg^.PongTimeoutMs := Server^.PongTimeoutMs;
  Cfg^.PingEnabled := Server^.PingEnabled;
  Cfg^.CompressionEnabled := Server^.CompressionEnabled;
  Cfg^.CompressionThreshold := Server^.CompressionThreshold;
  Cfg^.SinkCtx := Pointer(Server);
  Cfg^.IsTLS := Server^.IsTLS;
  Cfg^.TLSContext := Server^.TLSContext;
  
  // Transfer listen socket ownership: Server tidak close, event loop yang close
  Server^.ListenSock := -1;
  Server^.NBSConfig := Cfg;
  
  if not GWSEventLoop.AddServer(Cfg) then
  begin
    Server^.ListenSock := Cfg^.ListenSock;   // rollback
    Server^.NBSConfig := nil;
    Dispose(Cfg);
    errMSG.callerror(144, 'ws.listenAsync: AddServer gagal',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  Result := TValue.CreateBool(True);
end;

procedure WSSendClose(Conn: TWSConnection; Code: Word; const Reason: string);
begin
  if not Assigned(Conn) then Exit;
  if Conn.State = wscsClosed then Exit;
  WSSendRaw(Conn, BuildWSClose(Code, Reason));
  if Conn.State <> wscsClosing then
    Conn.State := wscsClosing;
end;

procedure WSRegisterWorker(W: TWSWorkerThread);
begin
  if not Assigned(GWSWorkers) then Exit;
  GWSWorkersLock.Acquire;
  try GWSWorkers.Add(W);
  finally GWSWorkersLock.Release;
  end;
end;

procedure WSUnregisterWorker(W: TWSWorkerThread);
var Idx: Integer;
begin
  if not Assigned(GWSWorkers) then Exit;
  GWSWorkersLock.Acquire;
  try
    Idx := GWSWorkers.IndexOf(W);
    if Idx >= 0 then GWSWorkers.Delete(Idx);
  finally GWSWorkersLock.Release;
  end;
end;

constructor TWSWorkerThread.Create(AClientSock, AServerHandle: Integer;
  AIsTLS: Boolean; ATLSContext: Pointer; AContext: TEngineContext);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FClientSock := AClientSock;
  FServerHandle := AServerHandle;
  FIsTLS := AIsTLS;
  FTLSContext := ATLSContext;
  FOwnerContext := AContext;
  FConn := nil;
  FRefCount := 1;
  WSRegisterWorker(Self);
end;

destructor TWSWorkerThread.Destroy;
begin
  WSUnregisterWorker(Self);
  inherited;
end;

procedure TWSWorkerThread.Execute;
var
  Server: PWSServerEntry;
  Conn: TWSConnection;
  Parser: TWSFrameParser;
  Frame: TWSFrame;
  Buf, HandshakeBuf: RawByteString;
  R, HdrEnd, i: Integer;
  NowTick: QWord;
  Names, Values: TStringList;
  Method, Path, Query, Version: string;
  ClientKey, WSVer, WSProto: string;
  WSExtensions: string;
  Parsed: Integer;
  ParseErr: string;
  BodyDiscard: RawByteString;
  FragActive: Boolean;
  FragBuf: RawByteString;
  CloseCode: Word;
  CloseReason: string;
  SavedContext: TEngineContext;
  ShouldExit: Boolean;
  ConnHandle, CloseCodeVal: TValue;
begin
  SavedContext := GCurrentContext;
  if Assigned(FOwnerContext) then
    GCurrentContext := FOwnerContext;
  
  if not Assigned(errMSG) then
    errMSG := Terror.Create;
  
  Conn := nil;
  Names := nil;
  Values := nil;
  
  try
    Server := GetWSServer(FServerHandle);
    if not Assigned(Server) then Exit;
    
    // ─── Buat koneksi ───
    Conn := TWSConnection.Create;
    Conn.Sock := FClientSock;
    Conn.ServerHandle := FServerHandle;
    Conn.ConnID := GenerateWSConnID;
    Conn.PeerIP := NetPeerIP(FClientSock);
    Conn.PeerPort := NetPeerPort(FClientSock);
    
    // ─── TLS handshake (jika wss) ───
    if FIsTLS and Assigned(FTLSContext) then
    begin
      if not TLSAccept(TLSServerContext(FTLSContext), FClientSock, Conn.TLSConn) then
      begin
        Conn.Free;
        Exit;
      end;
    end;
    
    // ─── Baca HTTP upgrade request ───
    Names := TStringList.Create;
    Values := TStringList.Create;
    HandshakeBuf := '';
    HdrEnd := 0;
    
    while Length(HandshakeBuf) < HTTP_MAX_HEADER_BYTES do
    begin
      if Assigned(Conn.TLSConn) then
        R := TLSRecvTimeout(Conn.TLSConn, 4096, 5000, Buf)
      else
        R := NetRecvTimeout(FClientSock, 4096, 5000, Buf);
      
      if R <= 0 then Break;
      HandshakeBuf := HandshakeBuf + Buf;
      // Cek \r\n\r\n
      for i := 1 to Length(HandshakeBuf) - 3 do
        if (HandshakeBuf[i] = #13) and (HandshakeBuf[i+1] = #10) and
           (HandshakeBuf[i+2] = #13) and (HandshakeBuf[i+3] = #10) then
        begin
          HdrEnd := i + 3;
          Break;
        end;
      if HdrEnd > 0 then Break;
    end;
    
    if HdrEnd = 0 then
    begin
      WSSendBadRequest(Conn, 'Incomplete handshake');
      UnregisterWSConn(Conn);
      Conn.Free;
      Exit;
    end;
    
    if not ParseRawHTTPRequest(HandshakeBuf,
        Method, Path, Query, Version,
        Names, Values, BodyDiscard,
        Parsed, ParseErr) then    
    begin
      WSSendBadRequest(Conn, 'Malformed request: ' + ParseErr);
      UnregisterWSConn(Conn);
      Conn.Free;
      Exit;
    end;
    
    // Verifikasi upgrade
    if not IsWebSocketUpgrade(Names, Values, ClientKey, WSVer, WSProto) then
    begin
      WSSendBadRequest(Conn, 'Not a WebSocket upgrade request');
      UnregisterWSConn(Conn);
      Conn.Free;
      Exit;
    end;
    
    // ✅ A.2.4: parse Sec-WebSocket-Extensions
    WSExtensions := '';
    for i := 0 to Names.Count - 1 do
      if SameText(Names[i], 'Sec-WebSocket-Extensions') then
      begin
        WSExtensions := LowerCase(Values[i]);
        Break;
      end;
    
    // Negotiate permessage-deflate
    if Server^.CompressionEnabled and
       (Pos('permessage-deflate', WSExtensions) > 0) then
    begin
      Conn.CompressionNegotiated := True;
      Conn.CompressionThreshold := Server^.CompressionThreshold;
    end;
    
    // Populate metadata
    Conn.Path := Path;
    Conn.Query := Query;
    Conn.Protocol := SelectSubprotocol(WSProto, Server^.Subprotocols);    
        
    for i := 0 to Names.Count - 1 do
    begin
      Conn.HeaderNames.Add(Names[i]);
      Conn.HeaderValues.Add(Values[i]);
    end;
    
    // ─── Register + handshake response ───
    RegisterWSConn(Conn);
    
    if not WSEmitHandshakeEx(Conn, ClientKey, Conn.Protocol, Conn.CompressionNegotiated) then
    begin
      UnregisterWSConn(Conn);
      Conn.Free;
      Exit;
    end;
    
    Conn.State := wscsOpen;
    
    // ✅ A.2.3: apply ping/pong config dari server
    Conn.PingIntervalMs := Server^.PingIntervalMs;
    Conn.PongTimeoutMs   := Server^.PongTimeoutMs;
    Conn.PingEnabled     := Server^.PingEnabled;
    Conn.LastActivity    := GetTickCount64;

    // ─── onOpen ───
    if Assigned(Server^.OnOpen) then
    begin
      ConnHandle := BuildConnHandle(Conn);
      try CallWSCallback(Server^.OnOpen, [ConnHandle]);
      finally ConnHandle.Free; end;
    end;
    
    Parser := TWSFrameParser.Create(True);
    // A.2.4: enable RSV1 kalau compression negotiated
    Parser.AllowRSV1 := Conn.CompressionNegotiated;    
    
    try
      FragActive := False;
      FragBuf := '';
      ShouldExit := False;
      
      while not ShouldExit do
      begin
        if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
        if Server^.StopRequested then
        begin
          WSSendClose(Conn, WS_CLOSE_GOING_AWAY, '');
          Break;
        end;
        if Conn.State = wscsClosing then
        begin
          ShouldExit := True;
          Break;
        end;
    
        // Recv dengan timeout pendek supaya responsif ke stop flag
        if Assigned(Conn.TLSConn) then
          R := TLSRecvTimeout(Conn.TLSConn, 8192, 1000, Buf)
        else
          R := NetRecvTimeout(Conn.Sock, 8192, 1000, Buf);
        
        if R = 0 then Break;       // peer closed
        if R < 0 then
        begin
          // ✅ A.2.3: timeout tick — cek ping/pong state
          if Conn.PingEnabled then
          begin
            NowTick := GetTickCount64;
            
            // Pong timeout?
            if Conn.PendingPingPending and
               ((NowTick - Conn.PendingPingSentAt) > QWord(Conn.PongTimeoutMs)) then
            begin
              WSSendClose(Conn, WS_CLOSE_GOING_AWAY, 'pong timeout');
              ShouldExit := True;
              Break;
            end;
            
            // Kirim ping kalau idle
            if (not Conn.PendingPingPending) and
               ((NowTick - Conn.LastActivity) > QWord(Conn.PingIntervalMs)) then
            begin
              WSSendRaw(Conn, BuildWSFrame(wsPing, '', True));
              Conn.PendingPingSentAt := NowTick;
              Conn.PendingPingPending := True;
            end;
          end;
          Continue;
        end;
        
        // Update activity: client mengirim data → hidup
        Conn.LastActivity := GetTickCount64;
        Conn.PendingPingPending := False;
        
        Parser.Append(Buf);
        
        // Parse all frames
        while True do
        begin
          try
            if not Parser.TryParse(Frame) then Break;
          except
            on E: EWSProtocolError do
            begin
              WSSendClose(Conn, WS_CLOSE_PROTOCOL_ERR, E.Message);
              ShouldExit := True;
              Break;
            end;
          end;
          
          // Update activity tiap frame valid → reset pong pending
          Conn.LastActivity := GetTickCount64;
          Conn.PendingPingPending := False;
          
          case Frame.Opcode of
            wsText, wsBinary:
              begin
                if FragActive then
                begin
                  WSSendClose(Conn, WS_CLOSE_PROTOCOL_ERR, 'unexpected data frame');
                  ShouldExit := True;
                  Break;
                end;
                if Frame.Fin then
                begin
                  // A.2.4: decompress kalau RSV1 set
                  if Frame.RSV1 and Conn.CompressionNegotiated then
                  begin
                    try
                      WSDispatchMessage(Server, Conn, WSInflatePayload(Frame.Payload));
                    except
                      on E: Exception do
                      begin
                        WSSendClose(Conn, WS_CLOSE_PROTOCOL_ERR, 'inflate failed');
                        ShouldExit := True;
                        Break;
                      end;
                    end;
                  end
                  else
                    WSDispatchMessage(Server, Conn, Frame.Payload);
                end
                else
                begin
                  FragActive := True;
                  // Simpan flag RSV1 dari frame pertama untuk fragmentasi
                  FragBuf := Frame.Payload;
                  // Note: v1 tidak dukung compress + fragmentasi bersamaan
                end;
              end;
            wsContinuation:
              begin
                if not FragActive then
                begin
                  WSSendClose(Conn, WS_CLOSE_PROTOCOL_ERR, 'unexpected continuation');
                  ShouldExit := True;
                  Break;
                end;
                FragBuf := FragBuf + Frame.Payload;
                if Length(FragBuf) > Server^.MaxPayloadBytes then
                begin
                  WSSendClose(Conn, WS_CLOSE_TOO_LARGE, '');
                  ShouldExit := True;
                  Break;
                end;
                if Frame.Fin then
                begin
                  WSDispatchMessage(Server, Conn, FragBuf);
                  FragActive := False;
                  FragBuf := '';
                end;
              end;
            wsPing:
              WSSendRaw(Conn, BuildWSFrame(wsPong, Frame.Payload, True));
            wsPong:
              ;   // update last-activity (v1: noop)
            wsClose:
              begin
                if ParseClosePayload(Frame.Payload, CloseCode, CloseReason) then
                  WSSendRaw(Conn, BuildWSClose(CloseCode, ''))
                else
                  WSSendRaw(Conn, BuildWSClose(WS_CLOSE_PROTOCOL_ERR, ''));
                ShouldExit := True;
                Break;
              end;
          end;
        end;
      end;
    finally
      Parser.Free;
      Parser := nil;
    end;

    // ─── onClose ───
    if Assigned(Server^.OnClose) then
    begin
      ConnHandle := BuildConnHandle(Conn);
      CloseCodeVal := TValue.CreateNum(WS_CLOSE_NORMAL);
      try CallWSCallback(Server^.OnClose, [ConnHandle, CloseCodeVal]);
      finally
        CloseCodeVal.Free;
        ConnHandle.Free;
      end;
    end;
    
    Conn.State := wscsClosed;
    UnregisterWSConn(Conn);
    Conn.Release;   // drop worker's initial ref
    
  except
    on E: Exception do
    begin
      PushThreadError('WSWorker ' + E.ClassName + ': ' + E.Message);
      if Assigned(Conn) then
      begin
        try UnregisterWSConn(Conn); except end;
        try Conn.Release; except end;
      end;
    end;
  end;
  
  if Assigned(Names) then Names.Free;
  if Assigned(Values) then Values.Free;
  
  // Reset thread-local freelist
  FlushThreadTLAB;
  GCurrentContext := SavedContext;
end;

procedure TWSWorkerThread.Retain;
begin
  InterlockedIncrement(FRefCount);
end;

procedure TWSWorkerThread.Release;
begin
  if InterlockedDecrement(FRefCount) = 0 then
    Self.Free;
end;

constructor TWSListenerThread.Create(AServerHandle: Integer;
  AContext: TEngineContext);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FServerHandle := AServerHandle;
  FOwnerContext := AContext;
end;

procedure TWSListenerThread.Execute;
var
  Server: PWSServerEntry;
  ClientSock: Integer;
  Worker: TWSWorkerThread;
  SavedContext: TEngineContext;
  AcceptCount: Int64;
begin
  SavedContext := GCurrentContext;
  if Assigned(FOwnerContext) then
    GCurrentContext := FOwnerContext;
  
  if not Assigned(errMSG) then
    errMSG := Terror.Create;
  
  AcceptCount := 0;
  try
    Server := GetWSServer(FServerHandle);
    if not Assigned(Server) then Exit;
    
    while True do
    begin
      if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
      if Server^.StopRequested then Break;
      if Server^.ListenSock < 0 then Break;
      
      if not NetAcceptTimeout(Server^.ListenSock, 500, ClientSock) then
      begin
        // Periodik sweep — tiap 500ms idle, cek finished workers
        WSSweepFinishedWorkers;
        Continue;
      end;
      
      Inc(AcceptCount);
      Worker := TWSWorkerThread.Create(
        ClientSock, FServerHandle, Server^.IsTLS, Server^.TLSContext,
        FOwnerContext);
      Worker.Start;
      
      // Sweep setiap 64 accept untuk batasi memory accumulation
      if (AcceptCount mod 64) = 0 then
        WSSweepFinishedWorkers;
    end;
  except
    on E: Exception do
      PushThreadError('WSListener ' + E.ClassName + ': ' + E.Message);
  end;
  
  FlushThreadTLAB;
  if Assigned(errMSG) then
  begin
    errMSG.Free;
    errMSG := nil;
  end;
  GCurrentContext := SavedContext;
end;

procedure TWSSinkBridge.HandleOnOpen(Ctx: Pointer;
  ConnID: Int64; ConnHandle: Pointer);
var
  Server: PWSServerEntry;
  ConnVal: TValue;
  NBS: TWSNBConn;
begin
  Server := PWSServerEntry(Ctx);
  if not Assigned(Server) then Exit;
  if not Assigned(Server^.OnOpen) then Exit;
  
  NBS := TWSNBConn(ConnHandle);
  ConnVal := BuildNBSConnHandle(ConnID, NBS);
  try
    CallWSCallback(Server^.OnOpen, [ConnVal]);
  finally
    ConnVal.Free;
  end;
end;

procedure TWSSinkBridge.HandleOnMessage(Ctx: Pointer;
  ConnID: Int64; const Payload: RawByteString);
var
  Server: PWSServerEntry;
  ConnVal, MsgVal: TValue;
  NBS: TWSNBConn;
begin
  Server := PWSServerEntry(Ctx);
  if not Assigned(Server) then Exit;
  if not Assigned(Server^.OnMessage) then Exit;
  
  NBS := nil;
  if Assigned(GWSEventLoop) then
    NBS := GWSEventLoop.FindConn(ConnID);
  
  ConnVal := BuildNBSConnHandle(ConnID, NBS);
  MsgVal := TValue.CreateStr(string(Payload));
  try
    CallWSCallback(Server^.OnMessage, [ConnVal, MsgVal]);
  finally
    MsgVal.Free;
    ConnVal.Free;
  end;
end;

procedure TWSSinkBridge.HandleOnClose(Ctx: Pointer;
  ConnID: Int64; Code: Word);
var
  Server: PWSServerEntry;
  ConnVal, CodeVal: TValue;
begin
  Server := PWSServerEntry(Ctx);
  if not Assigned(Server) then Exit;
  if not Assigned(Server^.OnClose) then Exit;
  
  ConnVal := BuildNBSConnHandle(ConnID, nil);
  CodeVal := TValue.CreateNum(Code);
  try
    CallWSCallback(Server^.OnClose, [ConnVal, CodeVal]);
  finally
    CodeVal.Free;
    ConnVal.Free;
  end;
end;

function Native_WS_Serve(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Port, Handle, Sock: Integer;
  Config: TValue;
  Server: PWSServerEntry;
begin
  if (Args.Count <> 2) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtDict) then
  begin
    errMSG.callerror(140, 'ws.serve(port, config) butuh (int, dict)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Port := Trunc(TValue(Args[0]).NumVal);
  Config := TValue(Args[1]);

  if (Port < 1) or (Port > 65535) then
  begin
    errMSG.callerror(138, 'ws.serve: port harus 1..65535',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  if not NetListen('0.0.0.0', Port, Sock) then
  begin
    errMSG.callerror(145, 'ws.serve: listen gagal — ' + NetLastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Handle := AllocWSServer;
  Server := GetWSServer(Handle);
  Server^.ListenSock := Sock;
  Server^.Port := Port;
  Server^.IsTLS := False;
  Server^.TLSContext := nil;

  WSExtractHandlers(Server, Config);

  Result := TValue.CreateNum(Handle);
end;

function Native_WS_ServeTLS(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Port, Handle, Sock: Integer;
  CertPath, KeyPath, SafeCert, SafeKey, HomeDir, Msg: string;
  Config: TValue;
  Server: PWSServerEntry;
  Ctx: TLSServerContext;
begin
  if (Args.Count <> 4) or
     (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) or
     (TValue(Args[3]).DataType <> dtDict) then
  begin
    errMSG.callerror(140, 'ws.serveTLS(port, cert, key, config) butuh (int, str, str, dict)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Port := Trunc(TValue(Args[0]).NumVal);
  CertPath := TValue(Args[1]).StrVal;
  KeyPath := TValue(Args[2]).StrVal;
  Config := TValue(Args[3]);

  if (Port < 1) or (Port > 65535) then
  begin
    errMSG.callerror(138, 'ws.serveTLS: port harus 1..65535',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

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
    errMSG.callerror(144, 'ws.serveTLS: libssl tidak tersedia',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Ctx := TLSServerContext.Create(SafeCert, SafeKey);
  if not Ctx.IsValid then
  begin
    Msg := Ctx.LastError;
    Ctx.Release;
    errMSG.callerror(144, 'ws.serveTLS: ' + Msg, errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  if not NetListen('0.0.0.0', Port, Sock) then
  begin
    Ctx.Release;
    errMSG.callerror(145, 'ws.serveTLS: listen gagal — ' + NetLastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Handle := AllocWSServer;
  Server := GetWSServer(Handle);
  Server^.ListenSock := Sock;
  Server^.Port := Port;
  Server^.IsTLS := True;
  Server^.TLSContext := Pointer(Ctx);
  Server^.TLSCert := SafeCert;
  Server^.TLSKey := SafeKey;

  WSExtractHandlers(Server, Config);

  Result := TValue.CreateNum(Handle);
end;

function Native_WS_Listen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle, ClientSock: Integer;
  Server: PWSServerEntry;
  Ctx: TEngineContext;
  Worker: TWSWorkerThread;
  ConnCount: Int64;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'ws.listen(serverHandle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Handle := Trunc(TValue(Args[0]).NumVal);
  Server := GetWSServer(Handle);
  if not Assigned(Server) then
  begin
    errMSG.callerror(144, 'ws.listen: server handle tidak valid',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;

  Ctx := GetContextFromEnv(CallEnv);

  ConnCount := 0;
  while True do
  begin
    if InterlockedCompareExchange(IsShuttingDown, 0, 0) = 1 then Break;
    if Server^.StopRequested then Break;

    if not NetAcceptTimeout(Server^.ListenSock, 500, ClientSock) then
      Continue;

    Inc(ConnCount);
    Worker := TWSWorkerThread.Create(
      ClientSock, Handle, Server^.IsTLS, Server^.TLSContext, Ctx);
    Worker.Start;
  end;

  Result := TValue.CreateNum(ConnCount);
end;

function Native_WS_ListenThreads(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle: Integer;
  Server: PWSServerEntry;
  Ctx: TEngineContext;
  Listener: TWSListenerThread;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'ws.listenThreads(serverHandle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Handle := Trunc(TValue(Args[0]).NumVal);
  Server := GetWSServer(Handle);
  if not Assigned(Server) then
  begin
    errMSG.callerror(144, 'ws.listenThreads: server handle tidak valid',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  if Assigned(Server^.ListenerThread) then
  begin
    errMSG.callerror(144, 'ws.listenThreads: server sudah listening',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  if Assigned(Server^.NBSConfig) then
  begin
    errMSG.callerror(144,
      'ws.listenThreads: server sudah dalam mode event (listenAsync)',
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then
  begin
    errMSG.callerror(144, 'ws.listenThreads: engine context tidak tersedia',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  Listener := TWSListenerThread.Create(Handle, Ctx);
  Server^.ListenerThread := Listener;
  Listener.Start;

  Result := TValue.CreateBool(True);
end;

function Native_WS_Broadcast(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ServerHandle, i, Count: Integer;
  Msg: TValue;
  Server: PWSServerEntry;
  Payload, Frame: RawByteString;
  Snapshot: TList;
  Conn: TWSConnection;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(140, 'ws.broadcast(handle, msg) butuh (int, any)',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(0));
  end;

  ServerHandle := Trunc(TValue(Args[0]).NumVal);
  Server := GetWSServer(ServerHandle);
  if not Assigned(Server) then Exit(TValue.CreateNum(0));

  Msg := TValue(Args[1]);
  if Msg.DataType = dtString then
    Payload := RawByteString(Msg.StrVal)
  else
    Payload := RawByteString(TValueToString(Msg, False));

  // B.1.4c: event mode — delegate ke GWSEventLoop
  if Assigned(Server^.NBSConfig) then
  begin
    if Assigned(GWSEventLoop) then
      Exit(TValue.CreateNum(GWSEventLoop.BroadcastToServer(ServerHandle, Payload)))
    else
      Exit(TValue.CreateNum(0));
  end;

  Frame := BuildWSFrame(wsText, Payload, True);

  Snapshot := TList.Create;
  try
    GWSConnectionsLock.Acquire;
    try
      for i := 0 to GWSConnections.Count - 1 do
      begin
        Conn := TWSConnection(GWSConnections.Objects[i]);
        if Assigned(Conn) and (Conn.ServerHandle = ServerHandle)
           and (Conn.State = wscsOpen) then
        begin
          Conn.Retain;
          Snapshot.Add(Conn);
        end;
      end;
    finally
      GWSConnectionsLock.Release;
    end;

    Count := 0;
    for i := 0 to Snapshot.Count - 1 do
    begin
      Conn := TWSConnection(Snapshot[i]);
      try
        if WSSendRaw(Conn, Frame) then Inc(Count);
      finally
        Conn.Release;
      end;
    end;

    Result := TValue.CreateNum(Count);
  finally
    Snapshot.Free;
  end;
end;

function Native_WS_Stop(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle: Integer;
  Server: PWSServerEntry;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'ws.stop(handle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Handle := Trunc(TValue(Args[0]).NumVal);
  Server := GetWSServer(Handle);
  if not Assigned(Server) then
    Exit(TValue.CreateBool(False));

  // Thread mode: signal flag
  Server^.StopRequested := True;

  // Event mode: hapus dari event loop (closes listening socket)
  if Assigned(Server^.NBSConfig) and Assigned(GWSEventLoop) then
    GWSEventLoop.RemoveServer(Handle);

  Result := TValue.CreateBool(True);
end;

function Native_WS_Clients(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Handle, i: Integer;
  Arr: TValueList;
  Conn: TWSConnection;
  Server: PWSServerEntry;
  NBSIds: TStringArray;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'ws.clients(handle) butuh 1 argumen',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateArray(TValueList.Create(True)));
  end;
  Handle := Trunc(TValue(Args[0]).NumVal);

  // B.1.4c: event mode — query dari GWSEventLoop
  Server := GetWSServer(Handle);
  if Assigned(Server) and Assigned(Server^.NBSConfig) then
  begin
    Arr := TValueList.Create(True);
    try
      if Assigned(GWSEventLoop) then
      begin
        NBSIds := GWSEventLoop.GetConnIDsForServer(Handle);
        for i := 0 to High(NBSIds) do
          Arr.Add(TValue.CreateStr(NBSIds[i]));
      end;
      Result := TValue.CreateArray(Arr);
    except
      Arr.Free;
      raise;
    end;
    Exit;
  end;

  Arr := TValueList.Create(True);
  try
    GWSConnectionsLock.Acquire;
    try
      for i := 0 to GWSConnections.Count - 1 do
      begin
        Conn := TWSConnection(GWSConnections.Objects[i]);
        if Assigned(Conn) and (Conn.ServerHandle = Handle)
           and (Conn.State = wscsOpen) then
          Arr.Add(TValue.CreateStr(Conn.ConnID));
      end;
    finally
      GWSConnectionsLock.Release;
    end;
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

procedure InitWSNatives(WSInst: TInstanceValue);
begin
  if not Assigned(WSInst) then Exit;

  // Server-side natives (14a-2)
  WSInst.Members.DefineVar('serve',         TValue.CreateNative(@Native_WS_Serve));
  WSInst.Members.DefineVar('serveTLS',      TValue.CreateNative(@Native_WS_ServeTLS));
  WSInst.Members.DefineVar('listen',        TValue.CreateNative(@Native_WS_Listen));
  WSInst.Members.DefineVar('listenAsync',   TValue.CreateNative(@Native_WS_ListenAsync));
  WSInst.Members.DefineVar('listenThreads', TValue.CreateNative(@Native_WS_ListenThreads));
  WSInst.Members.DefineVar('broadcast',     TValue.CreateNative(@Native_WS_Broadcast));
  WSInst.Members.DefineVar('stop',          TValue.CreateNative(@Native_WS_Stop));
  WSInst.Members.DefineVar('clients',       TValue.CreateNative(@Native_WS_Clients));
  // Note: 'connect' (client) registered in engine until Step 14b
end;


initialization
  pascak_engine.RegisterWSNatives := @InitWSNatives;
  pascak_engine.GWSEventLoop_Export := nil;   // Engine will set via FreeWSServers

finalization
  // Cleanup handled via FreeWSServers called from engine runScript finally
  // Or via engine finalization — see below
end.