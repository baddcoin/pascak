begin
  var key = crypto.hexToBytes("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f");
  var nonce = crypto.hexToBytes("000000090000004a00000000");
  var block = crypto.chacha20Block(key, nonce, 1);
  var expected = crypto.hexToBytes(
    "10f1e7e4d13b5915500fdd1fa32071c4" +
    "c7d1f4c733c068030422aa9ac3d46c4e" +
    "d2826446079faa0914c2d705d98b02a2" +
    "b5129cd1de164eb9cbd083e8a2503c4e");
  println("ChaCha20 block match = ", crypto.constantTimeEqual(block, expected));
end.