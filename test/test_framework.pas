// test_framework.pas — Test framework self-test
begin
  testBegin("Test Framework — Self Test");

  // Test 1: assertTrue pass
  assertTrue(true, "assertTrue: true passes");
  assertTrue(1, "assertTrue: numeric 1 is truthy");
  assertTrue("hello", "assertTrue: non-empty string is truthy");

  // Test 2: assertFalse pass
  assertFalse(false, "assertFalse: false passes");
  assertFalse(0, "assertFalse: numeric 0 is falsy");
  assertFalse("", "assertFalse: empty string is falsy");

  // Test 3: assertEqual pass
  assertEqual(42, 42, "assertEqual: int equal");
  assertEqual("hello", "hello", "assertEqual: string equal");
  assertEqual(true, true, "assertEqual: bool equal");

  // Test 4: assertThrows pass
  assertThrows(lambda : begin throw "test error"; end,
    "assertThrows: function that throws");

  // Test 5: assertThrows fail (should throw but doesn't)
  // Expected to FAIL — will increment FailedTests
  var res := assertThrows(lambda : 42,
    "assertThrows: function that doesn't throw (expected FAIL)");
  // res should be false
  assertEqual(false, res, "assertThrows returns false when no throw");

  // Test 6: summary consistent
  testEnd();
  var fails := testSummary();
  // Expect 1 fail (from Test 5)
  println("Total failed expected: 1, got: ", fails);
  assertEqual(1, fails, "testSummary matches expected fail count");

  sys.exit(0);  // Exit 0 manually — we expect 1 fail
end.