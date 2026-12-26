begin
  var empty = "";
  var abc = "abc";
  
  println("sha512('')    = ", crypto.sha512(empty));
  println("sha512('abc') = ", crypto.sha512(abc));
  println("sha3_512('')  = ", crypto.sha3_512(empty));
  println("sha3_512('abc') = ", crypto.sha3_512(abc));
  
  var raw = crypto.sha512Bytes(abc);
  println("len(sha512Bytes) = ", byteLen(raw));
  println("hex(sha512Bytes) = ", crypto.hexToBytes("01"));  // test hexToBytes still works
end.