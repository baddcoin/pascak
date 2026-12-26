begin
  var r1 = crypto.randomBytes(16);
  var r2 = crypto.randomBytes(16);
  println("len(r1)  = ", byteLen(r1));      // 16
  println("r1 != r2 = ", crypto.constantTimeEqual(r1, r2));  // false (harus beda)
  println("hex(r1)  = ", crypto.randomHex(16));  // 32 hex chars
end.