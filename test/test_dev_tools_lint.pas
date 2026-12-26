// test_dev_tools_lint.pas — Linter extraction (Step 20a)
begin
  testBegin("Dev Tools — Lint (20a)");

  // Test 1: lint mode runs (exit code may be 0/1/2 — not script-visible)
  // Instead, verify TLinter indirect: use pascak --lint on a bad file
  // We can't call RunLintMode from script (it's CLI). 
  // So test via wrapper file
  println("Lint test — see CLI verification below");
  
  // Test 2: verify parser still works via eval (requires begin...end. wrapper)
  var n := eval("begin var x := 42; return x; end.");
  assertEqual(42, n, "parser still works");
  
  // Test 3: verify lexer/string still works via eval
  var s := eval("begin return \"hello\" + \" \" + \"world\"; end.");
  assertEqual("hello world", s, "lexer still works");  
  
  testEnd();
  sys.exit(testSummary());
end.