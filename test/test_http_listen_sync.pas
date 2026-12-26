// test_http_listen_sync.pas — HTTP sync listen loop
begin
  testBegin("HTTP Server — Listen Sync");

  // Test 1: serve + stop + sync listen returns 0
  var handle := http.serve(8105, lambda req : {"status": 200, "body": "sync"});
  assertTrue(handle >= 0, "serve returns valid handle");

  // Set stop flag BEFORE listen — loop sees StopRequested immediately
  http.stop(handle);

  // listen (sync): accept loop with 1000ms timeout, sees StopRequested → break → returns 0
  var syncCount := http.listen(handle);
  assertEqual(0, syncCount, "listen returns 0 when StopRequested=true");

  http.closeServer(handle);

  // Test 2: invalid handle → callerror raises
  assertThrows(
    lambda : begin http.listen(99999); end,
    "listen with invalid handle raises exception");

  // Test 3: invalid args count → callerror raises
  assertThrows(
    lambda : begin http.listen(); end,
    "listen with 0 args raises exception");

  // Test 4: double stop is idempotent
  var handle2 := http.serve(8106, lambda req : {"status": 200});
  http.stop(handle2);
  http.stop(handle2);   // second stop — should not crash
  var count2 := http.listen(handle2);
  assertEqual(0, count2, "second stop is idempotent");
  http.closeServer(handle2);

  // Test 5: serve + close without stop → closeServer frees handle
  var handle3 := http.serve(8107, lambda req : {"status": 200});
  assertTrue(handle3 >= 0, "third serve returns valid handle");
  http.closeServer(handle3);   // no stop first — closes socket + frees
  // Now stop on closed handle returns false (GetHTTPServer returns nil)
  var stopped := http.stop(handle3);
  assertFalse(stopped, "stop on closed handle returns false");

  testEnd();
  sys.exit(testSummary());
end.