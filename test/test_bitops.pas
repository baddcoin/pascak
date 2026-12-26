begin
  // Bitwise
  println("bitAnd(12,10)   = ", bitAnd(12, 10));     // 8
  println("bitOr(12,10)    = ", bitOr(12, 10));      // 14
  println("bitXor(12,10)   = ", bitXor(12, 10));     // 6
  println("bitNot(0)       = ", bitNot(0));          // -1
  println("shl(1,8)        = ", shl(1, 8));          // 256
  println("shr(256,4)      = ", shr(256, 4));        // 16
  
  // Bit get/set/clear/toggle
  println("bitGet(5,0)     = ", bitGet(5, 0));       // 1 (5 = 101b)
  println("bitGet(5,1)     = ", bitGet(5, 1));       // 0
  println("bitSet(4,0)     = ", bitSet(4, 0));       // 5
  println("bitClear(5,0)   = ", bitClear(5, 0));     // 4
  println("bitToggle(5,0)  = ", bitToggle(5, 0));    // 4
  
  // Conversion
  println("toHex(255)      = ", toHex(255));         // FF
  println("toHex(5)        = ", toHex(5));           // 05
  println("toBin(5)        = ", toBin(5));           // 101
  println("toBin(0)        = ", toBin(0));           // 0
  
  // Byte ops
  println("ord('A')        = ", ord("A"));           // 65
  println("byteLen('héllo')= ", byteLen("héllo"));   // 6 (é = 2 bytes UTF-8)
  println("chr(65)         = ", chr(65));            // A
  
  // Hex dump use case
  var s = "AB";
  var b = ord(copy(s, 0, 1));
  var hexchars = "0123456789abcdef";
  var hi = copy(hexchars, toInteger(shr(b, 4)), 1);        
  var lo = copy(hexchars, toInteger(bitAnd(b, 15)), 1);    
  println("hex(AB[0]) = ", hi, lo);    
  
  //verifikasi loop:
  s = "Hello";
  hexchars = "0123456789abcdef";
  var out = "";
  var i = 0;
  while i < byteLen(s) do begin
    var b = ord(copy(s, i, 1));
    out = out + copy(hexchars, toInteger(shr(b, 4)), 1);
    out = out + copy(hexchars, toInteger(bitAnd(b, 15)), 1);
    i += 1;
  end;
  println("hex('Hello') = ", out);
  // Expected: 48 65 6c 6c 6f → "48656c6c6f"

end.