// Measures: raw arithmetic + local var access speed
// Metric: ns per iteration
// bench_numeric.pas

function timeTrial(N)
begin
  var t = getTick();
  var sum = 0;
  for i := 0 to N - 1 do
    sum := sum + i;
  return getTick() - t;
end;

function benchSumLoop(N)
begin
  return timeTrial(N);
end;

begin
  // Warmup — prime JIT-lite feedback (hits >= 100)
  for w := 0 to 2 do
    timeTrial(10000);

  // Auto-calibrate to ~200ms per trial
  var N = 500000;
  var t = timeTrial(N);
  var calibrateTries = 0;
  while t < 150 and calibrateTries < 10 do
  begin
    N := N * 2;
    t := timeTrial(N);
    calibrateTries := calibrateTries + 1;
  end;
  while t > 400 and N > 10000 do
  begin
    N := math.div(N,2);
    t := timeTrial(N);
  end;

  // 5 trials — report best/avg/worst
  var best = 999999999;
  var worst = 0;
  var total = 0; 
  for trial := 0 to 4 do
  begin
    t := timeTrial(N);
    if t < best then best := t;
    if t > worst then worst := t;
    total := total + t;
    println(trial,".__",total);
  end;
  
  println("total.__",total);
  var avg = math.div(total,5);

  var ns_per_iter = math.div((best * 1000000),N);

  println("BENCH|name=numeric.sum_loop|N=", N, "|best_ms=", best,
          "|avg_ms=", avg, "|worst_ms=", worst, "|ns_per_iter=", ns_per_iter);

  // Nested loop — nested scoping + condition overhead
  function nestedTrial(N2)
  begin
    var t2 = getTick();
    var acc = 0;
    for i := 0 to N2 do
    begin
      for j := 0 to 100 do
        if (i + j) mod 2 == 0 then
          acc := acc + 1;
    end;
    return getTick() - t2;
  end;

  var N2 = 2000;
  var t2 = nestedTrial(N2);
  if t2 > 500 then N2 := math.div(N2, 2);
  var best2 = 999999999;
  for trial := 0 to 2 do
  begin
    t2 := nestedTrial(N2);
    if t2 < best2 then best2 := t2;
  end;
  println("BENCH|name=numeric.nested_loop|N=", N2, "|best_ms=", best2);
end.