unit pascak_profiling;

{$MODE OBJFPC}{$H+}

interface

uses
  pascak_vm_instruction_types;

var
  { Flag global untuk dump bytecode & profiling.
    Dipakai oleh TPascakEngine.ExecuteString/ExecuteFile, dan
    oleh VM di dalam interpreter loop untuk menaikkan
    GProfileCounts[opcX] setiap kali opcode dieksekusi. }
  GDumpBytecode: Boolean = False;
  GProfileEnabled: Boolean = False;
  GProfileCounts: array[TVMOpCode] of Int64;

{ Cetak ringkasan opcode yang dieksekusi beserta persentasenya
  ke stdout. Dipanggil oleh TPascakEngine setelah eksekusi bila
  GProfileEnabled = True. }
procedure PrintProfileReport;

implementation

uses
  SysUtils,
  pascak_opcode_names;

procedure PrintProfileReport;
var
  Op: TVMOpCode;
  Total: Int64;
  Pct: Double;
begin
  Total := 0;
  for Op := Low(TVMOpCode) to High(TVMOpCode) do
    Total := Total + GProfileCounts[Op];

  WriteLn('=== Opcode profile (total: ', Total, ') ===');
  for Op := Low(TVMOpCode) to High(TVMOpCode) do
    if GProfileCounts[Op] > 0 then
    begin
      if Total > 0 then
        Pct := 100.0 * GProfileCounts[Op] / Total
      else
        Pct := 0;
      WriteLn(OpcodeName(Op), '  ', GProfileCounts[Op],
              '  (', Pct:0:1, '%)');
    end;
  WriteLn('=== End profile ===');
end;

end.