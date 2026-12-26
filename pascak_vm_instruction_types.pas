unit pascak_vm_instruction_types;

{$MODE OBJFPC}{$H+}

interface

type
  { Opcode set used by the Pascak virtual machine. }
  TVMOpCode = (
    opcConstant, opcNull, opcTrue, opcFalse, opcPop, opcDup,
    opcGetVar, opcSetVar, opcDefineVar,
    opcAdd, opcSub, opcMul, opcDiv, opcMod,
    opcEqual, opcNotEqual, opcLess, opcGreater, opcLessEq, opcGreaterEq, opcIn,
    opcJump, opcJumpIfFalse,
    opcCall, opcReturn, opcHalt,
    opcNegate,opcNot,opcSlice, opcToIterArray,

    opcGetGlobal, opcSetGlobal, opcDefineGlobal, opcDefineConstGlobal,
    opcGetLocal, opcSetLocal, opcPopLocals,
    opcPopLocalsKeepTop,
    opcBuildArray, opcBuildDict,
    opcGetIndex, opcSetIndex,
    opcGetProp,  opcSetProp,
    opcMethodCall,opcNewObject,
    opcBindClosure,
    opcTryBegin, opcTryEnd, opcLock, opcUnlock,
    opcInheritClass,opcBuildRecord,
    opcYield,opcTailCall,opcImport,
    opcSpread, opcCallSpread, opcMethodCallSpread,
    opcLoopBegin, opcLoopEnd, opcNewObjectSpread,

    // PHASE 2: Superinstructions
    opcIncrLocal,      // Operand: local index -> increment slot by 1.0
    opcDecrLocal,      // Operand: local index -> decrement slot by 1.0

    opcAddNum,           // Add yang sudah diketahui numeric
    opcSubNum,
    opcMulNum,
    opcDivNum,
    opcGetIndexArrayInt, // GetIndex dengan (array, int)
    opcSumArrayIndex,
    opcAddLocalLocal,
    opcForLoopCond,
    opcIncrGlobal,      // Operand: varidx -> Name := Name + 1.0
    opcDecrGlobal,      // Operand: varidx -> Name := Name - 1.0
    opcAddGlobalConst,  // Operand: varidx, Operand2: constidx -> Name := Name + const
    opcAddLocalConst,   // Operand: localidx, Operand2: constidx -> Local += const
    opcForLoopCondDown, // Operand: i, Operand2: end, Operand3: jump -> for..downto
    opcForLoopCheckGlobal, // v1.11.48: fused global for-loop top check
    opcForLoopIncGlobal,   // v1.11.48: fused global for-loop bottom incr
    opcReturnNull,      // Return null tanpa push stack
    opcThrow,
    opcDefineOrReplaceGlobal, opcJumpIfNull, opcJumpIfNotNull
  );

  { One bytecode instruction. Operand fields are opcode-specific. }
  PInstruction = ^TInstruction;
  TInstruction = record
    OpCode: TVMOpCode;
    Operand: Integer;  // Indeks konstanta pertama / slot lokal pertama
    Operand2: Integer; // Indeks konstanta kedua / slot lokal kedua
    Operand3: Integer; // Slot lokal ketiga (khusus opcSumArrayIndex)
    CacheIdx: Integer; // Inline cache untuk method resolution
    CacheTypeDef: Pointer; // Polymorphism key untuk method inline cache
    GlobalCache: Pointer;  // PHashItem cached - O(1) global var access
    TypeFeedback: Byte;   // Bit 0: sawNumeric, Bit 1: sawString, Bit 2: sawArray, dst.
    HitCount: Word;       // Berapa kali dieksekusi (untuk warmup threshold)
  end;

implementation

end.
