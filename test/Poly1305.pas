begin
  var key = crypto.hexToBytes("85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b");
  var msg = "Cryptographic Forum Research Group";
  var tag = crypto.poly1305(key, msg);
  var expected = crypto.hexToBytes("a8061dc1305136c6c22b8baf0c0127a9");
  println("Poly1305 match = ", crypto.constantTimeEqual(tag, expected));
end.