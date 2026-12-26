unit pascak_native_types;

{$MODE OBJFPC}{$H+}

interface

type
  TNativeValueKind = (nvkNull, nvkNumber, nvkString, nvkBoolean);

  TNativeValue = record
    Kind: TNativeValueKind;
    Num: Double;
    Str: string;
    Bool: Boolean;
  end;

  TNativeValueArray = array of TNativeValue;

  TPascakNativeFunc = function(const Args: TNativeValueArray): TNativeValue;

function NVNull: TNativeValue;
function NVNum(V: Double): TNativeValue;
function NVStr(const S: string): TNativeValue;
function NVBool(B: Boolean): TNativeValue;

implementation

function NVNull: TNativeValue;
begin
  Result.Kind := nvkNull;
  Result.Num := 0;
  Result.Str := '';
  Result.Bool := False;
end;

function NVNum(V: Double): TNativeValue;
begin
  Result.Kind := nvkNumber;
  Result.Num := V;
  Result.Str := '';
  Result.Bool := False;
end;

function NVStr(const S: string): TNativeValue;
begin
  Result.Kind := nvkString;
  Result.Num := 0;
  Result.Str := S;
  Result.Bool := False;
end;

function NVBool(B: Boolean): TNativeValue;
begin
  Result.Kind := nvkBoolean;
  Result.Num := 0;
  Result.Str := '';
  Result.Bool := B;
end;

end.
