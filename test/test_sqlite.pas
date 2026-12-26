begin
  var db = sqliteConnect(":memory:");
  println("connect = ", db);
  
  sqliteExec(db, "CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, age INTEGER)");
  println("create table OK");
  
  sqliteExec(db, "INSERT INTO users (name, age) VALUES (?, ?)", ["Alice", 30]);
  sqliteExec(db, "INSERT INTO users (name, age) VALUES (?, ?)", ["Bob", 25]);
  println("inserts OK, lastId = ", sqliteLastInsertId(db));
  
  var rows = sqliteQuery(db, "SELECT id, name, age FROM users ORDER BY id");
  println("rows count = ", len(rows));
  println("row 0 name = ", rows[0]["name"]);
  println("row 0 age  = ", rows[0]["age"]);
  
  var ch = sqliteChanges(db);
  println("changes = ", ch);
  
  var closed = sqliteClose(db);
  println("close = ", closed);
end.