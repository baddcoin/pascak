// test_signal.pas — B.2 Signal Handling
begin
  testBegin("B.2 — Signal Handling");

  // Test 1: signal.on + signal.raise → callback fires
  var state := {"intCount": 0};
  signal.on("SIGINT", lambda : begin
    state["intCount"] := state["intCount"] + 1;
  end);

  signal.raise("SIGINT");
  sleep(300);   // wait for signal handler + event loop tick

  assertEqual(1, state["intCount"], "SIGINT callback fired once");

  // Test 2: signal.off clears callbacks
  signal.off("SIGINT");
  signal.raise("SIGINT");
  sleep(300);
  assertEqual(1, state["intCount"], "no additional fire after signal.off");

  // Test 3: multiple callbacks for same signal
  var state2 := {"count1": 0, "count2": 0};
  signal.on("SIGINT", lambda : begin state2["count1"] := state2["count1"] + 1; end);
  signal.on("SIGINT", lambda : begin state2["count2"] := state2["count2"] + 1; end);

  signal.raise("SIGINT");
  sleep(300);
  assertEqual(1, state2["count1"], "first callback fired");
  assertEqual(1, state2["count2"], "second callback fired");

  // Test 4: onShutdown registration (cannot test fire — only register)
  var shutdownRegistered := onShutdown(lambda : begin
    println("[test] shutdown hook fired");
  end);
  assertTrue(shutdownRegistered, "onShutdown returns true");

  // Test 5: signal.off for SIGTERM (no callback registered yet)
  signal.off("SIGTERM");
  var state3 := {"termCount": 0};
  signal.on("SIGTERM", lambda : begin state3["termCount"] := state3["termCount"] + 1; end);
  signal.raise("SIGTERM");
  sleep(300);
  assertEqual(1, state3["termCount"], "SIGTERM callback fired");

  // Test 6: signal.off invalid name returns false
  var offResult := signal.off("SIGKILL");   // not supported
  assertFalse(offResult, "signal.off unknown returns false");

  testEnd();
  sys.exit(testSummary());
end.