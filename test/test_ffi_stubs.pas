// test_ffi_stubs.pas — FFI stub lookup (Step 15b)
begin
  testBegin("FFI Stubs — 15b");

  // Verify libffi available
  assertTrue(dll.closureAvailable(), "libffi available");

  // Load libc (Android standard)
  var lib := dll.load("/system/lib64/libc.so");
  assertTrue(lib != null, "libc loaded");
  assertTrue(lib.isValid(), "libc handle valid");

  // --- Test 1: 's->i' stub (string → int) via strlen ---
  var strlenFn := lib.func("strlen", "s->i");
  assertTrue(strlenFn != null, "strlen wrapper created");
  assertEqual(11, strlenFn("hello world"), "strlen('hello world') = 11");
  assertEqual(0, strlenFn(""), "strlen('') = 0");

  // --- Test 2: '->i' stub (no args) via getpid ---
  var getpidFn := lib.func("getpid", "->i");
  assertTrue(getpidFn != null, "getpid wrapper created");
  var pid := getpidFn();
  assertTrue(pid > 0, "getpid returns positive PID");

  // --- Test 3: '->v' stub (no args, no return) — verify stub exists via lookup ---
  // (No safe function to call; skip call test)

  // --- Test 4: unknown signature raises on CALL (not on func creation) ---
  var weirdFn := lib.func("strlen", "ffffff->i");   // 6 floats — no stub
  assertTrue(weirdFn != null, "weird sig wrapper created (ParseFFISignature succeeds)");
  assertThrows(
    lambda : begin
      var r := weirdFn(1.0, 2.0, 3.0, 4.0, 5.0, 6.0);
    end,
    "unknown signature raises at call time");

  // Cleanup
  lib.close();

  testEnd();
  sys.exit(testSummary());
end.