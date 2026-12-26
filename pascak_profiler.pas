unit pascak_profiler;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, syncobjs,
  pascak_profiler_types,
  pascak_runtime_globals;   // untuk IOLock

type
  TProfiler = class
  private
    FEntries: TStringList;
    FEntryMap: TStringList;
    FActiveStack: TList;
    FLock: TCriticalSection;
    FEnabled: Boolean;
    FStartTick: QWord;
    FLastDumpTick: QWord;
    FAutoDumpMs: QWord;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Enable;
    procedure Disable;
    procedure Reset;

    procedure EnterFunction(const Name: string);
    procedure ExitFunction;

    function GetReport: string;
    procedure DumpReport(const FileName: string = '');

    property Enabled: Boolean read FEnabled;
  end;

implementation

constructor TProfiler.Create;
begin
  inherited Create;
  FEntries := TStringList.Create;
  FEntries.Sorted := True;
  FEntryMap := TStringList.Create;
  FActiveStack := TList.Create;
  FLock := TCriticalSection.Create;
  FEnabled := False;
  FAutoDumpMs := 0;
end;

destructor TProfiler.Destroy;
var
  i: Integer;
begin
  for i := 0 to FEntries.Count - 1 do
    if Assigned(FEntries.Objects[i]) then FEntries.Objects[i].Free;
  FEntries.Free;
  FEntryMap.Free;
  FActiveStack.Free;
  FLock.Free;
  inherited;
end;

procedure TProfiler.Enable;
begin
  FLock.Acquire;
  try
    FEnabled := True;
    FStartTick := GetTickCount64;
    FLastDumpTick := FStartTick;
  finally
    FLock.Release;
  end;
end;

procedure TProfiler.Disable;
begin
  FLock.Acquire;
  try
    FEnabled := False;
  finally
    FLock.Release;
  end;
end;

procedure TProfiler.Reset;
var
  i: Integer;
begin
  FLock.Acquire;
  try
    for i := 0 to FEntries.Count - 1 do
      if Assigned(FEntries.Objects[i]) then
        FEntries.Objects[i].Free;
    FEntries.Clear;
    FEntryMap.Clear;
    FActiveStack.Clear;
    FStartTick := GetTickCount64;
    FLastDumpTick := FStartTick;
  finally
    FLock.Release;
  end;
end;

procedure TProfiler.EnterFunction(const Name: string);
var
  Entry: TProfilerEntry;
  Idx: Integer;
begin
  FLock.Acquire;
  try
    if not FEnabled then Exit;

    Idx := FEntries.IndexOf(Name);
    if Idx = -1 then
    begin
      Entry := TProfilerEntry.Create;
      Entry.FuncName := Name;
      Entry.CallCount := 0;
      Entry.TotalTicks := 0;
      Entry.SelfTicks := 0;
      Entry.ChildTicks := 0;
      FEntries.AddObject(Name, Entry);
    end
    else
      Entry := TProfilerEntry(FEntries.Objects[Idx]);

    Inc(Entry.CallCount);
    Entry.LastEnterTick := GetTickCount64;
    FActiveStack.Add(Entry);
  finally
    FLock.Release;
  end;
end;

procedure TProfiler.ExitFunction;
var
  Entry, Parent: TProfilerEntry;
  Now_, Delta: QWord;
begin
  FLock.Acquire;
  try
    if not FEnabled then Exit;
    if FActiveStack.Count = 0 then Exit;

    Entry := TProfilerEntry(FActiveStack.Last);
    FActiveStack.Delete(FActiveStack.Count - 1);

    Now_ := GetTickCount64;
    Delta := Now_ - Entry.LastEnterTick;
    Entry.SelfTicks := Entry.SelfTicks + Delta;
    Entry.TotalTicks := Entry.TotalTicks + Delta;

    if FActiveStack.Count > 0 then
    begin
      Parent := TProfilerEntry(FActiveStack.Last);
      Parent.ChildTicks := Parent.ChildTicks + Delta;
    end;
  finally
    FLock.Release;
  end;
end;

function TProfiler.GetReport: string;
var
  i: Integer;
  Entry: TProfilerEntry;
  SelfPercent: Double;
  TotalTickSum: QWord;
  SL: TStringList;
begin
  Result := '';
  if not FEnabled then Exit('Profiler tidak aktif');

  FLock.Acquire;
  try
    TotalTickSum := GetTickCount64 - FStartTick;
    if TotalTickSum = 0 then TotalTickSum := 1;

    SL := TStringList.Create;
    try
      for i := 0 to FEntries.Count - 1 do
      begin
        Entry := TProfilerEntry(FEntries.Objects[i]);
        if Assigned(Entry) then
          SL.AddObject(Format('%020d', [Entry.SelfTicks]), Entry);
      end;
      SL.Sort;

      Result := '=== PROFILER REPORT ===' + #10;
      Result := Result + Format('Total runtime: %d ms' + #10, [TotalTickSum]);
      Result := Result + Format('%-40s %10s %10s %10s' + #10,
        ['Function', 'Calls', 'Self (ms)', 'Total (ms)']);
      Result := Result + StringOfChar('-', 72) + #10;

      for i := SL.Count - 1 downto 0 do
      begin
        Entry := TProfilerEntry(SL.Objects[i]);
        SelfPercent := 100.0 * Entry.SelfTicks / TotalTickSum;
        Result := Result + Format('%-40s %10d %10d %10d (%.1f%%)' + #10,
          [Entry.FuncName, Entry.CallCount, Entry.SelfTicks,
           Entry.TotalTicks, SelfPercent]);
      end;
    finally
      SL.Free;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TProfiler.DumpReport(const FileName: string);
var
  Report: string;
  SL: TStringList;
begin
  Report := GetReport;
  IOLock.Acquire;
  try
    if FileName = '' then
      WriteLn(Report)
    else
    begin
      SL := TStringList.Create;
      try
        SL.Text := Report;
        SL.SaveToFile(FileName);
      finally
        SL.Free;
      end;
    end;
  finally
    IOLock.Release;
  end;
end;

end.