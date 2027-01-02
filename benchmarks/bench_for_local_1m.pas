// 1M pure-local for-loop — isolates Phase 5a optimization
// Reference: ROADMAP_PERFORMANCE.md Phase 5a (v1.11.47, 5.2x speedup)
// Expected: ~383 ms with -O2 build (was 685 ms pre-O2, 3568 ms baseline)
//
// Pure-local = loop inside function, all vars local (idiomatic pattern).
// Global-accumulator loops remain ~2770 ms per roadmap Phase 5b analysis
// (global cannot be optimized without register VM or arena allocator).
function testLoop()
begin
  var t0 := getTick();
  var sum := 0;
  for i := 0 to 999999 do
    sum := sum + i;
  return getTick() - t0;
end;
begin
  testLoop();  // warmup
  var t1 := testLoop();
  var t2 := testLoop();
  var t3 := testLoop();
  var best := t1;
  if t2 < best then best := t2;
  if t3 < best then best := t3;
  println("BENCH|for_local_1m|t1=", t1, "|t2=", t2, "|t3=", t3, "|best_ms=", best);
end.
