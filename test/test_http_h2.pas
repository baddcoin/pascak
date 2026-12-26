// test_http_h2.pas — HTTP/2 pool natives
begin
  testBegin("HTTP/2 — Pool Natives");

  // Test 1: config
  var r1 := http.get2PoolConfig(4, 15000);
  assertTrue(r1, "get2PoolConfig returns true");

  // Test 2: stats reflect config
  var stats := http.get2PoolStats();
  assertTrue(stats.hasKey("hits"), "stats has hits");
  assertTrue(stats.hasKey("misses"), "stats has misses");
  assertTrue(stats.hasKey("maxPerHost"), "stats has maxPerHost");
  assertTrue(stats.hasKey("idleMs"), "stats has idleMs");
  assertEqual(4, stats["maxPerHost"], "maxPerHost = 4");
  assertEqual(15000, stats["idleMs"], "idleMs = 15000");
  assertEqual(0, stats["hits"], "hits = 0");
  assertEqual(0, stats["misses"], "misses = 0");

  // Test 3: clear
  var r2 := http.get2PoolClear();
  assertTrue(r2, "get2PoolClear returns true");

  // Test 4: invalid config args raise
  assertThrows(
    lambda : begin http.get2PoolConfig(); end,
    "get2PoolConfig with 0 args raises");

  assertThrows(
    lambda : begin http.get2PoolConfig("not-num"); end,
    "get2PoolConfig with non-numeric raises");

  // Test 5: get2 and get2Async exist
  assertEqual("native_function", typeOf(http.get2), "get2 exists");
  assertEqual("native_function", typeOf(http.get2Async), "get2Async exists");

  testEnd();
  sys.exit(testSummary());
end.