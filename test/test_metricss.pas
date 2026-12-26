// test_metrics_debug.pas
begin
  testBegin("Metrics Debug");

  // Step 1: define saja
  var r1 := metrics.define("m1", "counter", "help1");
  println("define result: ", r1);
  
  // Step 2: cek list langsung
  var names1 := metrics.list();
  println("list after 1 define: ", names1);
  println("list count: ", len(names1));
  
  // Step 3: increment
  var r2 := metrics.increment("m1");
  println("increment result: ", r2);
  
  // Step 4: cek list lagi
  var names2 := metrics.list();
  println("list after increment: ", names2);
  
  // Step 5: expose
  var out := metrics.expose();
  println("expose len: ", len(out));
  println("expose content: [", out, "]");
  
  testEnd();
end.