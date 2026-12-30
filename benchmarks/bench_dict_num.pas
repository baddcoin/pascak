// Measures: dict set+get with STRING keys only (VM rejects numeric keys).
// Isolates toString() cost from hash+store cost.
//   - inline key:     d[toString(i)]   -> conversion + hash + store
//   - prebuilt key:   d[keys[i]]       -> hash + store only
//   - toString only:  toString(i)      -> conversion only
// Also measures delete() with both key patterns.
//
// NOTE: all `var` declarations are placed at the top of each function
// to work around a compiler bug where a `var` declared after a `for`
// loop corrupts the `#end_i` register of the next `for` loop.
// bench_dict_num.pas

function dictInlineKey(N)
begin
  var t = 0;
  var d = {};
  var sum = 0;
  t := getTick();
  for i := 0 to N - 1 do
    d[toString(i)] := i * 2;
  for i := 0 to N - 1 do
    sum := sum + d[toString(i)];
  return getTick() - t;
end;

function dictPreKey(N)
begin
  var keys = [];
  var t = 0;
  var d = {};
  var sum = 0;
  for i := 0 to N - 1 do
    keys.push(toString(i));
  t := getTick();
  for i := 0 to N - 1 do
    d[keys[i]] := i * 2;
  for i := 0 to N - 1 do
    sum := sum + d[keys[i]];
  return getTick() - t;
end;

function toStringOnly(N)
begin
  var t = 0;
  var last = "";
  t := getTick();
  for i := 0 to N - 1 do
    last := toString(i);
  return getTick() - t;
end;

function dictDeleteInline(N)
begin
  var d = {};
  var t = 0;
  for i := 0 to N - 1 do
    d[toString(i)] := i;
  t := getTick();
  for i := 0 to N - 1 do
    delete(d, toString(i));
  return getTick() - t;
end;

function dictDeletePre(N)
begin
  var keys = [];
  var d = {};
  var t = 0;
  for i := 0 to N - 1 do
    keys.push(toString(i));
  for i := 0 to N - 1 do
    d[keys[i]] := i;
  t := getTick();
  for i := 0 to N - 1 do
    delete(d, keys[i]);
  return getTick() - t;
end;

begin
  var N = 20000;
  var NDel = 5000;
  var tInline = 0;
  var tPre = 0;
  var tConv = 0;
  var tDelInl = 0;
  var tDelPre = 0;
  var opsSetGet = 0;

  // Warmup — prime JIT-lite feedback
  dictInlineKey(500);
  dictPreKey(500);
  toStringOnly(500);
  dictDeleteInline(200);
  dictDeletePre(200);

  tInline := dictInlineKey(N);
  tPre    := dictPreKey(N);
  tConv   := toStringOnly(N);
  tDelInl := dictDeleteInline(NDel);
  tDelPre := dictDeletePre(NDel);

  // Each set/get run does N sets + N gets = 2N dict ops
  opsSetGet := N * 2;

  println("BENCH|name=dict.inline_key|N=", N,
          "|ms=", tInline,
          "|ns_per_op=", (tInline * 1000000) / opsSetGet);

  println("BENCH|name=dict.prebuilt_key|N=", N,
          "|ms=", tPre,
          "|ns_per_op=", (tPre * 1000000) / opsSetGet);

  println("BENCH|name=dict.tostring_only|N=", N,
          "|ms=", tConv,
          "|ns_per_op=", (tConv * 1000000) / N);

  println("BENCH|name=dict.inline_vs_prebuilt|N=", N,
          "|ratio=", tInline / tPre,
          "|conversion_share=", tConv / tInline);

  println("BENCH|name=dict.delete_inline|N=", NDel,
          "|ms=", tDelInl,
          "|ns_per_op=", (tDelInl * 1000000) / NDel);

  println("BENCH|name=dict.delete_prebuilt|N=", NDel,
          "|ms=", tDelPre,
          "|ns_per_op=", (tDelPre * 1000000) / NDel);
end.