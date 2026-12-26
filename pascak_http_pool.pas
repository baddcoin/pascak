unit pascak_http_pool;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs,
  pascak_net, pascak_tls;

type
  PHTTPPooledConn = ^THTTPPooledConn;
  THTTPPooledConn = record
    Key: string;
    Host: string;
    Port: Integer;
    Sock: Integer;
    TLSConn: TTLSConnection;
    TLSContextRef: TTLSContext;
    LastUsedTick: QWord;
  end;

var
  // Pool stats & config — read/write by callers (Native_HTTP_Request, Native_HTTP_PoolStats)
  GHTTPPoolHits: Int64 = 0;
  GHTTPPoolMisses: Int64 = 0;
  GHTTPPoolMaxPerHost: Integer = 8;
  GHTTPPoolIdleMs: Integer = 30000;
  GHTTPPoolLock: TCriticalSection = nil;
  GHTTPPool: TList = nil;

procedure HTTPPooledClose(c: PHTTPPooledConn);
function HTTPPoolGet(const Key: string): PHTTPPooledConn;
function HTTPPoolPut(const Key, Host: string; Port, Sock: Integer;
  TLSConn: TTLSConnection; TLSContextRef: TTLSContext): Boolean;
procedure HTTPPoolCleanupExpired;
procedure HTTPPoolClearAll;
function GetHTTPPoolCount: Integer;

implementation

function GetHTTPPoolCount: Integer;
begin
  if not Assigned(GHTTPPool) then Exit(0);
  GHTTPPoolLock.Acquire;
  try
    Result := GHTTPPool.Count;
  finally
    GHTTPPoolLock.Release;
  end;
end;

procedure EnsurePoolInit;
begin
  if not Assigned(GHTTPPoolLock) then
  begin
    GHTTPPoolLock := TCriticalSection.Create;
    GHTTPPool := TList.Create;
  end;
end;

procedure HTTPPooledClose(c: PHTTPPooledConn);
begin
  if not Assigned(c) then Exit;
  if Assigned(c^.TLSConn) then
  begin
    try TLSClose(c^.TLSConn); except end;
    try c^.TLSConn.Release; except end;
    c^.TLSConn := nil;
  end;
  if Assigned(c^.TLSContextRef) then
  begin
    try c^.TLSContextRef.Release; except end;
    c^.TLSContextRef := nil;
  end;
  if c^.Sock >= 0 then
  begin
    try NetClose(c^.Sock); except end;
    c^.Sock := -1;
  end;
  Dispose(c);
end;

function HTTPPoolGet(const Key: string): PHTTPPooledConn;
var
  i: Integer;
  c: PHTTPPooledConn;
  NowTick: QWord;
begin
  Result := nil;
  EnsurePoolInit;
  NowTick := GetTickCount64;
  GHTTPPoolLock.Acquire;
  try
    i := GHTTPPool.Count - 1;
    while i >= 0 do
    begin
      c := PHTTPPooledConn(GHTTPPool[i]);
      if not Assigned(c) then
      begin
        GHTTPPool.Delete(i);
        Dec(i); Continue;
      end;
      // Expired?
      if (NowTick - c^.LastUsedTick) > QWord(GHTTPPoolIdleMs) then
      begin
        GHTTPPool.Delete(i);
        HTTPPooledClose(c);
        Dec(i); Continue;
      end;
      if c^.Key = Key then
      begin
        Result := c;
        GHTTPPool.Delete(i);
        Exit;
      end;
      Dec(i);
    end;
  finally
    GHTTPPoolLock.Release;
  end;
end;

function HTTPPoolPut(const Key, Host: string; Port, Sock: Integer;
  TLSConn: TTLSConnection; TLSContextRef: TTLSContext): Boolean;
var
  c: PHTTPPooledConn;
  CountSameHost, i: Integer;
begin
  Result := False;
  if Sock < 0 then Exit;
  EnsurePoolInit;

  GHTTPPoolLock.Acquire;
  try
    CountSameHost := 0;
    for i := 0 to GHTTPPool.Count - 1 do
    begin
      c := PHTTPPooledConn(GHTTPPool[i]);
      if Assigned(c) and (c^.Key = Key) then Inc(CountSameHost);
    end;

    if CountSameHost >= GHTTPPoolMaxPerHost then
      Exit(False);

    New(c);
    c^.Key := Key;
    c^.Host := Host;
    c^.Port := Port;
    c^.Sock := Sock;
    c^.TLSConn := TLSConn;
    c^.TLSContextRef := TLSContextRef;
    c^.LastUsedTick := GetTickCount64;
    GHTTPPool.Add(c);
    Result := True;
  finally
    GHTTPPoolLock.Release;
  end;
end;

procedure HTTPPoolCleanupExpired;
var
  i: Integer;
  c: PHTTPPooledConn;
  NowTick: QWord;
begin
  if not Assigned(GHTTPPoolLock) or not Assigned(GHTTPPool) then Exit;
  NowTick := GetTickCount64;
  GHTTPPoolLock.Acquire;
  try
    i := GHTTPPool.Count - 1;
    while i >= 0 do
    begin
      c := PHTTPPooledConn(GHTTPPool[i]);
      if (not Assigned(c)) or
         ((NowTick - c^.LastUsedTick) > QWord(GHTTPPoolIdleMs)) then
      begin
        GHTTPPool.Delete(i);
        if Assigned(c) then HTTPPooledClose(c);
      end;
      Dec(i);
    end;
  finally
    GHTTPPoolLock.Release;
  end;
end;

procedure HTTPPoolClearAll;
var
  i: Integer;
  c: PHTTPPooledConn;
begin
  if not Assigned(GHTTPPoolLock) or not Assigned(GHTTPPool) then Exit;
  GHTTPPoolLock.Acquire;
  try
    for i := 0 to GHTTPPool.Count - 1 do
    begin
      c := PHTTPPooledConn(GHTTPPool[i]);
      if Assigned(c) then HTTPPooledClose(c);
    end;
    GHTTPPool.Clear;
  finally
    GHTTPPoolLock.Release;
  end;
end;

finalization
  if Assigned(GHTTPPoolLock) then
  begin
    try HTTPPoolClearAll; except end;
    try GHTTPPool.Free; except end;
    GHTTPPool := nil;
    try GHTTPPoolLock.Free; except end;
    GHTTPPoolLock := nil;
  end;
end.