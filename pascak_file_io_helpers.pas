unit pascak_file_io_helpers;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils;

function FmtReadFile(const Path: string; out Content: string): Boolean;
function FmtWriteFile(const Path, Content: string): Boolean;
function IsPascakScript(const Path: string): Boolean;
procedure SetEnvVar(const Key, Value: string);

implementation

uses
  ctypes;   // ← BARU: deklarasi cint, csize_t, dll.

{$IFDEF UNIX}
function c_setenv(name: PAnsiChar; value: PAnsiChar; overwrite: cint): cint;
  cdecl; external 'c' name 'setenv';
function c_unsetenv(name: PAnsiChar): cint;
  cdecl; external 'c' name 'unsetenv';
{$ENDIF}

function FmtReadFile(const Path: string; out Content: string): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  Content := '';
  if not FileExists(Path) then Exit;
  try
    FS := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Content, FS.Size);
      if FS.Size > 0 then
        FS.ReadBuffer(Content[1], FS.Size);
    finally
      FS.Free;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

function FmtWriteFile(const Path, Content: string): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  try
    FS := TFileStream.Create(Path, fmCreate);
    try
      if Length(Content) > 0 then
        FS.WriteBuffer(Content[1], Length(Content));
    finally
      FS.Free;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

function IsPascakScript(const Path: string): Boolean;
var
  F: TFileStream;
  Buf: array[0..255] of Byte;
  N, i, j: Integer;
  FirstChar: Char;
  Word1: string;
begin
  Result := False;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      N := F.Read(Buf, SizeOf(Buf));
    finally
      F.Free;
    end;
  except
    Exit;
  end;
  if N = 0 then Exit;

  i := 0;
  while (i < N) and (Buf[i] in [Ord(' '), 9, 10, 13]) do
    Inc(i);
  if i >= N then Exit;

  FirstChar := Char(Buf[i]);
  if FirstChar = '{' then Exit(False);

  j := i;
  Word1 := '';
  while (j < N) and (j - i < 12) and
        (Char(Buf[j]) in ['a'..'z', 'A'..'Z']) do
  begin
    Word1 := Word1 + Char(Buf[j]);
    Inc(j);
  end;
  Word1 := LowerCase(Word1);
  if (Word1 = 'unit') or (Word1 = 'program') or
     (Word1 = 'library') or (Word1 = 'interface') then
    Exit(False);

  Result := True;
end;

procedure SetEnvVar(const Key, Value: string);
begin
  {$IFDEF UNIX}
  if Value = '' then
    c_unsetenv(PAnsiChar(AnsiString(Key)))
  else
    c_setenv(PAnsiChar(AnsiString(Key)), PAnsiChar(AnsiString(Value)), cint(1));   // ← FIX: cast ke cint
  {$ENDIF}
  {$IFDEF WINDOWS}
  Windows.SetEnvironmentVariable(PChar(Key), PChar(Value));
  {$ENDIF}
end;

end.