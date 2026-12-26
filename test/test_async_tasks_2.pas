// test_async_tasks.pas — Async FS (Step 19)
begin
  testBegin("Async Tasks — 19");

  // Test 1: fs.writeAsync creates file
  var writeId := fs.writeAsync("/tmp/_test_async_19.txt", "hello async world");
  assertTrue(writeId > 0, "writeAsync returns task ID");

  // Test 2: wait for write to complete
  var writeRes := fs.waitAsync(writeId, 5000);
  assertTrue(writeRes != null, "waitAsync returns result");
  assertTrue(writeRes["ok"], "write succeeded");
  assertEqual(17, writeRes["bytesWritten"], "bytesWritten = 17");

  // Test 3: read async
  var readId := fs.readAsync("/tmp/_test_async_19.txt");
  assertTrue(readId > 0, "readAsync returns task ID");

  var readRes := fs.waitAsync(readId, 5000);
  assertTrue(readRes != null, "read result present");
  assertTrue(readRes["ok"], "read succeeded");
  assertEqual("hello async world", readRes["data"], "read data matches");

  // Test 4: append async
  var appendId := fs.appendAsync("/tmp/_test_async_19.txt", " APPENDED");
  var appendRes := fs.waitAsync(appendId, 5000);
  assertTrue(appendRes["ok"], "append succeeded");

  // Test 5: verify append via read
  var readId2 := fs.readAsync("/tmp/_test_async_19.txt");
  var readRes2 := fs.waitAsync(readId2, 5000);
  assertEqual("hello async world APPENDED", readRes2["data"], "appended data");

  // Test 6: fs.pollAsync — non-blocking check
  var pollId := fs.readAsync("/tmp/_test_async_19.txt");
  sleep(300);   // give time to complete
  var pollRes := fs.pollAsync(pollId);
  assertTrue(pollRes != null, "pollAsync returns completed task");
  assertTrue(pollRes["ok"], "poll shows success");

  // Test 7: fs.cancelAsync — cancel a task (best-effort)
  var cancelId := fs.writeAsync("/tmp/_test_async_19_cancel.txt", "cancelled");
  var cancelled := fs.cancelAsync(cancelId);
  // May or may not succeed (race with execution) — just check call works
  assertTrue(typeOf(cancelled) == "boolean", "cancelAsync returns boolean");

  // Test 8: fs.freeAsync
  var freeId := fs.writeAsync("/tmp/_test_async_19_free.txt", "free test");
  sleep(200);
  var freed := fs.freeAsync(freeId);
  assertTrue(freed, "freeAsync returns true");

  // Test 9: read nonexistent file — returns error
  var readBad := fs.readAsync("/tmp/_nonexistent_async_19.txt");
  var readBadRes := fs.waitAsync(readBad, 5000);
  assertFalse(readBadRes["ok"], "read nonexistent fails gracefully");

  // Test 10: verify async without callback still works
  var noCbId := fs.writeAsync("/tmp/_test_async_19_nocb.txt", "nocb");
  var noCbRes := fs.waitAsync(noCbId, 5000);
  assertTrue(noCbRes["ok"], "no-callback task completes");

  testEnd();
  sys.exit(testSummary());
end.