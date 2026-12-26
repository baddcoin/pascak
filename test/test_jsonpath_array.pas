begin
  var obj = jsonParse('{"name":"Alice","tags":["a","b","c"],"scores":[10,20,30]}');
  
  println("tags.0 = ", jsonPath(obj, "tags.0"));      // a
  println("tags.1 = ", jsonPath(obj, "tags.1"));      // b
  println("tags.2 = ", jsonPath(obj, "tags.2"));      // c
  println("tags.3 = ", jsonPath(obj, "tags.3"));      // null (OOB)
  println("tags.-1 = ", jsonPath(obj, "tags.-1"));    // null (negative)
  println("tags.abc = ", jsonPath(obj, "tags.abc"));  // null (non-numeric)
  println("scores.1 = ", jsonPath(obj, "scores.1"));  // 20
  
  // Nested
  var nested = jsonParse('{"data":{"items":[1,2,3]}}');
  println("nested = ", jsonPath(nested, "data.items.1")); // 2
end.