// Measures: FFI call overhead via libm sqrt
// bench_ffi_calls.pas

begin
  var lib = dll.load("/system/lib64/libm.so");
  var sqrtFn = lib.func("sqrt", "f->f");

  for i := 0 to 999 do   // warmup
    sqrtFn(16.0);

  var N = 50000;
  var t = getTick();
  var acc = 0.0;
  for i := 0 to N - 1 do
    acc := acc + sqrtFn(i + 1.0);
  var elapsed = getTick() - t;

  println("BENCH|name=ffi.sqrt_call|N=", N,
          "|ms=", elapsed,
          "|ns_per_call=", (elapsed * 1000000) / N,
          "|acc=", acc);

  lib.close();
end.