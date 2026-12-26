// test_gui_pathc.pas — GUI Path C after extraction
begin
  testBegin("GUI Path C — 17");

  // Test 1: gui object + methods exist
  assertEqual("object", typeOf(gui), "gui object exists");

  var createFn := gui.create;
  assertEqual("native_function", typeOf(createFn), "gui.create native");

  // Test 2: gui.create returns handle
  var h := gui.create(8600, 8601, "Test GUI 17");
  assertTrue(h > 0, "gui.create returns handle");

  // Test 3: gui.serve sets HTML
  gui.serve(h, "<html><body>hello</body></html>");

  // Test 4: gui.bind registers method
  var bound := gui.bind(h, "sayHi", lambda : "hi from script");
  assertTrue(bound, "gui.bind returns true");

  // Test 5: gui.start starts servers
  var started := gui.start(h);
  assertTrue(started, "gui.start returns true");

  // Test 6: wait short time then close
  sleep(300);
  var closed := gui.close(h);
  assertTrue(closed, "gui.close returns true");

  // Test 7: gui.serveDir on invalid path — raises via callerror
  var h2 := gui.create(8602, 8603, "Test ServeDir");
  assertThrows(
    lambda : begin gui.serveDir(h2, "/nonexistent"); end,
    "serveDir rejects nonexistent path");
  gui.close(h2);
  
  // Test 8: gui.watch adds path even if not yet existing (returns True)
  var h3 := gui.create(8604, 8605, "Test Watch");
  var watched := gui.watch(h3, "nonexistent_watch_17.txt");
  assertTrue(watched, "watch adds path even if not yet existing");
  gui.close(h3);

  // Test 9: createTLS with invalid cert
  assertThrows(
    lambda : begin
      gui.createTLS(8606, "/nonexistent/cert.pem", "/nonexistent/key.pem");
    end,
    "createTLS with missing cert raises");

  testEnd();
  sys.exit(testSummary());
end.