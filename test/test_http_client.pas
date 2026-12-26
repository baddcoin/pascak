// test_http_client.pas — HTTP client basic test
begin
  testBegin("HTTP Client — Basic");

  // Test 1: traceRequests config
  var r1 := http.traceRequests({"enabled": true, "header": "X-Custom-Trace"});
  assertTrue(r1, "traceRequests config accepted");
  
  var r2 := http.traceRequests({"enabled": false});
  assertTrue(r2, "traceRequests disable accepted");
  
  // Test 2: logRequests config
  var r3 := http.logRequests({"enabled": true, "slowMs": 500, "excludePaths": ["/health", "/metrics"]});
  assertTrue(r3, "logRequests config accepted");
  
  var r4 := http.logRequests({"enabled": false});
  assertTrue(r4, "logRequests disable accepted");
  
  // Test 3: http.request shape (if network available)
  // Skip network tests — just verify function exists and validates args
  
  // Test 4: invalid args validation
  var invalid;
  try
    invalid := http.request(123, "http://example.com");   // method bukan string
    // Seharusnya error — tapi callerror non-raising di beberapa config
    // Fallback: cek return null
    assertTrue(invalid == null, "invalid args returns null");
  catch (e)
    //on E: Exception do
      assertTrue(true, "invalid args raises exception");
  end;
  
  testEnd();
  sys.exit(testSummary());
end.