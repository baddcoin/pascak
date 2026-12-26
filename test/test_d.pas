begin
  var now = time.now();
  println("now       = ", now);
  println("year      = ", time.year(now));
  println("month     = ", time.month(now));
  println("day       = ", time.day(now));
  println("hour      = ", time.hour(now));
  println("iso8601   = ", time.iso8601(now, 7*3600));  // WIB
  println("formatted = ", time.format(now, "yyyy-MM-dd HH:mm:ss", 7*3600));
  
  var t1 = 1700000000;
  var t2 = 1700086400;  // +1 hari
  var diff = time.diff(t1, t2);
  println("diff days = ", diff["days"]);
  
  println("addDays   = ", time.addDays(t1, 7));
  println("startDay  = ", time.startOfDay(now, 7*3600));
  println("startMon  = ", time.startOfMonth(now, 7*3600));
  println("zoneOff   = ", time.zoneOffset("WIB"));
  
  var parsed = time.parseISO("2023-11-13T22:13:20+07:00");
  println("parsed    = ", parsed);
end.