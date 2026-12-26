unit pascak_gui_pathc;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, syncobjs, 
  fpjson, jsonparser,  
  contnrs, dateutils,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_vm_instruction_types,
  pascak_net,
  pascak_tls,
  pascak_http,
  pascak_http_server,
  pascak_ws_server,
  pascak_ws_dispatch,
  pascak_sandbox,
  pascak_proc,
  pascak_json,
  pascak_runtime_globals;

type
  TGuiApp = class
  public
    Handle: Integer;
    Port: Integer;
    WSPort: Integer;
    Title: string;
    HTML: string;
    HttpHandle: Integer;
    WSHandle: Integer;
    PollTimerID: Int64;
    Bindings: TDictValue;
    Running: Boolean;
    IsTLS: Boolean;
    TLSContext: Pointer;
    TLSCertPath: string;
    TLSKeyPath: string;
    HasAssetWatch: Boolean;
    HotReloadInjected: Boolean;
    StaticRoot: string;
    constructor Create(AHandle, APort, AWSPort: Integer; const ATitle: string);
    destructor Destroy; override;
  end;

  THotWatchThread = class(TThread)
  protected
    procedure Execute; override;
  end;
  
procedure InitGuiPathCNatives(Env: TSymbolTable);
procedure ShutdownGuiPathC;
procedure EnableHotWatch(const Spec: string);
function HotWatch_IsDir(const Path: string): Boolean;


var
  GGuiApps: TList = nil;
  GWatchMode: Boolean = False;
  GWatchSpec: string = '';

implementation

var
  GGuiAppCounter: LongInt = 0;
  GGuiAppsLock: TCriticalSection = nil;
  GGuiAppsInitialized: Boolean = False;
  GHotWatchThread: TThread = nil;
  GHotWatchFiles: array of THotWatchFile;


procedure EnsureGuiAppsInit;
begin
  if not Assigned(GGuiAppsLock) then GGuiAppsLock := TCriticalSection.Create;
  if GGuiAppsInitialized then Exit;
  GGuiAppsLock.Acquire;
  try
    if not GGuiAppsInitialized then
    begin
      GGuiApps := TList.Create;
      GGuiAppsInitialized := True;
    end;
  finally
    GGuiAppsLock.Release;
  end;
end;

function GuiAppByHandle(H: Integer): TGuiApp;
var
  i: Integer;
begin
  Result := nil;
  EnsureGuiAppsInit;
  GGuiAppsLock.Acquire;
  try
    for i := 0 to GGuiApps.Count - 1 do
      if TGuiApp(GGuiApps[i]).Handle = H then
        Exit(TGuiApp(GGuiApps[i]));
  finally
    GGuiAppsLock.Release;
  end;
end;

function GuiAppsGetLast: TGuiApp;
begin
  Result := nil;
  EnsureGuiAppsInit;
  GGuiAppsLock.Acquire;
  try
    if GGuiApps.Count > 0 then Result := TGuiApp(GGuiApps.Last);
  finally
    GGuiAppsLock.Release;
  end;
end;

{ v1.11.1: helper — extract path from HTTP request dict }
function ExtractReqPath(Args: TObjectList): string;
var
  Req, PathVal: TValue;
begin
  Result := '';
  if Args.Count < 1 then Exit;
  Req := TValue(Args[0]);
  if (not Assigned(Req)) or (Req.DataType <> dtDict) then Exit;
  PathVal := Req.DictVal.GetValueClone('path');
  try
    if Assigned(PathVal) and (PathVal.DataType = dtString) then
      Result := PathVal.StrVal;
  finally
    if Assigned(PathVal) then PathVal.Free;
  end;
end;

{ v1.11.1: resolve req path to file inside root; '' if invalid/traversal }
function ResolveStaticFilePath(const Root, ReqPath: string): string;
var
  Rel, NormRoot, FullPath, Padded: string;
