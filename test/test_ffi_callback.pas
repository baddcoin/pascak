// test_ffi_callback.pas — FFI callback + libffi loader (Step 15a)
begin
  testBegin("FFI Callback — 15a");

  // Test 1: closureAvailable returns bool
  var avail := dll.closureAvailable();
  assertTrue(typeOf(avail) == "boolean", "closureAvailable returns boolean");

  // Test 2: closureInfo returns dict
  var info := dll.closureInfo();
  assertTrue(info.hasKey("available"), "closureInfo has 'available'");
  assertTrue(info.hasKey("status"), "closureInfo has 'status'");
  assertTrue(info.hasKey("libHandle"), "closureInfo has 'libHandle'");

  // Test 3: callbackCount starts at 0
  var c0 := dll.callbackCount();
  assertEqual(0, c0, "callbackCount = 0 initially");

  // Test 4: create a callback
  var cb := dll.callback("i->i", lambda x : x * 2);
  assertTrue(cb != null, "callback returns non-null");
  assertEqual("pointer", typeOf(cb), "callback is pointer");

  // Test 5: count incremented
  var c1 := dll.callbackCount();
  assertEqual(1, c1, "callbackCount = 1 after creating");

  // Test 6: free callback
  var freed := dll.freeCallback(cb);
  assertTrue(freed, "freeCallback returns true");

  // Test 7: count back to 0
  var c2 := dll.callbackCount();
  assertEqual(0, c2, "callbackCount = 0 after free");

  // Test 8: freeCallback on already-freed pointer returns false
  // (cb was freed in Test 6 — reuse the pointer value)
  var freedBad := dll.freeCallback(cb);
  assertFalse(freedBad, "freeCallback on unknown pointer returns false");
  
  // Test 9: create two callbacks
  var cb1 := dll.callback("i->i", lambda x : x + 1);
  var cb2 := dll.callback("ii->i", lambda a, b : a + b);
  assertTrue(cb1 != null and cb2 != null, "two callbacks created");
  assertEqual(2, dll.callbackCount(), "callbackCount = 2");

  // Cleanup
  dll.freeCallback(cb1);
  dll.freeCallback(cb2);
  assertEqual(0, dll.callbackCount(), "all callbacks freed");

  // Print closure info for debugging
  println("=== Closure Info ===");
  println(info);

  testEnd();
  sys.exit(testSummary());
end.