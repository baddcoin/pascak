begin
  var key = crypto.hexToBytes("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f");
  var nonce = crypto.hexToBytes("070000004041424344454647");
  var aad = crypto.hexToBytes("50515253c0c1c2c3c4c5c6c7");
  var pt = "Hello, ChaCha20-Poly1305!";
  
  var ct = crypto.chacha20Poly1305Encrypt(pt, key, nonce, aad);
  println("ct len = ", byteLen(ct));
  
  var pt2 = crypto.chacha20Poly1305Decrypt(ct, key, nonce, aad);
  println("roundtrip = ", pt2);
  
  // Tamper with ciphertext
  try
    var bad = crypto.chacha20Poly1305Decrypt("badtampereddata0123456789abcdef", key, nonce, aad);
    println("FAIL: should raise");
  catch (e)
    println("OK: tamper detected");
  end;
  
  // Tamper with AAD
  try
    var bad_aad = crypto.hexToBytes("50515253c0c1c2c3c4c5c6c8");
    var pt3 = crypto.chacha20Poly1305Decrypt(ct, key, nonce, bad_aad);
    println("FAIL: should raise");
  catch (e)
    println("OK: aad tamper detected");
  end;
end.