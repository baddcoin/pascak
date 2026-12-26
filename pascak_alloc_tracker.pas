unit pascak_alloc_tracker;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, Classes, syncobjs,
  pascak_allocation_types;

type
  TAllocationTracker = class
  private
    FRecords: array of TAllocationRecord;
    FCount: Integer;
    FLock: TCriticalSection;
    
  public
    FEnabled: Boolean;
    
    constructor Create;
    destructor Destroy; override;
    procedure Enable;
    procedure Disable;
    procedure Track(Ptr: Pointer; Size: Int64; const TypeName: string; Line: Integer);
    procedure Untrack(Ptr: Pointer);
    function GetReport: string;
  end;

implementation

constructor TAllocationTracker.Create;
begin
  inherited Create;
  FCount := 0;
  FLock := TCriticalSection.Create;
  FEnabled := False;
end;

destructor TAllocationTracker.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TAllocationTracker.Enable;
begin
  FEnabled := True;
end;

procedure TAllocationTracker.Disable;
begin
  FEnabled := False;
end;

procedure TAllocationTracker.Track(Ptr: Pointer; Size: Int64;
                                    const TypeName: string; Line: Integer);
var
  Idx: Integer;
begin
  if not FEnabled then Exit;
  FLock.Acquire;
  try
    Idx := FCount;
    if Idx >= Length(FRecords) then
      SetLength(FRecords, Idx + 1024);

    FRecords[Idx].Ptr := Ptr;
    FRecords[Idx].Size := Size;
    FRecords[Idx].TypeName := TypeName;
    FRecords[Idx].SourceLine := Line;
    FRecords[Idx].Timestamp := GetTickCount64;
    Inc(FCount);
  finally
    FLock.Release;
  end;
end;

procedure TAllocationTracker.Untrack(Ptr: Pointer);
var
  i, WriteIdx: Integer;
begin
  if not FEnabled then Exit;
  FLock.Acquire;
  try
    WriteIdx := 0;
    for i := 0 to FCount - 1 do
    begin
      if FRecords[i].Ptr <> Ptr then
      begin
        FRecords[WriteIdx] := FRecords[i];
        Inc(WriteIdx);
      end;
    end;
    FCount := WriteIdx;
  finally
    FLock.Release;
  end;
end;

function TAllocationTracker.GetReport: string;
var
  i: Integer;
  TotalBytes: Int64;
  SL: TStringList;
begin
  Result := '';
  TotalBytes := 0;
  SL := TStringList.Create;
  try
    FLock.Acquire;
    try
      for i := 0 to FCount - 1 do
      begin
        TotalBytes := TotalBytes + FRecords[i].Size;
        SL.Add(Format('[%d] %s @ %p (%d bytes) line %d',
          [i, FRecords[i].TypeName, FRecords[i].Ptr,
           FRecords[i].Size, FRecords[i].SourceLine]));
      end;
    finally
      FLock.Release;
    end;

    Result := Format('=== ALLOCATION TRACKER ==='#10 +
      'Live allocations: %d'#10 +
      'Total bytes: %d'#10 +
      '---'#10, [FCount, TotalBytes]);
    Result := Result + SL.Text;
  finally
    SL.Free;
  end;
end;

end.