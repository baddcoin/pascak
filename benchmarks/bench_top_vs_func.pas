// Measures: same arithmetic loop at top-level vs inside function
// bench_top_vs_func.pas

function funcLoop(N)
begin
  var t = getTick();
  var s = 0;
  for i := 0 to N - 1 do
    s := s + i;
  return getTick() - t;
end;

begin
  var N = 100000;

  funcLoop(10000);   // warmup

  var tFunc = funcLoop(N);

  var t = getTick();
  var s = 0;
  for i := 0 to N - 1 do
    s := s + i;
  var tTop = getTick() - t;

  println("BENCH|name=vm.top_vs_func|N=", N,
          "|func_ms=", tFunc, "|top_ms=", tTop,
          "|ratio=", tTop / tFunc);
end.