unit pascak_crypto_types;

{$MODE OBJFPC}{$H+}

interface

type
  TAESBlock = array[0..15] of Byte;
  TAESKey = array[0..15] of Byte;

  TAESContext = record
    RoundKey: array[0..10, 0..15] of Byte;
  end;

implementation

end.
