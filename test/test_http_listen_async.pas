// test_http_listen_async.pas — HTTP server listenAsync path
begin
  testBegin("HTTP Server — Listen Async");

  // Test 1: serve + stop + listenAsync quick exit
  var handle := http.serve(8101, lambda req : {"status": 200, "body": "ok"});
  assertTrue(handle >= 0, "serve returns valid handle");

  // Set stop flag BEFORE listenAsync — forces immediate exit
  http.stop(handle);

  // listenAsync: while loop sees StopRequested → break → returns 0
  var asyncCount := http.listenAsync(handle);
  assertEqual(0, asyncCount, "listenAsync returns 0 when StopRequested=true");

  // Cleanup
  http.closeServer(handle);

  // Test 2: invalid handle → callerror raises
  assertThrows(
    lambda : begin http.listenAsync(99999); end,
    "listenAsync with invalid handle raises exception");

  // Test 3: invalid args count → callerror raises
  assertThrows(
    lambda : begin http.listenAsync(123, "extra"); end,
    "listenAsync with 2 args raises exception");

  // Test 4: sync listen still works (still in engine)
  var handle2 := http.serve(8102, lambda req : {"status": 200, "body": "sync"});
  assertTrue(handle2 >= 0, "second serve returns valid handle");

  http.stop(handle2);
  var syncCount := http.listen(handle2);
  assertEqual(0, syncCount, "listen (sync) returns 0 when StopRequested=true");
  http.closeServer(handle2);

  testEnd();
  sys.exit(testSummary());
end.