begin
  Result := '';
  if (Root = '') or (ReqPath = '') then Exit;
  Rel := ReqPath;
  if Rel = '/' then Rel := '/index.html';
  if (Length(Rel) > 0) and (Rel[1] = '/') then
    Rel := Copy(Rel, 2, Length(Rel));
  if Pos('\', Rel) > 0 then Exit;
  if Pos(#0, Rel) > 0 then Exit;
  Padded := '/' + Rel + '/';
  if Pos('/../', Padded) > 0 then Exit;
  NormRoot := ExpandFileName(IncludeTrailingPathDelimiter(Root));
  FullPath := ExpandFileName(NormRoot + Rel);
  if Copy(FullPath, 1, Length(NormRoot)) <> NormRoot then Exit;
  Result := FullPath;
end;

{ v1.11.1: read file bytes as string }
function ReadFileToString(const Path: string): string;
var
  FS: TFileStream;
begin
  Result := '';
  if not FileExists(Path) then Exit;
  FS := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, FS.Size);
    if FS.Size > 0 then
      FS.ReadBuffer(Result[1], FS.Size);
  finally
    FS.Free;
  end;
end;

{ v1.11.7: ETag helper — strong tag from mtime + size }
{ v1.11.10: Last-Modified / If-Modified-Since helpers }
function GetFileMTime(const Path: string): Int64;
var
  SR: TSearchRec;
begin
  Result := 0;
  if FindFirst(Path, faAnyFile, SR) = 0 then
  begin
    try
      Result := DateTimeToUnix(FileDateToDateTime(SR.Time), False);
    finally
      FindClose(SR);
    end;
  end;
end;

function FormatRFC1123(UnixSecs: Int64): string;
const
  DAYS: array[0..6] of string = ('Sun','Mon','Tue','Wed','Thu','Fri','Sat');
  MONTHS: array[1..12] of string = ('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec');
var
  DT: TDateTime;
  Y, M, D, H, Mi, S, MS: Word;
  WDay: Integer;
begin
  DT := UnixToDateTime(UnixSecs, True);
  DecodeDateTime(DT, Y, M, D, H, Mi, S, MS);
  WDay := DayOfWeek(DT);
  Result := DAYS[WDay - 1] + ', ' +
            Format('%.2d', [D]) + ' ' +
            MONTHS[M] + ' ' +
            Format('%.4d', [Y]) + ' ' +
            Format('%.2d', [H]) + ':' +
            Format('%.2d', [Mi]) + ':' +
            Format('%.2d', [S]) + ' GMT';
end;

function ParseRFC1123(const S: string): Int64;
const
  MONTHS: array[1..12] of string = ('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec');
var
  P, D, M, Y, H, Mi, Se, I: Integer;
  MonthStr: string;
begin
  Result := 0;
  if Length(S) < 25 then Exit;
  P := Pos(',', S);
  if P = 0 then Exit;
  P := P + 2;
  if P + 20 > Length(S) then Exit;
  try
    D := StrToInt(Copy(S, P, 2));
    MonthStr := Copy(S, P + 3, 3);
    Y := StrToInt(Copy(S, P + 7, 4));
    H := StrToInt(Copy(S, P + 12, 2));
    Mi := StrToInt(Copy(S, P + 15, 2));
    Se := StrToInt(Copy(S, P + 18, 2));
  except
    Exit;
  end;
  M := 0;
  for I := 1 to 12 do
    if MONTHS[I] = MonthStr then
    begin
      M := I;
      Break;
    end;
  if M = 0 then Exit;
  try
    Result := DateTimeToUnix(EncodeDateTime(Y, M, D, H, Mi, Se, 0), True);
  except
    Result := 0;
  end;
end;

function GetFileETag(const Path: string): string;
var
  SR: TSearchRec;
begin
  Result := '';
  if FindFirst(Path, faAnyFile, SR) = 0 then
  begin
    Result := '"' + IntToHex(QWord(SR.Time), 16) + '-' + IntToHex(Int64(SR.Size), 16) + '"';
    FindClose(SR);
  end;
end;

{ v1.11.7: case-insensitive request header extractor }
function ExtractReqHeader(Args: TObjectList; const Name: string): string;
var
  Req, HeadersVal, HV: TValue;
  Keys: TStringArray;
  I: Integer;
  LowerName: string;
begin
  Result := '';
  if Args.Count < 1 then Exit;
  Req := TValue(Args[0]);
  if (not Assigned(Req)) or (Req.DataType <> dtDict) then Exit;
  HeadersVal := Req.DictVal.GetValueClone('headers');
  if (not Assigned(HeadersVal)) or (HeadersVal.DataType <> dtDict) then
  begin
    if Assigned(HeadersVal) then HeadersVal.Free;
    Exit;
  end;
  try
    LowerName := LowerCase(Name);
    Keys := HeadersVal.DictVal.GetKeys;
    for I := 0 to High(Keys) do
    begin
      if LowerCase(Keys[I]) = LowerName then
      begin
        HV := HeadersVal.DictVal.GetValueClone(Keys[I]);
        try
          if Assigned(HV) and (HV.DataType = dtString) then
            Result := HV.StrVal;
        finally
          if Assigned(HV) then HV.Free;
        end;
        Exit;
      end;
    end;
  finally
    HeadersVal.Free;
  end;
end;

function HotWatch_IsDir(const Path: string): Boolean;
var
  SR: TSearchRec;
begin
  Result := False;
  if Path = '' then Exit;
  if FindFirst(Path, faAnyFile, SR) = 0 then
  begin
    Result := (SR.Attr and faDirectory) <> 0;
    FindClose(SR);
  end;
end;

function HotWatch_FileSize(const Path: string): Int64;
var
  SR: TSearchRec;
begin
  Result := -1;
  if FindFirst(Path, faAnyFile, SR) = 0 then
  begin
    Result := SR.Size;
    FindClose(SR);
  end;
end;

procedure HotWatch_AddFile(const Path: string; IsSource: Boolean=true);
var
  Idx: Integer;
begin
  Idx := Length(GHotWatchFiles);
  SetLength(GHotWatchFiles, Idx + 1);
  GHotWatchFiles[Idx].Path := Path;
  GHotWatchFiles[Idx].InitialAge := FileAge(Path);
  GHotWatchFiles[Idx].InitialSize := HotWatch_FileSize(Path);
  GHotWatchFiles[Idx].IsSource := IsSource;
end;

function HotWatch_AddAssetDir(const Dir: string): Boolean;
{ v1.11.1: recursive walk (subdirs included) }
var
  SR: TSearchRec;
  Mask, FullPath: string;
  HasSlash: Boolean;
  Count: Integer;
begin
  Result := False;
  Count := 0;
  HasSlash := (Length(Dir) > 0) and (Dir[Length(Dir)] = '/');
  if HasSlash then Mask := Dir + '*' else Mask := Dir + '/*';
  if FindFirst(Mask, faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then Continue;
        if HasSlash then FullPath := Dir + SR.Name
        else FullPath := Dir + '/' + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
        begin
          if HotWatch_AddAssetDir(FullPath) then Inc(Count);
        end
        else
        begin
          HotWatch_AddFile(FullPath, False);
          Inc(Count);
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
  Result := Count > 0;
end;

procedure HotWatch_AddDir(const Dir: string);
var
  SR: TSearchRec;
  Mask, FullPath: string;
  HasSlash: Boolean;
begin
  HasSlash := (Length(Dir) > 0) and (Dir[Length(Dir)] = '/');
  if HasSlash then
    Mask := Dir + '*.pas'
  else
    Mask := Dir + '/*.pas';

  if FindFirst(Mask, faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') and
         ((SR.Attr and faDirectory) = 0) then
      begin
        if HasSlash then
          FullPath := Dir + SR.Name
        else
          FullPath := Dir + '/' + SR.Name;
        HotWatch_AddFile(FullPath);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

procedure HotWatch_AddPath(const Path: string);
begin
  if Path = '' then Exit;
  if HotWatch_IsDir(Path) then
    HotWatch_AddDir(Path)
  else
    HotWatch_AddFile(Path);
end;

procedure EnsureHotWatchThread;
begin
  if Assigned(GHotWatchThread) then Exit;
  GHotWatchThread := THotWatchThread.Create(True);
  GHotWatchThread.FreeOnTerminate := False;
  GHotWatchThread.Start;
end;

procedure EnableHotWatch(const Spec: string);
var
  I: Integer;
  Cur: string;
  Ch: Char;
begin
  GHotWatchFiles := nil;

  Cur := '';
  for I := 1 to Length(Spec) do
  begin
    Ch := Spec[I];
    if Ch = ',' then
    begin
      if Cur <> '' then HotWatch_AddPath(Cur);
      Cur := '';
    end
    else
      Cur := Cur + Ch;
  end;
  if Cur <> '' then HotWatch_AddPath(Cur);

  if Length(GHotWatchFiles) = 0 then
  begin
    WriteLn('[hot-reload] WARN: no files matched spec: ', Spec);
    Flush(Output);
    Exit;
  end;

  WriteLn('[hot-reload] watching ', Length(GHotWatchFiles), ' file(s):');
  for I := 0 to High(GHotWatchFiles) do
    WriteLn('[hot-reload]   - ', GHotWatchFiles[I].Path);
  WriteLn('[hot-reload] poll=500ms; any file change -> exit(0)');
  Flush(Output);

  GHotWatchThread := THotWatchThread.Create(True);
  GHotWatchThread.FreeOnTerminate := False;
  GHotWatchThread.Start;
end;

procedure BroadcastHotReloadToGUI;
var
  I, N, Sent: Integer;
  App: TGuiApp;
begin
  Sent := 0;
  N := 0;
  if Assigned(GGuiAppsLock) then GGuiAppsLock.Acquire;
  try
    if Assigned(GGuiApps) then
    begin
      N := GGuiApps.Count;
      for I := 0 to N - 1 do
      begin
        App := TGuiApp(GGuiApps[I]);
        if (App.WSHandle > 0) and Assigned(GWSEventLoop) then
          try
            Inc(Sent, GWSEventLoop.BroadcastToServer(App.WSHandle,
              RawByteString('{"type":"reload"}')));
          except end;
      end;
    end;
  finally
    if Assigned(GGuiAppsLock) then GGuiAppsLock.Release;
  end;
  WriteLn('[hot-reload] broadcast reload: ', Sent, ' client(s) across ', N, ' GUI app(s)');
  Flush(Output);
end;

procedure InjectHotReloadJS(App: TGuiApp);
var
  JsBlock, WsPortStr: string;
begin
  WsPortStr := IntToStr(App.WSPort);
  JsBlock :=
    '<script>(function(){' +
    'var PORT=' + WsPortStr + ';' +
    'var proto=location.protocol==="https:"?"wss:":"ws:";' +
    'var url=proto+"//"+location.hostname+":"+PORT+"/";' +
    'function connect(){try{' +
    'var ws=new WebSocket(url);' +
    'ws.onmessage=function(e){try{var d=JSON.parse(e.data);' +
    'if(d&&d.type==="reload"){console.log("[hot] reload");location.reload();}}catch(_){}};' +
    'ws.onclose=function(){setTimeout(connect,1000);};' +
    'ws.onerror=function(){};' +
    '}catch(_){setTimeout(connect,2000);}}' +
    'connect();})();</script>';

  if Pos('</body>', App.HTML) > 0 then
    App.HTML := StringReplace(App.HTML, '</body>', JsBlock + '</body>', [rfReplaceAll])
  else
    App.HTML := App.HTML + JsBlock;

  WriteLn('[hot-reload] injected WS reload JS (WSPort=', WsPortStr, ')');
  Flush(Output);
  App.HotReloadInjected := True;
end;

constructor TGuiApp.Create(AHandle, APort, AWSPort: Integer; const ATitle: string);
begin
  inherited Create;
  Handle := AHandle;
  Port := APort;
  WSPort := AWSPort;
  Title := ATitle;
  HTML := '<!DOCTYPE html><html><body><h1>' + ATitle + '</h1></body></html>';
  HttpHandle := -1;
  WSHandle := -1;
  PollTimerID := 0;
  Bindings := TDictValue.Create;
  Running := False;
end;

destructor TGuiApp.Destroy;
begin
  if Assigned(Bindings) then Bindings.Free;
  if Assigned(TLSContext) then
  begin
    try TLSServerContext(TLSContext).Release; except end;
    TLSContext := nil;
  end;
  inherited;
end;

procedure THotWatchThread.Execute;
var
  I: Integer;
  CurAge: LongInt;
  CurSize: Int64;
  Changed: Boolean;
begin
  while not Terminated do
  begin
    Sleep(500);
    for I := 0 to High(GHotWatchFiles) do
    begin
      CurAge := FileAge(GHotWatchFiles[I].Path);
      CurSize := HotWatch_FileSize(GHotWatchFiles[I].Path);
      Changed := (CurAge <> GHotWatchFiles[I].InitialAge) or
                 (CurSize <> GHotWatchFiles[I].InitialSize);
      if Changed then
      begin
        WriteLn('');
        WriteLn('[hot-reload] detected change in: ', GHotWatchFiles[I].Path);

        { v1.11.0: asset files — reload only, do NOT halt }
        if not GHotWatchFiles[I].IsSource then
        begin
          if Assigned(GWSEventLoop) then
          begin
            BroadcastHotReloadToGUI();
            Sleep(300);
          end;
          GHotWatchFiles[I].InitialAge := CurAge;
          GHotWatchFiles[I].InitialSize := CurSize;
          Flush(Output);
          Continue;
        end;

        { source file — existing behavior: broadcast + halt for restart }
        if GHotMode and Assigned(GWSEventLoop) then
        begin
          BroadcastHotReloadToGUI();
          Sleep(300);
        end;

        WriteLn('[hot-reload] exiting (0) — wrapper should restart process');
        WriteLn('[hot-reload] tip: while true; do pascak --dev --watch app.pas; sleep 1; done');
        Flush(Output);

        { v1.7.0: graceful shutdown — signal RunLoop to break so shutdown
          hooks, H2 pool cleanup, WS close frames all execute naturally. }
        InterlockedExchange(IsShuttingDown, 1);
        WriteLn('[hot-reload] graceful shutdown requested');
        Flush(Output);
        Sleep(2000);  // graceful window extended
        Flush(Output);
        WriteLn('[hot-reload] graceful window expired — force halt');
        Flush(Output);
        Halt(0);
      end;
    end;
  end;
end;

function Native_GUI_Bind(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
begin
  if (Args.Count <> 3) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtFunction) then
  begin
    errMSG.callerror(140, 'gui.bind(handle, name, fn)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App := GuiAppByHandle(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(App) then
  begin
    errMSG.callerror(144, 'gui.bind: invalid handle', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App.Bindings.SetValue(TValue(Args[1]).StrVal, TValue(Args[2]).Clone);
  Result := TValue.CreateBool(True);
end;

function Native_GUI_Open(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  URL: string;
  OutS, ErrS: RawByteString;
  ExitCode: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'gui.open(handle)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App := GuiAppByHandle(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(App) then
  begin
    errMSG.callerror(144, 'gui.open: invalid handle', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  if App.IsTLS then
    URL := 'https://localhost:' + IntToStr(App.Port) + '/'
  else
    URL := 'http://localhost:' + IntToStr(App.Port) + '/';

  if ProcExec('termux-open-url', [URL], OutS, ErrS, ExitCode, 5000) then
    if ExitCode = 0 then
    begin
      Result := TValue.CreateBool(True);
      Exit;
    end;

  if ProcExec('xdg-open', [URL], OutS, ErrS, ExitCode, 5000) then
    if ExitCode = 0 then
    begin
      Result := TValue.CreateBool(True);
      Exit;
    end;

  Result := TValue.CreateBool(False);
end;

function Native_GUI_HttpHandler(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  D, H: TDictValue;
  Body, Html: string;
  WsPort: Integer;
  Script, WsScheme: string;
  { v1.11.1: static serving }
  ReqPath, SFilePath, SContent, SCT: string;
  { v1.11.7: caching }
  SETag, SIfNoneMatch: string;
  { v1.11.10: Last-Modified / If-Modified-Since }
  SMTime, SIfModUnix: Int64;
  SIfModSince: string;
begin
  App := GuiAppsGetLast;
  if not Assigned(App) then
  begin
    D := TDictValue.Create;
    D.SetValue('status', TValue.CreateNum(500));
    D.SetValue('body', TValue.CreateStr('no GUI app'));
    Exit(TValue.CreateDict(D));
  end;

  { v1.11.1: static file serving — try first, fall through to HTML }
  if App.StaticRoot <> '' then
  begin
    ReqPath := ExtractReqPath(Args);
    if ReqPath <> '' then
    begin
      SFilePath := ResolveStaticFilePath(App.StaticRoot, ReqPath);
      if (SFilePath <> '') and FileExists(SFilePath) then
      begin
        SCT := MimeTypeFromExt(SFilePath);
        SETag := GetFileETag(SFilePath);
        SMTime := GetFileMTime(SFilePath);
        SIfNoneMatch := ExtractReqHeader(Args, 'if-none-match');
        SIfModSince := ExtractReqHeader(Args, 'if-modified-since');
        D := TDictValue.Create;
        H := TDictValue.Create;
        H.SetValue('Cache-Control', TValue.CreateStr('no-cache'));
        if SETag <> '' then
          H.SetValue('ETag', TValue.CreateStr(SETag));
        if SMTime > 0 then
          H.SetValue('Last-Modified', TValue.CreateStr(FormatRFC1123(SMTime)));
        { v1.11.7: 304 via If-None-Match }
        if (SETag <> '') and (SIfNoneMatch = SETag) then
        begin
          D.SetValue('status', TValue.CreateNum(304));
          D.SetValue('headers', TValue.CreateDict(H));
          D.SetValue('body', TValue.CreateStr(''));
          Exit(TValue.CreateDict(D));
        end;
        { v1.11.10: 304 via If-Modified-Since — only if INM absent
          (RFC 7232 §6: INM takes precedence over IMS when both present) }
        if (SIfNoneMatch = '') and (SMTime > 0) and (SIfModSince <> '') then
        begin
          SIfModUnix := ParseRFC1123(SIfModSince);
          if (SIfModUnix > 0) and (SMTime <= SIfModUnix) then
          begin
            D.SetValue('status', TValue.CreateNum(304));
            D.SetValue('headers', TValue.CreateDict(H));
            D.SetValue('body', TValue.CreateStr(''));
            Exit(TValue.CreateDict(D));
          end;
        end;
        SContent := ReadFileToString(SFilePath);
        H.SetValue('Content-Type', TValue.CreateStr(SCT));
        D.SetValue('status', TValue.CreateNum(200));
        D.SetValue('headers', TValue.CreateDict(H));
        D.SetValue('body', TValue.CreateStr(SContent));
        Exit(TValue.CreateDict(D));
      end;
    end;
  end;

  Html := App.HTML;
  WsPort := App.WSPort;

  WsScheme := 'ws';
  if App.IsTLS then WsScheme := 'wss';
  
  Script :=
    '<script>' +
    '(function(){' +
    'var ws=new WebSocket("' + WsScheme + '://localhost:' + IntToStr(WsPort) + '/");' +
    'var pending={};' +
    'ws.onmessage=function(e){' +
    'try{var m=JSON.parse(e.data);' +
    'if(m.id&&pending[m.id]){pending[m.id](m);delete pending[m.id];}' +
    '}catch(err){console.error("[pascak] parse:",err);}' +
    '};' +
    'window.pascak={call:function(method,args){' +
    'return new Promise(function(resolve,reject){' +
    'var id=Math.random().toString(36).slice(2);' +
    'pending[id]=function(m){if(m.error)reject(new Error(m.error));else resolve(m.result);};' +
    'ws.send(JSON.stringify({id:id,method:method,args:args||[]}));' +
    '});' +
    '}};' +
    '})();' +
    '</script>';

  if Pos('</body>', Html) > 0 then
    Html := StringReplace(Html, '</body>', Script + '</body>', [rfReplaceAll])
  else
    Html := Html + Script;

  D := TDictValue.Create;
  H := TDictValue.Create;
  H.SetValue('Content-Type', TValue.CreateStr('text/html; charset=utf-8'));
  Body := Html;
  D.SetValue('status', TValue.CreateNum(200));
  D.SetValue('headers', TValue.CreateDict(H));
  D.SetValue('body', TValue.CreateStr(Body));
  Result := TValue.CreateDict(D);
end;

function Native_GUI_WsHandler(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Conn, Msg: TValue;
  JData: TJSONData;
  JObj: TJSONObject;
  CmdId, Method: string;
  App: TGuiApp;
  Fn, ResVal, RespVal: TValue;
  MiniVM: TVM;
  TmpChunk: TChunk;
  ArgsArrayVal: TValue;
  ArgsList: TValueArray;
  JArr: TJSONArray;
  JArgs: TJSONData;
  I: Integer;
  RespDict: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count < 2 then Exit;
  Conn := TValue(Args[0]);
  Msg := TValue(Args[1]);
  if (not Assigned(Conn)) or (Conn.DataType <> dtDict) then Exit;
  if (not Assigned(Msg)) or (Msg.DataType <> dtString) then Exit;

  JData := nil;
  try
    try JData := GetJSON(Msg.StrVal); except Exit; end;
    if (not Assigned(JData)) or (JData.JSONType <> jtObject) then Exit;
    JObj := TJSONObject(JData);
    CmdId := JObj.Get('id', '0');
    Method := JObj.Get('method', '');

    App := GuiAppsGetLast;
    if not Assigned(App) then Exit;

    Fn := App.Bindings.GetValueClone(Method);
    if (not Assigned(Fn)) or (Fn.DataType <> dtFunction) then
    begin
      if Assigned(Fn) then Fn.Free;
      RespDict := TDictValue.Create;
      try
        RespDict.SetValue('id', TValue.CreateStr(CmdId));
        RespDict.SetValue('error', TValue.CreateStr('method not found: ' + Method));
        RespVal := TValue.CreateDict(RespDict);
        try ExecuteNativeTypeMethod(Conn, 'send', [RespVal]);
        finally RespVal.Free; end;
      except RespDict.Free; raise; end;
      Exit;
    end;

    SetLength(ArgsList, 0);
    JArgs := JObj.Find('args');
    if Assigned(JArgs) and (JArgs.JSONType = jtArray) then
    begin
      JArr := TJSONArray(JArgs);
      SetLength(ArgsList, JArr.Count);
      for I := 0 to JArr.Count - 1 do
        ArgsList[I] := ConvertJSONToTValue(JArr.Items[I], 0);
    end;

    MiniVM := TVM.Create(CallEnv.GetGlobal);
    TmpChunk := TChunk.Create;
    ArgsArrayVal := nil;
    try
      // Pack all args into ONE array value — matches RegisterNative convention
      ArgsArrayVal := TValue.CreateArray(TValueList.Create(True));
      for I := 0 to High(ArgsList) do
        ArgsArrayVal.ArrayVal.Add(ArgsList[I].Clone);

      TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(Fn.Clone));
      TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(ArgsArrayVal.Clone));
      TmpChunk.AddInstruction(opcCall, 1);
      TmpChunk.AddInstruction(opcReturn);
      try
        ResVal := MiniVM.Run(TmpChunk);
      except
        on E: Exception do
        begin
          // Return error to client
          if Assigned(ResVal) then begin ResVal.Free; ResVal := nil; end;
          RespDict := TDictValue.Create;
          try
            RespDict.SetValue('id', TValue.CreateStr(CmdId));
            RespDict.SetValue('error', TValue.CreateStr(E.Message));
            RespVal := TValue.CreateDict(RespDict);
            try ExecuteNativeTypeMethod(Conn, 'send', [RespVal]);
            finally RespVal.Free; end;
          except RespDict.Free; raise; end;
          Exit;
        end;
      end;
    finally
      if Assigned(ArgsArrayVal) then ArgsArrayVal.Free;
      TmpChunk.Free;
      MiniVM.Free;
      Fn.Free;
      for I := 0 to High(ArgsList) do if Assigned(ArgsList[I]) then ArgsList[I].Free;
    end;

    RespDict := TDictValue.Create;
    try
      RespDict.SetValue('id', TValue.CreateStr(CmdId));
      if Assigned(ResVal) then
      begin
        RespDict.SetValue('result', ResVal);
        ResVal := nil;
      end else
        RespDict.SetValue('result', TValue.CreateNull);
      RespVal := TValue.CreateDict(RespDict);
    except RespDict.Free; raise; end;

    try ExecuteNativeTypeMethod(Conn, 'send', [RespVal]);
    finally
      RespVal.Free;
      if Assigned(ResVal) then ResVal.Free;
    end;
  finally
    if Assigned(JData) then JData.Free;
  end;
end;

function Native_GUI_Poll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  E: PHTTPServerEntry;
  ClientSock: Integer;
  ClientList: TValueList;
  ArgsArr, FuncVal: TValue;
  Ctx: TEngineContext;
  Guard: Integer;
begin
  Result := TValue.CreateNull;
  App := GuiAppsGetLast;
  if (not Assigned(App)) or (App.HttpHandle < 0) or (not App.Running) then Exit;

  E := GetHTTPServer(App.HttpHandle);
  if (not Assigned(E)) or (E^.ListenSock < 0) or E^.StopRequested then Exit;

  Ctx := GetContextFromEnv(CallEnv);
  if not Assigned(Ctx) then Exit;

  Guard := 0;
  while (Guard < 32) and NetAcceptTimeout(E^.ListenSock, 1, ClientSock) do
  begin
    Inc(Guard);
    ClientList := TValueList.Create(True);
    try
      ClientList.Add(TValue.CreateNum(ClientSock));
      ClientList.Add(E^.Handler.Clone);
      ClientList.Add(TValue.CreateBool(E^.IsTLS));
      if E^.IsTLS and Assigned(E^.TLSContext) then
        ClientList.Add(TValue.CreatePtr(E^.TLSContext))
      else
        ClientList.Add(TValue.CreatePtr(nil));
      ArgsArr := TValue.CreateArray(ClientList);
    except
      ClientList.Free;
      NetClose(ClientSock);
      raise;
    end;

    FuncVal := TValue.CreateNative(@Worker_HandleClient);
    try
      try
        EnsureWorkerPoolForCtx(Ctx);
        Ctx.WorkerPool.EnqueueTask(FuncVal, ArgsArr, nil);
      except
        NetClose(ClientSock);
      end;
    finally
      FuncVal.Free;
      ArgsArr.Free;
    end;
  end;
end;

function Native_GUI_Start(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  HttpH, WsH, WsSock: Integer;
  CallArgs: TObjectList;
  PortVal, ResultVal: TValue;
  WsCfg: TDictValue;
  WsCfgVal: TValue;
  Ctx: TEngineContext;
  PollVal: TValue;
  E: PHTTPServerEntry;
  WsE: PWSServerEntry;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'gui.start(handle)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App := GuiAppByHandle(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(App) then
  begin
    errMSG.callerror(144, 'gui.start: invalid handle', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  if App.Running then Exit(TValue.CreateBool(True));

  Ctx := GetContextFromEnv(CallEnv);
  if (not Assigned(Ctx)) or (not Assigned(Ctx.EventLoop)) then
  begin
    errMSG.callerror(144, 'gui.start: engine context missing', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;

  if not NetListen('127.0.0.1', App.Port, HttpH) then
  begin
    errMSG.callerror(145, 
      'gui.start: listen 127.0.0.1:' + IntToStr(App.Port) + 
      ' failed — ' + NetLastError,
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App.HttpHandle := AllocHTTPServer;
  E := GetHTTPServer(App.HttpHandle);
  if Assigned(E) then
  begin
    E^.ListenSock := HttpH;
    E^.Port := App.Port;
    E^.Handler := TValue.CreateNative(@Native_GUI_HttpHandler);
    if App.IsTLS then
    begin
      E^.IsTLS := True;
      E^.TLSContext := App.TLSContext;
      if Assigned(E^.TLSContext) then
        TLSServerContext(E^.TLSContext).Retain;
      E^.TLSCert := App.TLSCertPath;
      E^.TLSKey := App.TLSKeyPath;
    end;
  end;

  if not NetListen('127.0.0.1', App.WSPort, WsSock) then
  begin
    if Assigned(E) then E^.StopRequested := True;
    FreeHTTPServer(App.HttpHandle);
    App.HttpHandle := -1;
    errMSG.callerror(145, 
      'gui.start: listen 127.0.0.1:' + IntToStr(App.WSPort) + 
      ' failed — ' + NetLastError,
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  
  WsH := AllocWSServer;
  WsE := GetWSServer(WsH);
  if Assigned(WsE) then
  begin
    WsE^.ListenSock := WsSock;
    WsE^.Port := App.WSPort;
    WsE^.IsTLS := App.IsTLS;
    if App.IsTLS then
    begin
      WsE^.TLSContext := App.TLSContext;
      if Assigned(WsE^.TLSContext) then
        TLSServerContext(WsE^.TLSContext).Retain;
      WsE^.TLSCert := App.TLSCertPath;
      WsE^.TLSKey := App.TLSKeyPath;
    end;
    
    WsCfg := TDictValue.Create;
    try
      WsCfg.SetValue('onMessage', TValue.CreateNative(@Native_GUI_WsHandler));
      if App.IsTLS then
        WsCfg.SetValue('compression', TValue.CreateStr('on'));
      WsCfgVal := TValue.CreateDict(WsCfg);
    except
      WsCfg.Free;
      raise;
    end;
    try
      WSExtractHandlers(WsE, WsCfgVal);
    finally
      WsCfgVal.Free;
    end;
  end;
  App.WSHandle := WsH;

  PortVal := TValue.CreateNum(WsH);
  CallArgs := TObjectList.Create(False);
  try
    CallArgs.Add(PortVal);
    try
      ResultVal := Native_WS_ListenAsync(CallArgs, CallEnv);
      ResultVal.Free;
    finally
      PortVal.Free;
    end;
  finally
    CallArgs.Free;
  end;

  PollVal := TValue.CreateNative(@Native_GUI_Poll);
  try
    App.PollTimerID := Ctx.EventLoop.SetTimer(PollVal, 20, True);
  finally
    PollVal.Free;
  end;

  App.Running := True;
  Result := TValue.CreateBool(True);
end;

function Native_GUI_Run(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Ctx: TEngineContext;
begin
  Ctx := GetContextFromEnv(CallEnv);
  if Assigned(Ctx) and Assigned(Ctx.EventLoop) then
    Ctx.EventLoop.RunLoop(CallEnv);
  Result := TValue.CreateNull;
end;

function Native_GUI_CreateTLS(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Port, WSPort, H: Integer;
  Title, CertPath, KeyPath, SafeCert, SafeKey, HomeDir, Msg: string;
  App: TGuiApp;
  Ctx: TLSServerContext;
begin
  if (Args.Count < 3) or (Args.Count > 5) then
  begin
    errMSG.callerror(140, 
      'gui.createTLS(port, certPath, keyPath, [wsPort], [title])', 
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  if (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) or
     (TValue(Args[2]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 
      'gui.createTLS: port int, cert string, key string', 
      errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Port := Trunc(TValue(Args[0]).NumVal);
  CertPath := TValue(Args[1]).StrVal;
  KeyPath := TValue(Args[2]).StrVal;
  WSPort := Port + 1;
  Title := 'Pascak GUI (TLS)';
  if Args.Count >= 4 then
    if TValue(Args[3]).DataType = dtNumeric then
      WSPort := Trunc(TValue(Args[3]).NumVal);
  if Args.Count >= 5 then
    if TValue(Args[4]).DataType = dtString then
      Title := TValue(Args[4]).StrVal;
  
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
    errMSG.callerror(144, 'gui.createTLS: libssl tidak tersedia',
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  Ctx := TLSServerContext.Create(SafeCert, SafeKey);
  if not Ctx.IsValid then
  begin
    Msg := Ctx.LastError;
    Ctx.Release;
    errMSG.callerror(144, 'gui.createTLS: ' + Msg,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  
  EnsureGuiAppsInit;
  GGuiAppsLock.Acquire;
  try
    Inc(GGuiAppCounter);
    H := GGuiAppCounter;
    App := TGuiApp.Create(H, Port, WSPort, Title);
    App.IsTLS := True;
    App.TLSContext := Pointer(Ctx);
    App.TLSCertPath := SafeCert;
    App.TLSKeyPath := SafeKey;
    GGuiApps.Add(App);
  finally
    GGuiAppsLock.Release;
  end;
  Result := TValue.CreateNum(H);
end;

function Native_GUI_Create(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Port, WSPort, H: Integer;
  Title: string;
  App: TGuiApp;
begin
  if (Args.Count < 1) or (Args.Count > 3) then
  begin
    errMSG.callerror(140, 'gui.create(port, [wsPort], [title])', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  if TValue(Args[0]).DataType <> dtNumeric then
  begin
    errMSG.callerror(138, 'gui.create: port harus numerik', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateNum(-1));
  end;
  Port := Trunc(TValue(Args[0]).NumVal);
  WSPort := Port + 1;
  Title := 'Pascak GUI';
  if Args.Count >= 2 then
    if TValue(Args[1]).DataType = dtNumeric then
      WSPort := Trunc(TValue(Args[1]).NumVal);
  if Args.Count >= 3 then
    if TValue(Args[2]).DataType = dtString then
      Title := TValue(Args[2]).StrVal;
  EnsureGuiAppsInit;
  GGuiAppsLock.Acquire;
  try
    Inc(GGuiAppCounter);
    H := GGuiAppCounter;
    App := TGuiApp.Create(H, Port, WSPort, Title);
    GGuiApps.Add(App);
  finally
    GGuiAppsLock.Release;
  end;
  Result := TValue.CreateNum(H);
end;

function Native_GUI_Serve(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'gui.serve(handle, html)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App := GuiAppByHandle(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(App) then
  begin
    errMSG.callerror(144, 'gui.serve: invalid handle', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App.HTML := TValue(Args[1]).StrVal;

  if (GHotMode or App.HasAssetWatch) and not App.HotReloadInjected then
    InjectHotReloadJS(App);

  Result := TValue.CreateBool(True);
end;

{ v1.11.0: gui.watch(handle, path) — asset hot-reload }
function Native_GUI_Watch(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  Path: string;
  Count: Integer;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'gui.watch(handle, path)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App := GuiAppByHandle(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(App) then
  begin
    errMSG.callerror(144, 'gui.watch: invalid handle', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Path := TValue(Args[1]).StrVal;
  Count := 0;
  if HotWatch_IsDir(Path) then
  begin
    if HotWatch_AddAssetDir(Path) then Inc(Count);
  end
  else
  begin
    HotWatch_AddFile(Path, False);
    Inc(Count);
  end;
  if Count > 0 then
  begin
    EnsureHotWatchThread;
    App.HasAssetWatch := True;
    if not App.HotReloadInjected and (Length(App.HTML) > 0) then
      InjectHotReloadJS(App);
    WriteLn('[hot-reload] gui.watch(', Trunc(TValue(Args[0]).NumVal), ', ', Path, ') added ', Count, ' asset(s)');
    Flush(Output);
  end;
  Result := TValue.CreateBool(Count > 0);
end;

{ v1.11.1: gui.serveDir(handle, path) — static file serving }
function Native_GUI_ServeDir(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  Path: string;
begin
  if (Args.Count <> 2) or (TValue(Args[0]).DataType <> dtNumeric) or
     (TValue(Args[1]).DataType <> dtString) then
  begin
    errMSG.callerror(140, 'gui.serveDir(handle, path)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App := GuiAppByHandle(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(App) then
  begin
    errMSG.callerror(144, 'gui.serveDir: invalid handle', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Path := TValue(Args[1]).StrVal;
  if not HotWatch_IsDir(Path) then
  begin
    errMSG.callerror(140, 'gui.serveDir: path bukan direktori', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  App.StaticRoot := Path;
  App.HasAssetWatch := True;
  HotWatch_AddAssetDir(Path);
  EnsureHotWatchThread;
  if not App.HotReloadInjected and (Length(App.HTML) > 0) then
    InjectHotReloadJS(App);
  WriteLn('[gui] serveDir(', Trunc(TValue(Args[0]).NumVal), ', ', Path, ') static root set');
  Flush(Output);
  Result := TValue.CreateBool(True);
end;

function Native_GUI_Close(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  App: TGuiApp;
  H, i: Integer;
  HttpE: PHTTPServerEntry;
  WsE: PWSServerEntry;
  Ctx: TEngineContext;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    errMSG.callerror(138, 'gui.close(handle)', errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  H := Trunc(TValue(Args[0]).NumVal);
  App := nil;
  EnsureGuiAppsInit;
  GGuiAppsLock.Acquire;
  try
    for i := 0 to GGuiApps.Count - 1 do
      if TGuiApp(GGuiApps[i]).Handle = H then
      begin
        App := TGuiApp(GGuiApps[i]);
        GGuiApps.Delete(i);
        Break;
      end;
  finally
    GGuiAppsLock.Release;
  end;
  if not Assigned(App) then Exit(TValue.CreateBool(False));

  // Cancel poll timer FIRST (before any other cleanup)
  if (App.PollTimerID <> 0) and Assigned(CallEnv) then
  begin
    try
      Ctx := GetContextFromEnv(CallEnv);
      if Assigned(Ctx) and Assigned(Ctx.EventLoop) then
        Ctx.EventLoop.ClearTimer(App.PollTimerID);
    except end;
    App.PollTimerID := 0;
  end;

  if App.HttpHandle >= 0 then
  begin
    HttpE := GetHTTPServer(App.HttpHandle);
    if Assigned(HttpE) then HttpE^.StopRequested := True;
  end;
  if App.WSHandle >= 0 then
  begin
    WsE := GetWSServer(App.WSHandle);
    if Assigned(WsE) then
    begin
      WsE^.StopRequested := True;
      if Assigned(GWSEventLoop) then
        try GWSEventLoop.RemoveServer(App.WSHandle); except end;
    end;
  end;
  if App.HttpHandle >= 0 then
    try FreeHTTPServer(App.HttpHandle); except end;
  if App.WSHandle >= 0 then
  begin
    WsE := GetWSServer(App.WSHandle);
    if Assigned(WsE) then WsE^.Used := False;
  end;

  App.Free;
  Result := TValue.CreateBool(True);
end;

procedure InitGuiPathCNatives(Env: TSymbolTable);
var
  GuiDef: TTypeDefinition;
  GuiInst: TInstanceValue;
begin
  // Lazy init registry (mirror old engine behavior)
  if not Assigned(GGuiAppsLock) then
    GGuiAppsLock := TCriticalSection.Create;
  if not GGuiAppsInitialized then
  begin
    GGuiAppsLock.Acquire;
    try
      if not GGuiAppsInitialized then
      begin
        GGuiApps := TList.Create;
        GGuiAppsInitialized := True;
      end;
    finally
      GGuiAppsLock.Release;
    end;
  end;

  GuiDef := TTypeDefinition.Create('GuiLib', tkClass);
  GuiDef.Methods.Add('create',    TVMFunction.Create);
  GuiDef.Methods.Add('createTLS', TVMFunction.Create);
  GuiDef.Methods.Add('serve',     TVMFunction.Create);
  GuiDef.Methods.Add('bind',      TVMFunction.Create);
  GuiDef.Methods.Add('open',      TVMFunction.Create);
  GuiDef.Methods.Add('start',     TVMFunction.Create);
  GuiDef.Methods.Add('run',       TVMFunction.Create);
  GuiDef.Methods.Add('close',     TVMFunction.Create);
  GuiDef.Methods.Add('watch',     TVMFunction.Create);
  GuiDef.Methods.Add('serveDir',  TVMFunction.Create);

  GuiInst := TInstanceValue.Create(GuiDef);
  GuiInst.Members.DefineVar('create',    TValue.CreateNative(@Native_GUI_Create));
  GuiInst.Members.DefineVar('createTLS', TValue.CreateNative(@Native_GUI_CreateTLS));
  GuiInst.Members.DefineVar('serve',     TValue.CreateNative(@Native_GUI_Serve));
  GuiInst.Members.DefineVar('watch',     TValue.CreateNative(@Native_GUI_Watch));
  GuiInst.Members.DefineVar('serveDir',  TValue.CreateNative(@Native_GUI_ServeDir));
  GuiInst.Members.DefineVar('bind',      TValue.CreateNative(@Native_GUI_Bind));
  GuiInst.Members.DefineVar('open',      TValue.CreateNative(@Native_GUI_Open));
  GuiInst.Members.DefineVar('start',     TValue.CreateNative(@Native_GUI_Start));
  GuiInst.Members.DefineVar('run',       TValue.CreateNative(@Native_GUI_Run));
  GuiInst.Members.DefineVar('close',     TValue.CreateNative(@Native_GUI_Close));

  Env.DefineVar('gui', TValue.CreateObj(GuiInst));
end;

procedure ShutdownGuiPathC;
var
  i: Integer;
begin
  if Assigned(GGuiAppsLock) then
  begin
    GGuiAppsLock.Acquire;
    try
      if Assigned(GGuiApps) then
      begin
        for i := 0 to GGuiApps.Count - 1 do
          if Assigned(GGuiApps[i]) then
            try TGuiApp(GGuiApps[i]).Free; except end;
        GGuiApps.Clear;
        GGuiApps.Free;
        GGuiApps := nil;
      end;
    finally
      GGuiAppsLock.Release;
    end;
    GGuiAppsLock.Free;
    GGuiAppsLock := nil;
  end;
  GGuiAppsInitialized := False;
  if Assigned(GHotWatchThread) then
  begin
    try GHotWatchThread.Terminate; except end;
    try GHotWatchThread.WaitFor; except end;
    try GHotWatchThread.Free; except end;
    GHotWatchThread := nil;
  end;
  SetLength(GHotWatchFiles, 0);
end;

initialization
  pascak_engine.RegisterGuiPathCNatives := @InitGuiPathCNatives;
  pascak_engine.ShutdownGuiPathC := @ShutdownGuiPathC;
  pascak_engine.EnableHotWatchHook := @EnableHotWatch;
finalization
  ShutdownGuiPathC;
end.