begin
  var empty = "";
  var abc = "abc";
  println("sha512('')   = ", crypto.sha512(empty));
  println("sha512('abc')= ", crypto.sha512(abc));
  println("sha3_512('') = ", crypto.sha3_512(empty));
  println("sha3_512('abc') = ", crypto.sha3_512(abc));
end.