// test_ffi_struct.pas — Struct + Buffer natives (Step 15c-1)
begin
  testBegin("FFI Struct — 15c-1");

  // ═══════════════════════════════════════════════
  // STRUCT TESTS
  // ═══════════════════════════════════════════════

  // Test 1: structType creates struct type
  var pointType := native.structType("Point", [
    ["x", "i32"],
    ["y", "i32"]
  ]);
  assertTrue(pointType != null, "structType returns non-null");
  assertEqual("pointer", typeOf(pointType), "structType returns pointer");

  // Test 2: newStruct creates struct value
  var pt := native.newStruct(pointType);
  assertTrue(pt != null, "newStruct returns non-null");
  assertEqual("pointer", typeOf(pt), "newStruct returns pointer");

  // Test 3: structSet + structGet
  native.structSet(pt, "x", 42);
  native.structSet(pt, "y", 99);
  assertEqual(42, native.structGet(pt, "x"), "structGet x = 42");
  assertEqual(99, native.structGet(pt, "y"), "structGet y = 99");

  // Test 4: structSize = 8 (2 x i32)
  assertEqual(8, native.structSize(pt), "structSize = 8");

  // Test 5: structTypeName
  assertEqual("Point", native.structTypeName(pt), "structTypeName = Point");

  // Test 6: structFFITypeInfo
  var info := native.structFFITypeInfo(pointType);
  assertTrue(info.hasKey("name"), "info has name");
  assertEqual("Point", info["name"], "info.name = Point");
  assertTrue(info.hasKey("totalSize"), "info has totalSize");
  assertEqual(8, info["totalSize"], "info.totalSize = 8");
  assertTrue(info.hasKey("ffiTypeNonNull"), "info has ffiTypeNonNull");
  assertTrue(info["ffiTypeNonNull"], "ffiTypeNonNull = true");

  // Test 7: structFree + structTypeFree
  var vFreed := native.structFree(pt);
  assertTrue(vFreed, "structFree returns true");
  var tFreed := native.structTypeFree(pointType);
  assertTrue(tFreed, "structTypeFree returns true");

  // Test 8: structType with mixed types (i32, f64, bool)
  var mixedType := native.structType("Mixed", [
    ["flag", "bool"],
    ["value", "i64"],
    ["ratio", "f64"]
  ]);
  var mixed := native.newStruct(mixedType);
  native.structSet(mixed, "flag", true);
  native.structSet(mixed, "value", 1234567890);
  native.structSet(mixed, "ratio", 3.14);
  assertEqual(true, native.structGet(mixed, "flag"), "mixed.flag = true");
  assertEqual(1234567890, native.structGet(mixed, "value"), "mixed.value");
  // Note: f64 precision — use approximate compare
  var ratio := native.structGet(mixed, "ratio");
  assertTrue(ratio > 3.13 and ratio < 3.15, "mixed.ratio ~ 3.14");
  native.structFree(mixed);
  native.structTypeFree(mixedType);

  // ═══════════════════════════════════════════════
  // BUFFER TESTS
  // ═══════════════════════════════════════════════

  // Test 9: fromArray creates buffer
  var buf := native.fromArray([10, 20, 30, 40, 50]);
  assertTrue(buf != null, "fromArray returns non-null");
  assertEqual("pointer", typeOf(buf), "fromArray returns pointer");

  // Test 10: bufferSize
  assertEqual(5, native.bufferSize(buf), "bufferSize = 5");

  // Test 11: bufferToArray
  var arr := native.bufferToArray(buf);
  assertEqual(5, len(arr), "bufferToArray length = 5");
  assertEqual(10, arr[0], "arr[0] = 10");
  assertEqual(50, arr[4], "arr[4] = 50");

  // Test 12: bufferPtr returns pointer
  var ptr := native.bufferPtr(buf);
  assertEqual("pointer", typeOf(ptr), "bufferPtr returns pointer");

  // Test 13: bufferFree
  var bFreed := native.bufferFree(buf);
  assertTrue(bFreed, "bufferFree returns true");

  // Test 14: bufferFree idempotent (second call returns false)
  var bFreed2 := native.bufferFree(buf);
  assertFalse(bFreed2, "bufferFree second call returns false (already freed)");

  // Test 15: invalid struct type raises
  assertThrows(
    lambda : begin
      var invalid := native.newStruct("not-a-pointer");
    end,
    "newStruct with non-pointer raises");

  testEnd();
  sys.exit(testSummary());
end.