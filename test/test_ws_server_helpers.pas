// test_ws_server_helpers.pas — verify ws_server is self-contained
begin
  testBegin("WS Server — Helpers 14a-3");

  // Re-verify server natives still work after helpers moved
  var h := ws.serve(8511, {"pingInterval": 20000, "maxPayload": 512});
  assertTrue(h >= 0, "ws.serve still works");

  ws.stop(h);
  var c := ws.listen(h);
  assertEqual(0, c, "ws.listen returns 0 (stops immediately)");

  var cl := ws.clients(h);
  assertEqual(0, len(cl), "ws.clients empty");

  var b := ws.broadcast(h, "test");
  assertEqual(0, b, "ws.broadcast 0 sent (no conns)");

  // Verify TWSConnection construction path via listenThreads
  var h2 := ws.serve(8512, {});
  assertTrue(h2 >= 0, "second serve works");
  var started := ws.listenThreads(h2);
  assertTrue(started, "listenThreads returns true");
  ws.stop(h2);
  sleep(1200);

  testEnd();
  sys.exit(testSummary());
end.