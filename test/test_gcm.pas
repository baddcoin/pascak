begin
  // AES-256-GCM: key 32 bytes, nonce 12 bytes
  var key = crypto.hexToBytes("0000000000000000000000000000000000000000000000000000000000000000");
  var iv  = crypto.hexToBytes("000000000000000000000000");
  
  // Test 15: empty plaintext
  var ct15 = crypto.aesGcmEncrypt("", key, iv);
  println("Test 15 ct len  = ", byteLen(ct15));       // 16
  println("Test 15 ct b64  = ", crypto.base64Encode(ct15));
  // Expected: Uw+K+8dFNrmpY7TxxMtziw==
  
  var pt15 = crypto.aesGcmDecrypt(ct15, key, iv);
  println("Test 15 pt len  = ", byteLen(pt15));       // 0
  
  // Test 16: 16-byte zero plaintext
  var pt16 = crypto.hexToBytes("00000000000000000000000000000000");
  var ct16 = crypto.aesGcmEncrypt(pt16, key, iv);
  println("Test 16 ct len  = ", byteLen(ct16));       // 32
  println("Test 16 ct b64  = ", crypto.base64Encode(ct16));
  // Expected: zqdAPU1ga24HTsXTuvOdGNDRyKeZmWvwJluYtdSKuRk=
  
  var pt16_dec = crypto.aesGcmDecrypt(ct16, key, iv);
  println("Test 16 pt len  = ", byteLen(pt16_dec));   // 16
  
  // Test tamper detection
  try
    var bad_ct = "tampered_data_0123456789abcdef";
    var pt = crypto.aesGcmDecrypt(bad_ct, key, iv);
    println("FAIL: should have raised");
  catch (e)
    println("OK: tamper detected");
  end;
end.