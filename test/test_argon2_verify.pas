begin
  // ─── Test 1: Argon2id round-trip determinism ───
  var salt = "somesalt";
  var h1 = crypto.argon2id("password", salt, 2, 65536, 1, 32);
  var h2 = crypto.argon2id("password", salt, 2, 65536, 1, 32);
  println("Deterministic = ", crypto.constantTimeEqual(h1, h2));
  // Expected: true (konsisten)
  
  // ─── Test 2: Dump hex untuk comparison manual ───
  var hexchars = "0123456789abcdef";
  var hex = "";
  var i = 0;
  while i < byteLen(h1) do begin
    var b = ord(copy(h1, i, 1));
    hex += copy(hexchars, (math.shr(b,4)) + 1, 1);
    hex += copy(hexchars, (math.bitAnd(b,15)) + 1, 1);
    i += 1;
  end;
  println("Argon2id hex = ", hex);
  
  // ─── Test 3: Different salt → different output ───
  var h3 = crypto.argon2id("password", "anothersalt", 2, 65536, 1, 32);
  println("Different salt = ", not crypto.constantTimeEqual(h1, h3));
  // Expected: true
  
  // ─── Test 4: Different password → different output ───
  var h4 = crypto.argon2id("different", salt, 2, 65536, 1, 32);
  println("Different pw = ", not crypto.constantTimeEqual(h1, h4));
  // Expected: true
  
  // ─── Test 5: Different memory cost → different output ───
  var h5 = crypto.argon2id("password", salt, 2, 8192, 1, 32);
  println("Different mem = ", not crypto.constantTimeEqual(h1, h5));
  // Expected: true
  
  // ─── Test 6: Test dengan small memory (fast) ───
  // t=1, m=8, p=1, keylen=4 — minimum config
  var h6 = crypto.argon2id("password", "somesalt", 1, 8, 1, 4);
  println("Small config len = ", byteLen(h6));
  // Expected: 4
end.