// test_ws_server_natives.pas — WS Server Natives (14a-2)
begin
  testBegin("WS Server — Natives");

  // Test 1: ws.serve with config
  var handle := ws.serve(8501, {
    "pingInterval": 15000,
    "maxPayload": 1024
  });
  assertTrue(handle >= 0, "ws.serve returns valid handle");

  // Test 2: ws.stop
  var stopped := ws.stop(handle);
  assertTrue(stopped, "ws.stop returns true");

  // Test 3: ws.listen with stop pre-set — returns 0 immediately
  var count := ws.listen(handle);
  assertEqual(0, count, "ws.listen returns 0 when StopRequested");

  // Test 4: ws.clients on stopped server — empty array
  var clients := ws.clients(handle);
  assertEqual(0, len(clients), "ws.clients empty (no conns)");

  // Test 5: ws.broadcast on stopped server — 0 sent
  var sent := ws.broadcast(handle, "hello");
  assertEqual(0, sent, "ws.broadcast returns 0 (no conns)");

  // Test 6: ws.stop on invalid handle returns false
  var stopped2 := ws.stop(99999);
  assertFalse(stopped2, "ws.stop invalid handle returns false");

  // Test 7: ws.serve invalid port raises
  assertThrows(
    lambda : begin ws.serve(70000, {}); end,
    "ws.serve invalid port raises");

  // Test 8: ws.serve non-dict config raises
  assertThrows(
    lambda : begin ws.serve(8502, "not-a-dict"); end,
    "ws.serve non-dict config raises");

  // Test 9: ws.listenThreads + stop
  var h2 := ws.serve(8503, {});
  assertTrue(h2 >= 0, "second ws.serve returns handle");

  var started := ws.listenThreads(h2);
  assertTrue(started, "ws.listenThreads returns true");

  ws.stop(h2);
  sleep(1200);   // give listener thread time to notice stop

  // Test 10: connect still works (client still in engine)
  assertEqual("native_function", typeOf(ws.connect), "ws.connect still native");

  testEnd();
  sys.exit(testSummary());
end.