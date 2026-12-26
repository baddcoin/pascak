unit pascak_worker_queue;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, syncobjs, fpjson, jsonparser,
  pascak_engine_constants,
  pascak_error_handler;

type
  TWorkerMessageQueue = class
  private
    FMessages: TStringList;
    FLock: TCriticalSection;
    FEvent: PRTLEvent;
    FReadIndex: Integer;
    function StrictlySerializeJSON(const RawData: string): string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure PushMessage(const MsgJSON: string);
    function PopMessage(out MsgJSON: string): Boolean;
    procedure WaitForMessage(TimeoutMs: Integer);
  end;

implementation

constructor TWorkerMessageQueue.Create;
begin
  FMessages := TStringList.Create;
  FLock := TCriticalSection.Create;
  FEvent := RTLEventCreate;
  FReadIndex := 0;
end;

destructor TWorkerMessageQueue.Destroy;
begin
  FLock.Free;
  FMessages.Free;
  RTLEventDestroy(FEvent);
  inherited;
end;

function TWorkerMessageQueue.StrictlySerializeJSON(const RawData: string): string;
var
  Parser: TJSONParser;
  JData: TJSONData;
begin
  try
    Parser := TJSONParser.Create(RawData, []);
    try
      JData := nil;
      try
        JData := Parser.Parse;
        if Assigned(JData) then
          Result := JData.AsJSON
        else
          Result := '{}';
      finally
        if Assigned(JData) then JData.Free;
      end;
    finally
      Parser.Free;
    end;
  except
    on E: Exception do
    begin
      Result := '{"_worker_sys_error": "Strict Serialization Failed", "details": "' +
                StringReplace(E.Message, '"', '\"', [rfReplaceAll]) + '"}';
    end;
  end;
end;

procedure TWorkerMessageQueue.PushMessage(const MsgJSON: string);
var
  SafeJSON: string;
begin
  SafeJSON := StrictlySerializeJSON(MsgJSON);
  FLock.Acquire;
  try
    if FMessages.Count >= antrianMSG then
      raise EScriptRuntimeError.Create(
        'Worker Flood Protection: Antrean pesan melampaui batas (10.000). Host terlalu sibuk!');
    FMessages.Add(SafeJSON);
  finally
    FLock.Release;
  end;
  RTLEventSetEvent(FEvent);
end;

function TWorkerMessageQueue.PopMessage(out MsgJSON: string): Boolean;
var
  i, ShiftCount: Integer;
begin
  Result := False;
  FLock.Acquire;
  try
    if FReadIndex < FMessages.Count then
    begin
      MsgJSON := FMessages[FReadIndex];
      FMessages[FReadIndex] := '';
      Inc(FReadIndex);
      Result := True;

      if FReadIndex >= FMessages.Count then
      begin
        FMessages.Clear;
        FReadIndex := 0;
        RTLEventResetEvent(FEvent);
      end
      else if (FReadIndex >= 1024) and (FReadIndex > (FMessages.Count div 2)) then
      begin
        ShiftCount := FMessages.Count - FReadIndex;
        for i := 0 to ShiftCount - 1 do
          FMessages[i] := FMessages[FReadIndex + i];
        while FMessages.Count > ShiftCount do
          FMessages.Delete(FMessages.Count - 1);
        FReadIndex := 0;
      end;
    end
    else
    begin
      if FMessages.Count > 0 then FMessages.Clear;
      FReadIndex := 0;
      RTLEventResetEvent(FEvent);
    end;
  finally
    FLock.Release;
  end;
end;

procedure TWorkerMessageQueue.WaitForMessage(TimeoutMs: Integer);
begin
  RTLEventWaitFor(FEvent, TimeoutMs);
end;

end.