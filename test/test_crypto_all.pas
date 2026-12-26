// ══════════════════════════════════════════════════════════════════
//  Pashak Comprehensive Crypto Test Suite
//  Verifies all crypto primitives against NIST/RFC test vectors
// ══════════════════════════════════════════════════════════════════

function checkBytes(name, actual, expected_hex) begin
  if crypto.constantTimeEqual(actual, crypto.hexToBytes(expected_hex)) then begin
    println("  [PASS] ", name);
    return 0;
  end else begin
    println("  [FAIL] ", name);
    return 1;
  end;
end;

function checkTrue(name, cond) begin
  if cond then begin
    println("  [PASS] ", name);
    return 0;
  end else begin
    println("  [FAIL] ", name);
    return 1;
  end;
end;

begin
  var total = 0;
  var fails = 0;

  println("══════════════════════════════════════════════════════════");
  println("  Pashak Crypto Test Suite");
  println("  NIST/RFC Test Vector Verification");
  println("══════════════════════════════════════════════════════════");

  // ─── SHA-256 ───
  println("");
  println("[SHA-256 — FIPS 180-4]");
  total += 1;
  fails += checkBytes("SHA-256('')",
    crypto.sha256Bytes(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
  total += 1;
  fails += checkBytes("SHA-256('abc')",
    crypto.sha256Bytes("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");

  // ─── SHA-512 ───
  println("");
  println("[SHA-512 — FIPS 180-4]");
  total += 1;
  fails += checkBytes("SHA-512('')",
    crypto.sha512Bytes(""),
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e");
  total += 1;
  fails += checkBytes("SHA-512('abc')",
    crypto.sha512Bytes("abc"),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f");

  // ─── SHA3-512 ───
  println("");
  println("[SHA3-512 — FIPS 202]");
  total += 1;
  fails += checkBytes("SHA3-512('')",
    crypto.sha3_512Bytes(""),
    "a69f73cca23a9ac5c8b567dc185a756e97c982164fe25859e0d1dcc1475c80a615b2123af1f5f94c11e3e9402c3ac558f500199d95b6d3e301758586281dcd26");
  total += 1;
  fails += checkBytes("SHA3-512('abc')",
    crypto.sha3_512Bytes("abc"),
    "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0");

  var a71 = "";
  var i = 0;
  while i < 71 do begin a71 += "a"; i += 1; end;
  total += 1;
  fails += checkBytes("SHA3-512(71x'a')",
    crypto.sha3_512Bytes(a71),
    "070faf98d2a8fddf8ed886408744dc06456096c2e045f26f3c7b010530e6bbb3db535a54d636856f4e0e1e982461cb9a7e8e57ff8895cff1619af9f0e486e28c");

  var a72 = "";
  i = 0;
  while i < 72 do begin a72 += "a"; i += 1; end;
  total += 1;
  fails += checkBytes("SHA3-512(72x'a')",
    crypto.sha3_512Bytes(a72),
    "a8ae722a78e10cbbc413886c02eb5b369a03f6560084aff566bd597bb7ad8c1ccd86e81296852359bf2faddb5153c0a7445722987875e74287adac21adebe952");

  var a143 = "";
  i = 0;
  while i < 143 do begin a143 += "a"; i += 1; end;
  total += 1;
  fails += checkBytes("SHA3-512(143x'a')",
    crypto.sha3_512Bytes(a143),
    "1dfc536c0ef79e004ec6f18e3b24fd6c4c3076556424ef369e8734312d6594ff9b92a8f02d2980ab51c191a9cc3cf47d06265e81d306d4098cdf2b6bada1db27");

  // ─── BLAKE2b ───
  println("");
  println("[BLAKE2b — RFC 7693]");
  total += 1;
  fails += checkBytes("BLAKE2b-512('')",
    crypto.blake2bBytes("", 64),
    "786a02f742015903c6c6fd852552d272912f4740e15847618a86e217f71f5419d25e1031afee585313896444934eb04b903a685b1448b755d56f701afe9be2ce");
  total += 1;
  fails += checkBytes("BLAKE2b-512('abc')",
    crypto.blake2bBytes("abc", 64),
    "ba80a53f981c4d0d6a2797b69f12f6e94c212f14685ac4b74b12bb6fdbffa2d17d87c5392aab792dc252d5de4533cc9518d38aa8dbf1925ab92386edd4009923");
  total += 1;
  fails += checkBytes("BLAKE2b-256('abc')",
    crypto.blake2bBytes("abc", 32),
    "bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319");

  // ─── HMAC-SHA256 ───
  println("");
  println("[HMAC-SHA256 — RFC 4231]");
  total += 1;
  var hmac_hex = crypto.hmacSha256("Jefe", "what do ya want for nothing?");
  fails += checkBytes("HMAC-SHA256 TC2",
    crypto.hexToBytes(hmac_hex),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843");

  // ─── Poly1305 ───
  println("");
  println("[Poly1305 — RFC 8439 sec 2.5.2]");
  total += 1;
  var p_key = crypto.hexToBytes("85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b");
  fails += checkBytes("Poly1305",
    crypto.poly1305(p_key, "Cryptographic Forum Research Group"),
    "a8061dc1305136c6c22b8baf0c0127a9");

  // ─── ChaCha20 block ───
  println("");
  println("[ChaCha20 — RFC 8439 sec 2.3.2]");
  total += 1;
  var c_key = crypto.hexToBytes("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f");
  var c_nonce = crypto.hexToBytes("000000090000004a00000000");
  fails += checkBytes("ChaCha20 block (counter=1)",
    crypto.chacha20Block(c_key, c_nonce, 1),
    "10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4ed2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e");

  // ─── ChaCha20-Poly1305 AEAD ───
  println("");
  println("[ChaCha20-Poly1305 AEAD — RFC 8439 sec 2.8.2]");
  var a_key = crypto.hexToBytes("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f");
  var a_nonce = crypto.hexToBytes("070000004041424344454647");
  var a_aad = crypto.hexToBytes("50515253c0c1c2c3c4c5c6c7");
  var a_pt = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.";

  var a_ct = crypto.chacha20Poly1305Encrypt(a_pt, a_key, a_nonce, a_aad);
  total += 1;
  fails += checkBytes("AEAD full vector",
    a_ct,
    "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691");

  total += 1;
  var a_pt_dec = crypto.chacha20Poly1305Decrypt(a_ct, a_key, a_nonce, a_aad);
  fails += checkTrue("AEAD round-trip", a_pt_dec == a_pt);

  total += 1;
  var tamp_ok = false;
  try
    var bad = crypto.chacha20Poly1305Decrypt("badtampereddata0123456789abcdef", a_key, a_nonce, a_aad);
  catch (e)
    tamp_ok = true;
  end;
  fails += checkTrue("AEAD tamper rejection", tamp_ok);

  // ─── AES-256-GCM ───
  println("");
  println("[AES-256-GCM — NIST SP 800-38D]");
  var g_key = crypto.hexToBytes("0000000000000000000000000000000000000000000000000000000000000000");
  var g_nonce = crypto.hexToBytes("000000000000000000000000");

  var g_ct15 = crypto.aesGcmEncrypt("", g_key, g_nonce);
  total += 1;
  fails += checkBytes("GCM Test 15 (empty PT)",
    g_ct15,
    "530f8afbc74536b9a963b4f1c4cb738b");

  var g_pt16 = crypto.hexToBytes("00000000000000000000000000000000");
  var g_ct16 = crypto.aesGcmEncrypt(g_pt16, g_key, g_nonce);
  total += 1;
  fails += checkBytes("GCM Test 16 (16B zero PT)",
    g_ct16,
    "cea7403d4d606b6e074ec5d3baf39d18d0d1c8a799996bf0265b98b5d48ab919");

  total += 1;
  var g_pt16_dec = crypto.aesGcmDecrypt(g_ct16, g_key, g_nonce);
  fails += checkTrue("GCM round-trip", g_pt16_dec == g_pt16);

  total += 1;
  var g_tamp_ok = false;
  try
    var bad = crypto.aesGcmDecrypt("tampered_data_0123456789abcdef", g_key, g_nonce);
  catch (e)
    g_tamp_ok = true;
  end;
  fails += checkTrue("GCM tamper rejection", g_tamp_ok);

  // ─── PBKDF2 ───
  println("");
  println("[PBKDF2-HMAC-SHA256]");
  total += 1;
  fails += checkBytes("PBKDF2('password','salt',1,32)",
    crypto.pbkdf2Sha256("password", "salt", 1, 32),
    "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b");

  // ─── Argon2id ───
  println("");
  println("[Argon2id — RFC 9106]");
  var ar_salt = "somesalt";
  var ar_h1 = crypto.argon2id("password", ar_salt, 2, 65536, 1, 32);
  var ar_h2 = crypto.argon2id("password", ar_salt, 2, 65536, 1, 32);
  total += 1;
  fails += checkTrue("Argon2id determinism", crypto.constantTimeEqual(ar_h1, ar_h2));

  var ar_h3 = crypto.argon2id("password", "anothersalt", 2, 65536, 1, 32);
  total += 1;
  fails += checkTrue("Argon2id salt sensitivity", not crypto.constantTimeEqual(ar_h1, ar_h3));

  var ar_h4 = crypto.argon2id("different", ar_salt, 2, 65536, 1, 32);
  total += 1;
  fails += checkTrue("Argon2id password sensitivity", not crypto.constantTimeEqual(ar_h1, ar_h4));

  total += 1;
  var ar_val1 = false;
  try
    var h = crypto.argon2id("pw", "short", 2, 65536, 1, 32);
  catch (e)
    ar_val1 = true;
  end;
  fails += checkTrue("Argon2id salt-too-short validation", ar_val1);

  total += 1;
  var ar_val2 = false;
  try
    var h = crypto.argon2id("pw", "longenoughsalt", 0, 65536, 1, 32);
  catch (e)
    ar_val2 = true;
  end;
  fails += checkTrue("Argon2id timecost=0 validation", ar_val2);

  // ─── Base64 ───
  println("");
  println("[Base64]");
  total += 1;
  fails += checkTrue("Base64 known vector",
    crypto.base64Encode("Hello, World!") == "SGVsbG8sIFdvcmxkIQ==");

  total += 1;
  var b64_dec = crypto.base64Decode(crypto.base64Encode("Hello, World!"));
  fails += checkTrue("Base64 round-trip", b64_dec == "Hello, World!");

  // ─── Hex round-trip ───
  println("");
  println("[Hex Round-Trip]");
  total += 1;
  var hash_bytes = crypto.sha256Bytes("abc");
  var hash_hex = crypto.sha256("abc");
  var decoded = crypto.hexToBytes(hash_hex);
  fails += checkTrue("Hex round-trip (sha256)",
    crypto.constantTimeEqual(hash_bytes, decoded));

  // ─── SecureRandom ───
  println("");
  println("[SecureRandom]");
  total += 1;
  var r1 = crypto.randomBytes(32);
  fails += checkTrue("randomBytes(32) length", byteLen(r1) == 32);

  total += 1;
  var r2 = crypto.randomBytes(32);
  fails += checkTrue("randomBytes uniqueness", not crypto.constantTimeEqual(r1, r2));

  total += 1;
  fails += checkTrue("randomHex(16) length", len(crypto.randomHex(16)) == 32);

  // ─── Summary ───
  println("");
  println("══════════════════════════════════════════════════════════");
  println("  Total: ", total, "  Failed: ", fails);
  println("══════════════════════════════════════════════════════════");
  if fails == 0 then
    println("  ALL TESTS PASSED")
  else
    println("  SOME TESTS FAILED");
end.