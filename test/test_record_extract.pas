begin
  var data = jsonParse('{"name":"Alice","age":30,"tags":["a","b"]}');
  
  fileWriteRecord("test_record.json", data);
  println("write OK");
  
  var back = fileReadRecord("test_record.json");
  println("name = ", back["name"]);       // Alice
  println("age = ", back["age"]);         // 30
  println("tags.0 = ", back["tags"][0]);  // a
  
  // Cleanup
  fileDelete("test_record.json");
  println("done");
end.