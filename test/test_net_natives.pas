begin
  // Test listen + connect on loopback
  var srv = net.listen("127.0.0.1", 8888);   // 0 = ephemeral port (kalau didukung)
  // (kalau port 0 tidak didukung, ganti dengan port tetap: 8888)
  
  // Simpler test: hardcode port 8888
  var srv2 = net.listen("127.0.0.1", 8889);
  if srv2 >= 0 then begin
    println("listen OK, handle = ", srv2);
    println("isOpen = ", net.isOpen(srv2));
    
    // net.close
    var closed = net.close(srv2);
    println("close returned = ", closed);
    println("isOpen after close = ", net.isOpen(srv2));
  end else begin
    println("listen failed");
  end;
end.