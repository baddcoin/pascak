unit pascak_runtime_types;

{$MODE OBJFPC}{$H+}

interface

type
  { Shared runtime state and FFI classifications. }
  TDataType = (dtNumeric, dtString, dtBoolean, dtObject, dtArray, dtFunction,
               dtNative, dtClassDef, dtNull, dtDict, dtPointer, dtDLLHandle);
  TTypeKind = (tkRecord, tkClass);
  TGCState = (gcWhite, gcBlack, gcZombie);
  TVMState = (vmReady, vmRunning, vmYielded, vmDead);
  TDebugStepMode = (dsmNone, dsmStepOver, dsmStepIn, dsmStepOut);

  TFFIArgType = (fatInt, fatFloat, fatString, fatPointer, fatStruct);
  TFFIRetType = (frtInt, frtFloat, frtString, frtPointer, frtVoid, frtStruct);
  TFFIArgTypeArray = array of TFFIArgType;

  { Additional shared enums extracted from pascak_engine. }
  TEventTaskType = (etTimer, etInterval, etIOWait);
  TStructFieldKind = (fkInt8, fkInt16, fkInt32, fkInt64,
                      fkFloat32, fkFloat64, fkPointer, fkBool);
  TWSClientState = (wscsConnecting, wscsHandshake, wscsOpen,
                    wscsClosing, wscsClosed);
  TFormatBlockKind = (fbkBegin, fbkCase, fbkTry, fbkRecord, fbkRepeat, fbkBrace, fbkNone);

implementation

end.
