unit pascak_token;

{$MODE OBJFPC}{$H+}

interface

type
  TTokenType = (
    ttEOF, ttId, ttNum, ttStr, ttVar, ttConst, ttEnum,
    ttFunction, ttClass, ttNew, ttAssign, ttEqual, ttLess,
    ttGreater, ttLessEqual, ttGreaterEqual, ttNotEqual, ttPlus,
    ttMinus, ttMul, ttDiv, ttMod, ttLParen, ttRParen, ttLBracket,
    ttRBracket, ttDot, ttSemiColon, ttComma, ttIf, ttThen,
    ttElse, ttWhile, ttDo, ttBegin, ttEnd, ttRepeat, ttUntil,
    ttAnd, ttOr, ttNot,
    ttFor, ttTo, ttReturn, ttBreak, ttContinue,
    ttTry, ttCatch, ttFinally,
    ttTrue, ttFalse, ttNull, ttImport, ttIn,
    ttRecord, ttColon, ttLBrace, ttRBrace, ttFString, ttLambda,
    ttPlusAssign, ttMinusAssign, ttMulAssign, ttDivAssign,
    ttModAssign, ttLock, ttCase, ttOf, ttQuestion,
    ttYield, ttDefer, ttSpread, ttDownto, ttStep, ttThrow,
    ttOptionalDot, ttNullCoalesce
  );

  TToken = record
    Typ: TTokenType;
    Str: string;
    Num: Double;
    Line, Col: Integer;
  end;

implementation

end.
