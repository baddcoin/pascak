begin
  // 71 byte — belum mencapai rate 72, single block
  var msg71 = "";
  var i = 0;
  while i < 71 do begin msg71 += "a"; i += 1; end;
  println("sha3_512(71'a') = ", crypto.sha3_512(msg71));
  
  // 72 byte — tepat rate, butuh 2 blok (padding blok kedua)
  var msg72 = "";
  i = 0;
  while i < 72 do begin msg72 += "a"; i += 1; end;
  println("sha3_512(72'a') = ", crypto.sha3_512(msg72));
  
  // 143 byte — 1 full block + 71 byte sisa
  var msg143 = "";
  i = 0;
  while i < 143 do begin msg143 += "a"; i += 1; end;
  println("sha3_512(143'a') = ", crypto.sha3_512(msg143));
end.