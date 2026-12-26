begin
  // len
  println("len('hello')     = ", len("hello"));          // 5
  println("len('')          = ", len(""));                // 0
  println("len([1,2,3])     = ", len([1,2,3]));           // 3
  
  // str
  println("str(42)          = ", str(42));                // 42
  println("str(true)        = ", str(true));              // true
  
  // copy
  println("copy('abcdef',1,3) = ", copy("abcdef", 1, 3)); // bcd (1-based, +1 in impl)
  
  // pos
  println("pos('cd','abcdef') = ", pos("cd", "abcdef"));  // 3
  
  // val
  println("val('3.14')      = ", val("3.14"));            // 3.14
  println("val('abc')       = ", val("abc"));             // null
  
  // case
  println("upper('hello')   = ", upper("hello"));         // HELLO
  println("lower('HELLO')   = ", lower("HELLO"));         // hello
  
  // trim
  println("trim('  hi  ')   = ", trim("  hi  "));         // hi
  
  // replace
  println("replace('a-b-c','-','_') = ", replace("a-b-c", "-", "_"));  // a_b_c
  
  // conversion
  println("toInteger('42')  = ", toInteger("42"));        // 42
  println("toFloat('3.14')  = ", toFloat("3.14"));        // 3.14
  println("toString(42)     = ", toString(42));           // 42
  
  // regex
  println("regExMatch('^[0-9]+$','12345') = ", regExMatch("^[0-9]+$", "12345"));  // true
  println("regExMatch('^[0-9]+$','abc')   = ", regExMatch("^[0-9]+$", "abc"));    // false
  println("regExReplace('a+','baaanaaa','X') = ", regExReplace("a+", "baaanaaa", "X"));  // bXnX
end.