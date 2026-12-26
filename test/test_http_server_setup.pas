// test_http_server_setup.pas — HTTP server setup only (no actual listen)
begin
  testBegin("HTTP Server — Setup");

  // Test 1: http.serve returns valid handle
  var handle := http.serve(8099, lambda req : {"status": 200, "body": "ok"});
  assertTrue(handle >= 0, "http.serve returns valid handle");

  // Test 2: http.stop signal flag
  var stopped := http.stop(handle);
  assertTrue(stopped, "http.stop returns true");

  // Test 3: http.closeServer frees handle
  var closed := http.closeServer(handle);
  assertTrue(closed, "http.closeServer returns true");

  // Test 4: closeServer on invalid handle still returns true (idempotent)
  var closed2 := http.closeServer(handle);
  assertTrue(closed2, "closeServer on invalid handle still returns true");

  // Test 5: invalid port — callerror raises, expect exception
  assertThrows(
    lambda : begin http.serve(70000, lambda req : {"status": 200}); end,
    "serve rejects port > 65535 with exception");

  // Test 6: invalid handler — callerror raises
  assertThrows(
    lambda : begin http.serve(8100, "not-a-function"); end,
    "serve rejects non-function handler with exception");

  // Test 7: stop on invalid handle — GetHTTPServer returns nil, no exception
  var stopped2 := http.stop(99999);
  assertFalse(stopped2, "stop on invalid handle returns false");

  testEnd();
  sys.exit(testSummary());
end.