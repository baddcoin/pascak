// test_ws_dispatch.pas — WS Dispatch (14c)
begin
  testBegin("WS Dispatch — 14c");

  // Test 1: client dispatch — state/id/protocol/attempts
  var h := ws.connect("ws://127.0.0.1:9986/test");
  assertTrue(h.hasKey("__ws_id"), "handle has __ws_id");

  var st := h.state();
  assertTrue(st == "connecting" or st == "closed", "state dispatch works");

  var id := h.id();
  assertEqual(h["id"], id, "id() matches handle id");

  var proto := h.protocol();
  assertEqual("", proto, "protocol empty (not connected)");

  var attempts := h.attempts();
  assertEqual(0, attempts, "attempts = 0");

  var isOpen := h.isOpen();
  assertFalse(isOpen, "isOpen false (not connected)");

  // Test 2: close via dispatch
  var closed := h.close(1000);
  assertTrue(closed, "close returns true");

  sleep(400);

  // Test 3: after close, state = closed or closing
  var st2 := h.state();
  assertTrue(st2 == "closed" or st2 == "closing" or st2 == false,
    "state after close (closing/closed or handle dead after worker exit)");
  
  // Test 4: server-side dispatch — serve + broadcast (uses WSSendTextFrame on server)
  var srv := ws.serve(8523, {});
  assertTrue(srv >= 0, "ws.serve returns handle");

  // broadcast on empty server — 0 clients, no crash
  var sent := ws.broadcast(srv, "test");
  assertEqual(0, sent, "broadcast 0 clients");

  ws.stop(srv);

  testEnd();
  sys.exit(testSummary());
end.