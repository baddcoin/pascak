// test_health.pas — A.7 Health Checks
begin
  testBegin("A.7 — Health Checks");

  // Test 1: register + list
  health.register("db",    lambda : true);
  health.register("cache", lambda : true);
  health.register("disk",  lambda : true);

  var names := health.list();
  assertTrue(len(names) >= 3, "list has >=3 checks");

  // Test 2: check all healthy
  var result := health.check();
  assertTrue(result.hasKey("status"), "result has status");
  assertEqual("ok", result["status"], "all healthy -> status=ok");

  var checks := result["checks"];
  assertTrue(checks.hasKey("db"), "checks contains db");
  assertTrue(checks.hasKey("cache"), "checks contains cache");

  var dbCheck := checks["db"];
  assertEqual(true, dbCheck["ok"], "db check ok=true");
  assertTrue(dbCheck.hasKey("ms"), "check has ms");

  // Test 3: unregister
  var removed := health.unregister("disk");
  assertTrue(removed, "unregister returns true");

  var names2 := health.list();
  assertEqual(2, len(names2), "list has 2 after unregister");

  // Test 4: failing check
  health.register("bad", lambda : false);
  var r2 := health.check();
  assertEqual("degraded", r2["status"], "one fail -> degraded");

  // Test 5: dict return with meta
  health.register("api", lambda : { "ok": true, "latency": 42 });
  var r3 := health.check();
  var apiCheck := r3["checks"]["api"];
  assertEqual(true, apiCheck["ok"], "api check ok");
  assertEqual(42, apiCheck["latency"], "api check meta preserved");

  // Test 6: check that throws exception
  health.register("crash", lambda : begin throw "simulated error"; end);
  var r4 := health.check();
  var crashCheck := r4["checks"]["crash"];
  assertEqual(false, crashCheck["ok"], "crash check ok=false");
  assertTrue(crashCheck.hasKey("error"), "crash check has error");

  // Test 7: empty checks after unregister all
  health.unregister("api");
  health.unregister("db");
  health.unregister("cache");
  health.unregister("bad");
  health.unregister("crash");

  var r5 := health.check();
  assertEqual("ok", r5["status"], "empty checks -> ok");

  testEnd();
  sys.exit(testSummary());
end.