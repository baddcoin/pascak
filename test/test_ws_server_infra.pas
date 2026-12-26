// test_ws_server_infra.pas — WS server infra after 14a-1 (types only)
begin
  testBegin("WS Server — Infra");

  // Test 1: ws object exists
  assertTrue(typeOf(ws) == "object", "ws object exists");

  // Test 2: ws.serve exists
  assertEqual("native_function", typeOf(ws.serve), "ws.serve native");

  // Test 3: ws.connect exists
  assertEqual("native_function", typeOf(ws.connect), "ws.connect native");

  // Test 4: ws.stop exists
  assertEqual("native_function", typeOf(ws.stop), "ws.stop native");

  // Test 5: ws.clients exists
  assertEqual("native_function", typeOf(ws.clients), "ws.clients native");

  // Test 6: ws.broadcast exists
  assertEqual("native_function", typeOf(ws.broadcast), "ws.broadcast native");

  // Test 7: ws.listenAsync exists
  assertEqual("native_function", typeOf(ws.listenAsync), "ws.listenAsync native");

  testEnd();
  sys.exit(testSummary());
end.