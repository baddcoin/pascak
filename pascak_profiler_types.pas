unit pascak_profiler_types;

{$MODE OBJFPC}{$H+}

interface

type
  TProfilerEntry = class
  public
    FuncName: string;
    CallCount: Int64;
    TotalTicks: QWord;      // inclusive (with children)
    SelfTicks: QWord;       // exclusive (without children)
    LastEnterTick: QWord;   // for measuring
    ChildTicks: QWord;      // accumulated time in children
  end;

implementation

end.
