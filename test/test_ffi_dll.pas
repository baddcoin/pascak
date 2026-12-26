// test_ffi_dll.pas — FFI DLL loader + dispatch (Step 15c-2)
begin
  testBegin("FFI DLL — 15c-2");

  // ───────────────────────────────────────────────
  // DLL LOADER TESTS
  // ───────────────────────────────────────────────

  // Test 1: load libc
  var lib := dll.load("/system/lib64/libc.so");
  assertTrue(lib != null, "libc loaded");
  assertTrue(lib.isValid(), "libc valid");

  // Test 2: path preserved
  var libPath := lib.path();
  assertTrue(len(libPath) > 0, "libc path non-empty");

  // Test 3: symbol lookup
  var symPtr := lib.symbol("strlen");
  assertTrue(symPtr != null, "strlen symbol resolved");
  assertEqual("pointer", typeOf(symPtr), "symbol is pointer");

  // Test 4: func wrapper 's->i'
  var strlenFn := lib.func("strlen", "s->i");
  assertTrue(strlenFn != null, "strlen wrapper created");
  assertEqual(11, strlenFn("hello world"), "strlen('hello world') = 11");
  assertEqual(0, strlenFn(""), "strlen('') = 0");

  // Test 5: close libc
  var closed := lib.close();
  assertTrue(closed, "libc closed");

  // Test 6: isValid after close
  assertFalse(lib.isValid(), "isValid false after close");

  // ───────────────────────────────────────────────
  // DEDUP TEST — load same library twice
  // ───────────────────────────────────────────────

  var lib1 := dll.load("/system/lib64/libc.so");
  var lib2 := dll.load("/system/lib64/libc.so");
  assertTrue(lib1.isValid(), "lib1 valid");
  assertTrue(lib2.isValid(), "lib2 valid");

  lib1.close();
  // lib2 still valid due to refcount
  assertTrue(lib2.isValid(), "lib2 still valid after lib1 close");
  lib2.close();

  // ───────────────────────────────────────────────
  // DISPATCH TESTS — CallFFIWrapped via TVM.Run opcCall
  // ───────────────────────────────────────────────

  var libc := dll.load("/system/lib64/libc.so");
  var strlenFn2 := libc.func("strlen", "s->i");
  var len1 := strlenFn2("hello");
  assertEqual(5, len1, "strlen('hello') = 5");

  var getpid := libc.func("getpid", "->i");
  var pid := getpid();
  assertTrue(pid > 0, "getpid > 0");

  // ───────────────────────────────────────────────
  // STRUCT CALL TESTS — CallFFIStruct
  // ───────────────────────────────────────────────

  // Load libm for fmod or another struct-arg function... 
  // For test, use libc's `div` which takes a struct `div_t`? 
  // Actually `div` returns div_t (struct) — complex setup.
  // Skip struct tests for now — covered by 15c-1 struct API tests.

  libc.close();

  // ───────────────────────────────────────────────
  // ERROR HANDLING TESTS
  // ───────────────────────────────────────────────

  // Test 10: invalid path raises
  assertThrows(
    lambda : begin dll.load("/nonexistent/libxyz.so"); end,
    "dll.load invalid path raises");

  // Test 11: invalid symbol — returns null
  var lib3 := dll.load("/system/lib64/libc.so");
  var badSym := lib3.symbol("_nonexistent_symbol_xyz_");
  assertTrue(badSym == nil, "bad symbol returns nil");
  lib3.close();

  // Test 12: unknown signature raises at call time
  var lib4 := dll.load("/system/lib64/libc.so");
  var weirdFn := lib4.func("strlen", "ffffff->i");
  assertTrue(weirdFn != null, "weird sig wrapper created");
  assertThrows(
    lambda : begin
      var r := weirdFn(1.0, 2.0, 3.0, 4.0, 5.0, 6.0);
    end,
    "unknown signature raises at call");
  lib4.close();

  testEnd();
  sys.exit(testSummary());
end.