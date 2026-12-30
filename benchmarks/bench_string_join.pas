// Measures: cumulative string concat vs array push + join
// bench_string_join.pas

function concatTrial(N)
begin
  var t = getTick();
  var s = "";
  for i := 0 to N - 1 do
    s := s + "item" + str(i) + ",";
  return getTick() - t;
end;

function joinTrial(N)
begin
  var t = getTick();
  var parts = [];
  for i := 0 to N - 1 do
    parts.push("item" + str(i));
  var s = parts.join(",");
  return getTick() - t;
end;

begin
  var N = 10000;

  concatTrial(500);   // warmup
  joinTrial(500);

  var tConcat = concatTrial(N);
  var tJoin = joinTrial(N);

  println("BENCH|name=string.concat_vs_join|N=", N,
          "|concat_ms=", tConcat, "|join_ms=", tJoin,
          "|ratio=", tConcat / tJoin);
end.