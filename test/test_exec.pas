begin
  // Sync exec
  var r = sys.exec("echo", ["hello", "world"]);
  println("stdout = ", r["stdout"]);
  println("exit   = ", r["exitCode"]);
  
  // Exec policy
  sys.execAllowAll();  // warning printed to stderr, OK
  println("policy info = ", jsonStringify(sys.execInfo()));
  
  // Async exec
  var task = sys.execAsync("echo", ["async-test"], null, 5000);
  println("taskID = ", task);
  println("pending = ", sys.execPending());
  println("status = ", sys.execPoll(task));
  
  // Wait for completion
  var r2 = sys.execWait(task, 5000);
  if r2 <> null then
    println("async stdout = ", r2["stdout"]);
  
  // Free
  sys.execFree(task);
  println("done");
end.