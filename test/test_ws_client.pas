// test_ws_client.pas — WS Client (14b)
begin
  testBegin("WS Client — 14b");

  // Test 1: ws.connect returns handle
  var h := ws.connect("ws://127.0.0.1:9988/test");
  assertTrue(typeOf(h) == "dictionary", "ws.connect returns dict");
  assertTrue(h.hasKey("id"), "handle has id");
  assertTrue(h.hasKey("__ws_id"), "handle has __ws_id");
  assertTrue(h.hasKey("url"), "handle has url");
  assertEqual("ws://127.0.0.1:9988/test", h["url"], "url preserved");

  // Test 2: id has wscl- prefix
  var id := h["id"];
  assertTrue(id.startsWith("wscl-"), "id has wscl- prefix");

  // Test 3: handle methods (dispatch)
  var st := h.state();
  assertTrue(st == "connecting" or st == "closed", "state is connecting/closed");

  // Test 4: close sets state
  var closed := h.close(1000);
  assertTrue(closed, "close returns true");

  // Test 5: sleep to let worker see close
  sleep(500);

  // Test 6: invalid URL raises
  assertThrows(
    lambda : begin ws.connect("not-a-url"); end,
    "ws.connect invalid URL raises");

  // Test 7: no args raises
  assertThrows(
    lambda : begin ws.connect(); end,
    "ws.connect 0 args raises");

  // Test 8: non-string url raises
  assertThrows(
    lambda : begin ws.connect(123); end,
    "ws.connect numeric URL raises");

  testEnd();
  sys.exit(testSummary());
end.