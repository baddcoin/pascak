// test_http_pool.pas — HTTP Pool basic test
begin
  testBegin("HTTP Pool — Basic");

  // Stats awal
  var stats := http.poolStats();
  assertTrue(stats.hasKey("hits"), "poolStats has hits");
  assertTrue(stats.hasKey("misses"), "poolStats has misses");
  assertTrue(stats.hasKey("maxPerHost"), "poolStats has maxPerHost");

  var hits0 := stats["hits"];
  var misses0 := stats["misses"];

  // Config
  http.poolConfig(8, 30000);
  var stats2 := http.poolStats();
  assertEqual(8, stats2["maxPerHost"], "poolConfig sets maxPerHost");
  assertEqual(30000, stats2["idleMs"], "poolConfig sets idleMs");

  // Real HTTP request (pool miss → then pool hit if keep-alive)
  // Gunakan endpoint yang andal — skip ini jika no network
  // var resp := http.get("http://httpbin.org/get");
  // assertTrue(resp["status"] == 200, "http.get works");

  // Clear
  var cleared := http.poolClear();
  assertTrue(cleared, "poolClear returns true");

  testEnd();
  sys.exit(testSummary());
end.