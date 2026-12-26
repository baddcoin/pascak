begin
  // Server listen + client connect (loopback)
  var srv = net.listen("127.0.0.1", 8888);
  println("listen OK");
  
  // Connect (harus accept di thread lain — test simple: connect fails, tapi tidak crash)
  var cli = net.connect("127.0.0.1", 8888, 1000);
  println("client connect = ", cli);
  
  // Cleanup
  net.close(cli);
  net.close(srv);
  println("all closed");
end.