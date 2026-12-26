unit pascak_sqlite_setup;

{$MODE OBJFPC}{$H+}

interface

{ Atur SQLiteLibraryName ke path platform yang valid sebelum
  SQLite3Connection pertama dipakai. Idempotent — aman dipanggil
  berulang kali. }
procedure ConfigureSQLiteLibrary;

implementation

uses
  SysUtils, sqlite3conn;

{$WARN SYMBOL_DEPRECATED OFF}
procedure ConfigureSQLiteLibrary;
var
  Prefix: string;
  Candidates: array[0..6] of string;
  i: Integer;
begin
  Prefix := GetEnvironmentVariable('PREFIX');
  if (Prefix <> '') and FileExists(Prefix + '/lib/libsqlite3.so') then
  begin
    SQLiteLibraryName := Prefix + '/lib/libsqlite3.so';
    Exit;
  end;

  Candidates[0] := '/data/data/com.termux/files/usr/lib/libsqlite3.so';
  Candidates[1] := '/usr/lib/x86_64-linux-gnu/libsqlite3.so.0';
  Candidates[2] := '/usr/lib/aarch64-linux-gnu/libsqlite3.so.0';
  Candidates[3] := '/usr/lib/arm-linux-gnueabihf/libsqlite3.so.0';
  Candidates[4] := '/usr/lib/libsqlite3.so';
  Candidates[5] := '/usr/local/lib/libsqlite3.so';
  Candidates[6] := '/system/lib64/libsqlite3.so';

  for i := Low(Candidates) to High(Candidates) do
  begin
    if FileExists(Candidates[i]) then
    begin
      SQLiteLibraryName := Candidates[i];
      Exit;
    end;
  end;
end;
{$WARN SYMBOL_DEPRECATED ON}

end.