// test_cotask.pas — Cooperative Scheduler (Step 18)
begin
  testBegin("CoTask — 18");

  // Test 1: coSpawn simple task
  var tid1 := coSpawn(lambda : 42);
  assertTrue(tid1 >= 0, "coSpawn returns task ID");

  // Test 2: coWait for result
  var res1 := coWait(tid1, 5000);
  assertEqual(42, res1, "coWait gets result 42");

  // Test 3: coSpawn with priority
  var tid2 := coSpawn(lambda : "high", 10);
  var res2 := coWait(tid2, 5000);
  assertEqual("high", res2, "priority task returns 'high'");

  // Test 4: coStatus — unknown task
  var st := coStatus(99999);
  assertEqual("unknown", st, "unknown task ID");

  // Test 5: coCount — before/after
  var c0 := coCount();
  assertTrue(c0 >= 0, "coCount returns >= 0");

  // Test 6: coThen callback
  var fired := {"v": 0};
  var tid3 := coSpawn(lambda : 100);
  var attached := coThen(tid3, lambda : begin
    fired["v"] := fired["v"] + 1;
  end);
  assertTrue(attached, "coThen attached");
  sleep(300);
  assertEqual(1, fired["v"], "coThen callback fired");

  // Test 7: coCancel unknown task
  var cancelled := coCancel(99999);
  assertFalse(cancelled, "coCancel unknown returns false");

  // Test 8: coJoin empty
  var joined := coJoin([]);
  assertEqual(0, len(joined), "coJoin empty returns empty array");

  // Test 9: coJoin 2 tasks
  var tid4 := coSpawn(lambda : 11);
  var tid5 := coSpawn(lambda : 22);
  var joinRes := coJoin([tid4, tid5], 5000);
  assertEqual(2, len(joinRes), "coJoin returns 2 results");
  assertEqual(11, joinRes[0], "join result[0] = 11");
  assertEqual(22, joinRes[1], "join result[1] = 22");

  // Test 10: coResult after done
  var tid6 := coSpawn(lambda : 77);
  sleep(200);
  var r6 := coResult(tid6);
  assertEqual(77, r6, "coResult returns 77");

  testEnd();
  sys.exit(testSummary());
end.