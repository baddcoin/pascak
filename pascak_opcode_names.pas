unit pascak_opcode_names;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils,
  pascak_vm_instruction_types;

{ Mengembalikan nama simbolik dari opcode VM.
  Dipakai untuk dump bytecode, trace debugging, dan profiling. }
function OpcodeName(Op: TVMOpCode): string;

implementation

function OpcodeName(Op: TVMOpCode): string;
begin
  Result := 'opc_#' + IntToStr(Ord(Op));
  case Op of
    opcConstant: Result := 'opcConstant';
    opcNull: Result := 'opcNull';
    opcTrue: Result := 'opcTrue';
    opcFalse: Result := 'opcFalse';
    opcPop: Result := 'opcPop';
    opcDup: Result := 'opcDup';
    opcAdd: Result := 'opcAdd';
    opcSub: Result := 'opcSub';
    opcMul: Result := 'opcMul';
    opcDiv: Result := 'opcDiv';
    opcMod: Result := 'opcMod';
    opcEqual: Result := 'opcEqual';
    opcLess: Result := 'opcLess';
    opcGreater: Result := 'opcGreater';
    opcJump: Result := 'opcJump';
    opcJumpIfFalse: Result := 'opcJumpIfFalse';
    opcCall: Result := 'opcCall';
    opcReturn: Result := 'opcReturn';
    opcHalt: Result := 'opcHalt';
    opcGetGlobal: Result := 'opcGetGlobal';
    opcSetGlobal: Result := 'opcSetGlobal';
    opcGetLocal: Result := 'opcGetLocal';
    opcSetLocal: Result := 'opcSetLocal';
    opcIncrLocal: Result := 'opcIncrLocal';
    opcDecrLocal: Result := 'opcDecrLocal';
    opcAddNum: Result := 'opcAddNum';
    opcSubNum: Result := 'opcSubNum';
    opcMulNum: Result := 'opcMulNum';
    opcDivNum: Result := 'opcDivNum';
    opcAddLocalLocal: Result := 'opcAddLocalLocal';
    opcAddLocalConst: Result := 'opcAddLocalConst';
    opcForLoopCond: Result := 'opcForLoopCond';
    opcForLoopCondDown: Result := 'opcForLoopCondDown';
    opcForLoopCheckGlobal: Result := 'opcForLoopCheckGlobal';
    opcForLoopIncGlobal: Result := 'opcForLoopIncGlobal';
    opcIncrGlobal: Result := 'opcIncrGlobal';
    opcDecrGlobal: Result := 'opcDecrGlobal';
    opcAddGlobalConst: Result := 'opcAddGlobalConst';
    opcSumArrayIndex: Result := 'opcSumArrayIndex';
    opcGetIndexArrayInt: Result := 'opcGetIndexArrayInt';
    opcReturnNull: Result := 'opcReturnNull';
    opcThrow: Result := 'opcThrow';
    opcJumpIfNull: Result := 'opcJumpIfNull';
    opcJumpIfNotNull: Result := 'opcJumpIfNotNull';
  end;
end;

end.