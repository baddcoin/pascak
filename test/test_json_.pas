begin
  // Parse
  var obj = jsonParse('{"name":"Alice","age":30,"active":true,"tags":["a","b"]}');
  println("name = ", obj["name"]);
  println("age  = ", obj["age"]);
  println("active = ", obj["active"]);
  println("tags[0] = ", obj["tags"][0]);
  
  // Stringify round-trip
  var s = jsonStringify(obj);
  println("stringified = ", s);
  // Expected: {"name":"Alice","age":30,"active":true,"tags":["a","b"]}
  
  // jsonPath
  println("path = ", jsonPath(obj, "tags.1"));
  // Expected: b
  
  // Nested parse
  var nested = jsonParse('{"a":{"b":{"c":42}}}');
  println("nested = ", jsonPath(nested, "a.b.c"));
  // Expected: 42
  
  // Invalid JSON
  var bad = jsonParse("{invalid");
  println("bad = ", bad);  // null
end.