unit pascak_timing;

{$MODE OBJFPC}{$H+}

interface

procedure TimingInit;
procedure TimingMark(const Name: string);

implementation

uses
  SysUtils;

var
  GTimingEnabled: Boolean = False;
  GTimingT0: QWord = 0;
  GTimingPrev: QWord = 0;

procedure TimingInit;
begin
  GTimingEnabled := GetEnvironmentVariable('PASCAK_TIMING') = '1';
  GTimingT0 := GetTickCount64;
  GTimingPrev := GTimingT0;
end;

procedure TimingMark(const Name: string);
var
  NowTick, Delta, Total: QWord;
begin
  if not GTimingEnabled then Exit;
  NowTick := GetTickCount64;
  Delta := NowTick - GTimingPrev;
  Total := NowTick - GTimingT0;
  WriteLn('  [timing] ', Name, ': ', Delta, 'ms (total ', Total, 'ms)');
  Flush(Output);
  GTimingPrev := NowTick;
end;

end.