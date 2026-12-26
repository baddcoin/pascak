begin
  // Basic write + read
  var path = "test_temp_file.txt";
  fileWrite(path, "Hello from Pascak!");
  println("fileExists = ", fileExists(path));      // true
  println("fileRead   = ", fileRead(path));        // Hello from Pascak!
  
  // Append
  fileAppend(path, "\nLine 2");
  println("fileRead 2 = ", fileRead(path));
  // Multi-line: Hello from Pascak!\nLine 2
  
  // Delete
  fileDelete(path);
  println("after del  = ", fileExists(path));      // false
  
  // Directory ops
  makeDir("test_subdir");
  fileWrite("test_subdir/file1.txt", "content1");
  fileWrite("test_subdir/file2.txt", "content2");
  
  println("getFiles   = ", getFiles("test_subdir"));
  // [file1.txt, file2.txt] (order OS-dependent)
  
  println("getDirs    = ", len(getDirs(".")));     // >=1 (includes test_subdir)
  
  // Cleanup
  fileDelete("test_subdir/file1.txt");
  fileDelete("test_subdir/file2.txt");
  // rmdir handled by fs.rmDir (still in engine)
end.