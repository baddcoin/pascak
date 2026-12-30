// Measures: modulo + branch overhead vs simple add
// bench_mod_branch.pas

function modTrial(N)
begin
  var t = getTick();
  var acc = 0;
  for i := 0 to N - 1 do
    if (i mod 2) == 0 then
      acc := acc + 1;
  return getTick() - t;
end;

function addTrial(N)
begin
  var t = getTick();
  var acc = 0;
  for i := 0 to N - 1 do
    acc := acc + 1;
  return getTick() - t;
end;

begin
  var N = 200000;

  modTrial(10000);   // warmup
  addTrial(10000);

  var tMod = modTrial(N);
  var tAdd = addTrial(N);

  println("BENCH|name=numeric.mod_branch|N=", N,
          "|mod_ms=", tMod, "|add_ms=", tAdd,
          "|ns_mod=", (tMod * 1000000) / N,
          "|ns_add=", (tAdd * 1000000) / N,
          "|ratio=", tMod / tAdd);
end.