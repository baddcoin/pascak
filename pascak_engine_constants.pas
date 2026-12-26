unit pascak_engine_constants;

{$MODE OBJFPC}{$H+}

interface

const 
  ENGINE_MAGIC_CONST = $50415343;
  WATCHDOG_CHECK_INTERVAL = 4096;
  NATIVE_BUFFER_MAGIC = $50414342;  // 'PACB'
  STRUCT_TYPE_MAGIC  = $50414354;   // 'PACT'
  STRUCT_VALUE_MAGIC = $50414356;   // 'PACV'

  METRIC_BUCKETS: array[0..10] of Double = 
    (1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000);

  EXEC_TASK_PENDING = 0;
  EXEC_TASK_RUNNING = 1;
  EXEC_TASK_DONE    = 2;
  EXEC_TASK_CANCEL  = 3;
  
  FSASYNC_READ   = 0;
  FSASYNC_WRITE  = 1;
  FSASYNC_APPEND = 2;
  FSASYNC_MAX_READ_BYTES = Int64(64) * 1024 * 1024;   // 64 MB

  arrMax            = 10000;    //max array
  maxDigit          = 16;       //max angka
  MAX_CALL_STACK    = 1500;     //Batas aman rekursi
  STACK_MAX         = 32768;    //Dinaikkan agar mampu menopang 1500 kedalaman frame
  strMax            = 1048576;  //max string
  ARENA_BLOCK_CAPACITY = 16384; 
  TVALUE_POOL_SIZE  = 65536;    // Buffer pre-alokasi
  antrianMSG        = 10000;
  MIN_INT64_DBL     = -9007199254740991.0; 
  MAX_INT64_DBL     = 9007199254740991.0;
  
  PSCK_MAGIC: array[0..3] of AnsiChar = 'PSCK';
  PSCK_VERSION_CURRENT = 3;
  
  PSCK_VERSION_MIN_SUPPORTED = 1;

  PSCK_FLAG_OBFUSCATED = $0001;
  PSCK_FLAG_OPCODE_SHUFFLED = $0002;
  
  OBFS_KEY: array[0..15] of Byte = (
    $4A, $7B, $C3, $1F, $9E, $22, $F8, $56, 
    $A1, $3D, $88, $B4, $6F, $D2, $0E, $55
  );

implementation

end.
