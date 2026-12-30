// Measures: recursive call overhead vs iterative loop
// bench_recursion.pas

function recSum(n)
begin
  if n <= 0 then
    return 0;
  return n + recSum(n - 1);
end;

function iterSum(n)
begin
  var s = 0;
  for i := 1 to n do
    s := s + i;
  return s;
end;

begin
  var n = 2000;
  var reps = 100;

  recSum(100);   // warmup
  iterSum(100);

  var t = getTick();
  var acc = 0;
  for r := 0 to reps - 1 do
    acc := acc + recSum(n);
  var tRec = getTick() - t;

  t := getTick();
  acc := 0;
  for r := 0 to reps - 1 do
    acc := acc + iterSum(n);
  var tIter = getTick() - t;

  println("BENCH|name=recursion.vs_iter|N=", n, "|reps=", reps,
          "|rec_ms=", tRec, "|iter_ms=", tIter,
          "|ratio=", tRec / tIter);
end.