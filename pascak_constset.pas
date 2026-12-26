unit pascak_constset;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes;

type
  TConstSet = class
  private
    FList: TStringList;
    FUseBinary: Boolean;
    procedure PromoteToSorted;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const S: string);
    function Contains(const S: string): Boolean; inline;
    procedure Clear;
    function Count: Integer; inline;
  end;

implementation

constructor TConstSet.Create;
begin
  FList := TStringList.Create;
  FList.Sorted := False;   // Mulai linear
  FUseBinary := False;
end;

destructor TConstSet.Destroy;
begin
  FList.Free;
  inherited;
end;

procedure TConstSet.PromoteToSorted;
begin
  if FUseBinary then Exit;
  FList.Sorted := True;
  FList.Duplicates := dupIgnore;
  FUseBinary := True;
end;

procedure TConstSet.Add(const S: string);
begin
  if FUseBinary then
  begin
    FList.Add(S);   // Otomatis sorted + dup ignore
  end
  else
  begin
    FList.Add(S);
    // Promote ketika sudah > 16 elemen — binary search jadi lebih cepat
    if FList.Count > 16 then
      PromoteToSorted;
  end;
end;

function TConstSet.Contains(const S: string): Boolean;
var
  Idx: Integer;
begin
  if FUseBinary then
    Result := FList.Find(S, Idx)
  else
    Result := FList.IndexOf(S) <> -1;
end;

procedure TConstSet.Clear;
begin
  FList.Clear;
end;

function TConstSet.Count: Integer;
begin
  Result := FList.Count;
end;


end.
