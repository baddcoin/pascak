begin
  // Test 1: BLAKE2b test vectors (RFC 7693)
  println("BLAKE2b-512('') = ", crypto.blake2b(""));
  // Expected: 786a02f742015903c6c6fd852552d272912f4740e15847618a86e217f71f5419d25e1031afee585313896444934eb04b903a685b1448b755d56f701afe9be2ce
  
  println("BLAKE2b-512('abc') = ", crypto.blake2b("abc"));
  // Expected: ba80a53f981c4d0d6a2797b69f12f6e94c212f14685ac4b74b12bb6fdbffa2d17d87c5392aab792dc252d5de4533cc9518d38aa8dbf1925ab92386edd4009923
  
  println("BLAKE2b-256('abc') = ", crypto.blake2b("abc", 32));
  // Expected: bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319
  
  // Test 2: Argon2id (RFC 9106 §A.3 test vector for p=4 not applicable; use online tool for p=1)
  // Simple test: password="password", salt="somesalt", t=2, m=65536, p=1, keylen=32
  var salt = "somesalt";
  var hash = crypto.argon2id("password", salt, 2, 65536, 1, 32);
  println("Argon2id len = ", byteLen(hash));
  // Expected: 32
  // Note: exact hash depends on Argon2id correctness - verify against online tool
  
  // Test 3: validation errors
  try
    var h = crypto.argon2id("pw", "short", 2, 65536, 1, 32);
    println("FAIL: should raise (salt too short)");
  catch (e)
    println("OK: salt validation works");
  end;
  
  try
    var h = crypto.argon2id("pw", "longenoughsalt", 0, 65536, 1, 32);
    println("FAIL: should raise (timecost=0)");
  catch (e)
    println("OK: timecost validation works");
  end;
  
  try
    var h = crypto.argon2id("pw", "longenoughsalt", 2, 4, 1, 32);
    println("FAIL: should raise (mem too small)");
  catch (e)
    println("OK: memcost validation works");
  end;
end.