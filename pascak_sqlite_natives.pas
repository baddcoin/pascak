unit pascak_sqlite_natives;

{$MODE OBJFPC}{$H+}

interface

uses
  Classes, SysUtils, Contnrs, syncobjs, StrUtils,
  sqldb, sqlite3conn, db,
  pascak_engine,
  pascak_error_handler,
  pascak_runtime_types,
  pascak_sandbox;

{ Registrasi natives sqlite* (connect, exec, query, close, lastInsertId,
  changes) ke environment engine. Di-wire via initialization di bawah. }
procedure InitSqliteNatives(Env: TSymbolTable);

implementation

var
  SQLiteConnections: TObjectList = nil;
  SQLiteLock: TCriticalSection = nil;

{ ═══════════════════════════════════════════════════════════════
  Helpers
  ═══════════════════════════════════════════════════════════════ }

procedure BindScriptParamsToSQL(Qry: TSQLQuery; ParamArray: TValue);
var
  i: Integer;
  Val: TValue;
begin
  if not Assigned(ParamArray) or (ParamArray.DataType <> dtArray) then
    raise EScriptRuntimeError.Create('SQL Binding Error: Parameter harus berupa Array!');

  ParamArray.ArrayVal.FLock.Acquire;
  try
    if ParamArray.ArrayVal.Count <> Qry.Params.Count then
      raise EScriptRuntimeError.Create('SQL Parameter mismatch: Query mengharapkan ' +
        IntToStr(Qry.Params.Count) + ' parameter, tetapi diberikan ' +
        IntToStr(ParamArray.ArrayVal.Count));

    for i := 0 to Qry.Params.Count - 1 do
    begin
      Val := ParamArray.ArrayVal[i];
      if not Assigned(Val) then Continue;

      case Val.DataType of
        dtNull:
          begin
            Qry.Params[i].Clear;
            Qry.Params[i].Bound := True;
          end;
        dtNumeric:
          begin
            if Frac(Val.NumVal) = 0 then
              Qry.Params[i].AsLargeInt := Trunc(Val.NumVal)
            else
              Qry.Params[i].AsFloat := Val.NumVal;
          end;
        dtString:
          Qry.Params[i].AsString := Val.StrVal;
        dtBoolean:
          Qry.Params[i].AsBoolean := Val.BoolVal;
        else
          raise EScriptRuntimeError.Create('SQL Binding Error: Tipe data parameter ke-' +
            IntToStr(i+1) + ' tidak didukung database.');
      end;
    end;
  finally
    ParamArray.ArrayVal.FLock.Release;
  end;
end;

procedure EnsurePositionalParams(Qry: TSQLQuery; const SQLStr: string);
var
  ExpectedCount, i: Integer;
  ScanIdx: Integer;
begin
  ExpectedCount := 0;
  ScanIdx := 1;
  while ScanIdx <= Length(SQLStr) do
  begin
    if SQLStr[ScanIdx] = '?' then
      Inc(ExpectedCount);
    Inc(ScanIdx);
  end;

  if ExpectedCount = 0 then Exit;

  if Qry.Params.Count = ExpectedCount then Exit;

  Qry.Params.Clear;
  for i := 1 to ExpectedCount do
    Qry.Params.CreateParam(ftUnknown, 'p' + IntToStr(i), ptInput);
end;

{ ═══════════════════════════════════════════════════════════════
  Natives
  ═══════════════════════════════════════════════════════════════ }

function Native_SQLiteConnect(Args: TObjectList; CallEnv: TSymbolTable): TValue;
const
  MAX_SQLITE_CONNECTIONS = 32;
var
  Conn: TSQLite3Connection;
  Trans: TSQLTransaction;
  i, InsertIdx: Integer;
  SafeDbName, RawPath, HomeDir: string;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('sqliteConnect() butuh 1 argumen string (nama db)');

  RawPath := TValue(Args[0]).StrVal;
  HomeDir := GetEnvironmentVariable('HOME');

  if (Length(RawPath) > 0) and (RawPath[1] = '/') then
  begin
    if (HomeDir <> '') and (Copy(RawPath, 1, Length(HomeDir)) = HomeDir) then
      SafeDbName := RawPath
    else
      SafeDbName := GetSafeSandboxedPath(RawPath);
  end
  else
    SafeDbName := GetSafeSandboxedPath(RawPath);

  if SQLiteConnections = nil then
  begin
    SQLiteLock.Acquire;
    try
      if SQLiteConnections = nil then SQLiteConnections := TObjectList.Create(True);
    finally
      SQLiteLock.Release;
    end;
  end;

  SQLiteLock.Acquire;
  try
    InsertIdx := -1;
    for i := 0 to SQLiteConnections.Count - 1 do
    begin
      if SQLiteConnections[i] = nil then
      begin
        InsertIdx := i;
        Break;
      end;
    end;

    if (InsertIdx = -1) and (SQLiteConnections.Count >= MAX_SQLITE_CONNECTIONS) then
      raise EScriptRuntimeError.Create('SQLite Fatal Error: Batas maksimal koneksi aktif (' +
        IntToStr(MAX_SQLITE_CONNECTIONS) + ') telah tercapai!');

    Conn := TSQLite3Connection.Create(nil);
    Trans := TSQLTransaction.Create(Conn);
    Conn.Transaction := Trans;
    Conn.DatabaseName := SafeDbName;

    try
      Conn.Open;
    except
      on E: Exception do
      begin
        Conn.Free;
        raise EScriptRuntimeError.Create('Gagal membuka DB: ' + E.Message);
      end;
    end;

    if InsertIdx = -1 then
      Result := TValue.CreateNum(SQLiteConnections.Add(Conn))
    else
    begin
      SQLiteConnections[InsertIdx] := Conn;
      Result := TValue.CreateNum(InsertIdx);
    end;
  finally
    SQLiteLock.Release;
  end;
end;

function Native_SQLiteExec(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Conn: TSQLite3Connection;
  Idx: Integer;
  Qry: TSQLQuery;
begin
  if (Args.Count < 2) or (Args.Count > 3) then
    raise EScriptRuntimeError.Create('sqliteExec(connID, sqlQuery, [paramsArray]) butuh 2 atau 3 argumen');

  if TValue(Args[0]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('SQLite Error: Argumen ID Koneksi harus berupa angka numerik!');

  Idx := Trunc(TValue(Args[0]).NumVal);

  SQLiteLock.Acquire;
  try
    if (Idx < 0) or (Idx >= SQLiteConnections.Count) or (SQLiteConnections[Idx] = nil) then
      raise EScriptRuntimeError.Create('SQLiteExec: Koneksi Database tidak valid (Invalid ID)!');

    Conn := TSQLite3Connection(SQLiteConnections[Idx]);
    Qry := TSQLQuery.Create(nil);
    try
      Qry.DataBase := Conn;
      Qry.Transaction := Conn.Transaction;
      Qry.SQL.Text := TValue(Args[1]).StrVal;
      EnsurePositionalParams(Qry, Qry.SQL.Text);

      try
        if Args.Count = 3 then
          BindScriptParamsToSQL(Qry, TValue(Args[2]));
        Qry.ExecSQL;
        Conn.Transaction.Commit;
      except
        on E: Exception do
        begin
          if Conn.Transaction.Active then Conn.Transaction.Rollback;
          raise EScriptRuntimeError.Create('SQLite Execution Error: ' + E.Message);
        end;
      end;
    finally
      Qry.Free;
    end;
  finally
    SQLiteLock.Release;
  end;

  Result := TValue.CreateBool(True);
end;

function Native_SQLiteQuery(Args: TObjectList; CallEnv: TSymbolTable): TValue;
const
  MAX_QUERY_ROWS = 10000;
var
  Conn: TSQLite3Connection;
  Qry: TSQLQuery;
  JArr: TValueList;
  JObj: TDictValue;
  EvalItem: TValue;
  i, Idx, RowCount: Integer;
  IntVal: Int64;
  StrVal: string;
  FieldLower: string;
begin
  if (Args.Count < 2) or (Args.Count > 3) then
    raise EScriptRuntimeError.Create('sqliteQuery(connID, sqlQuery, [paramsArray]) butuh 2 atau 3 argumen');

  if TValue(Args[0]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('SQLite Error: Argumen ID Koneksi harus berupa angka numerik!');

  Idx := Trunc(TValue(Args[0]).NumVal);

  SQLiteLock.Acquire;
  try
    if (Idx < 0) or (Idx >= SQLiteConnections.Count) or (SQLiteConnections[Idx] = nil) then
      raise EScriptRuntimeError.Create('SQLiteQuery: Koneksi Database tidak valid!');

    Conn := TSQLite3Connection(SQLiteConnections[Idx]);

    Qry := TSQLQuery.Create(nil);
    JArr := TValueList.Create(True);
    RowCount := 0;

    try
      try
        Qry.DataBase := Conn;
        Qry.Transaction := Conn.Transaction;
        Qry.SQL.Text := TValue(Args[1]).StrVal;
        EnsurePositionalParams(Qry, Qry.SQL.Text);

        if Args.Count = 3 then
          BindScriptParamsToSQL(Qry, TValue(Args[2]));

        Qry.Open;
        while not Qry.EOF do
        begin
          if RowCount >= MAX_QUERY_ROWS then
            raise EScriptRuntimeError.Create('SQLite Security: Query dihentikan paksa melebihi batas ' + IntToStr(MAX_QUERY_ROWS) + ' baris.');

          JObj := TDictValue.Create;
          try
            for i := 0 to Qry.FieldCount - 1 do
            begin
              if Qry.Fields[i].IsNull then
                EvalItem := TValue.CreateNull
              else if Qry.Fields[i].DataType in [ftInteger, ftLargeint] then
                EvalItem := TValue.CreateNum(Qry.Fields[i].AsLargeInt)
              else if Qry.Fields[i].DataType in [ftFloat, ftCurrency] then
                EvalItem := TValue.CreateNum(Qry.Fields[i].AsFloat)
              else if Qry.Fields[i].DataType in [ftDate, ftTime, ftDateTime] then
                EvalItem := TValue.CreateStr(FormatDateTime('yyyy-mm-dd hh:nn:ss', Qry.Fields[i].AsDateTime))
              else
              begin
                StrVal := Qry.Fields[i].AsString;
                FieldLower := LowerCase(Qry.Fields[i].FieldName);
                if (FieldLower = 'id') or (FieldLower = 'rowid') or
                   ((Length(FieldLower) > 3) and
                    (RightStr(FieldLower, 3) = '_id')) then
                begin
                  if TryStrToInt64(StrVal, IntVal) then
                    EvalItem := TValue.CreateNum(IntVal)
                  else
                    EvalItem := TValue.CreateStr(StrVal);
                end
                else
                  EvalItem := TValue.CreateStr(StrVal);
              end;

              JObj.SetValue(Qry.Fields[i].FieldName, EvalItem);
            end;
          except
            JObj.Free;
            raise;
          end;

          EvalItem := TValue.CreateDict(JObj);
          try
            JArr.Add(EvalItem);
          except
            EvalItem.Free;
            raise;
          end;

          Qry.Next;
          Inc(RowCount);
        end;

        if Conn.Transaction.Active then Conn.Transaction.Commit;

        Result := TValue.CreateArray(JArr);
        JArr := nil;

      except
        on E: Exception do
        begin
          if Conn.Transaction.Active then Conn.Transaction.Rollback;
          raise EScriptRuntimeError.Create('SQLite Query Error: ' + E.Message);
        end;
      end;
    finally
      if Assigned(JArr) then JArr.Free;
      Qry.Free;
    end;

  finally
    SQLiteLock.Release;
  end;
end;

function Native_SQLiteLastInsertId(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Conn: TSQLite3Connection;
  Qry: TSQLQuery;
  Idx: Integer;
begin
  if Args.Count <> 1 then
    raise EScriptRuntimeError.Create('sqliteLastInsertId(connID) butuh 1 argumen');
  if TValue(Args[0]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('SQLite Error: Argumen ID Koneksi harus numerik!');
  Idx := Trunc(TValue(Args[0]).NumVal);
  SQLiteLock.Acquire;
  try
    if (Idx < 0) or (Idx >= SQLiteConnections.Count) or (SQLiteConnections[Idx] = nil) then
      raise EScriptRuntimeError.Create('sqliteLastInsertId: Invalid connection ID');
    Conn := TSQLite3Connection(SQLiteConnections[Idx]);
    Qry := TSQLQuery.Create(nil);
    try
      Qry.DataBase := Conn;
      Qry.Transaction := Conn.Transaction;
      Qry.SQL.Text := 'SELECT last_insert_rowid() AS id';
      Qry.Open;
      if not Qry.EOF then
        Result := TValue.CreateNum(Qry.Fields[0].AsLargeInt)
      else
        Result := TValue.CreateNum(0);
    finally
      Qry.Free;
    end;
  finally
    SQLiteLock.Release;
  end;
end;

function Native_SQLiteChanges(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Conn: TSQLite3Connection;
  Qry: TSQLQuery;
  Idx: Integer;
begin
  if Args.Count <> 1 then
    raise EScriptRuntimeError.Create('sqliteChanges(connID) butuh 1 argumen');
  if TValue(Args[0]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('SQLite Error: Argumen ID Koneksi harus numerik!');
  Idx := Trunc(TValue(Args[0]).NumVal);
  SQLiteLock.Acquire;
  try
    if (Idx < 0) or (Idx >= SQLiteConnections.Count) or (SQLiteConnections[Idx] = nil) then
      raise EScriptRuntimeError.Create('sqliteChanges: Invalid connection ID');
    Conn := TSQLite3Connection(SQLiteConnections[Idx]);
    Qry := TSQLQuery.Create(nil);
    try
      Qry.DataBase := Conn;
      Qry.Transaction := Conn.Transaction;
      Qry.SQL.Text := 'SELECT changes() AS n';
      Qry.Open;
      if not Qry.EOF then
        Result := TValue.CreateNum(Qry.Fields[0].AsLargeInt)
      else
        Result := TValue.CreateNum(0);
    finally
      Qry.Free;
    end;
  finally
    SQLiteLock.Release;
  end;
end;

function Native_SQLiteClose(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Idx: Integer;
  ConnToFree: TSQLite3Connection;
begin
  if Args.Count <> 1 then raise EScriptRuntimeError.Create('sqliteClose(connID) butuh 1 argumen');

  if TValue(Args[0]).DataType <> dtNumeric then
    raise EScriptRuntimeError.Create('SQLite Error: Argumen ID Koneksi (Parameter ke-1) harus berupa angka numerik!');

  Idx := Trunc(TValue(Args[0]).NumVal);

  SQLiteLock.Acquire;
  try
    if (Idx >= 0) and (Idx < SQLiteConnections.Count) and Assigned(SQLiteConnections[Idx]) then
    begin
        ConnToFree := TSQLite3Connection(SQLiteConnections[Idx]);

        try
          if Assigned(ConnToFree) then
          begin
             if ConnToFree.Transaction.Active then
                ConnToFree.Transaction.Rollback;

             if ConnToFree.Connected then
                ConnToFree.Close;
          end;
        finally
          SQLiteConnections[Idx] := nil;
        end;

        Result := TValue.CreateBool(True);
    end else
        Result := TValue.CreateBool(False);
  finally
    SQLiteLock.Release;
  end;
end;

{ ═══════════════════════════════════════════════════════════════
  Registration
  ═══════════════════════════════════════════════════════════════ }

procedure InitSqliteNatives(Env: TSymbolTable);
begin
  Env.DefineVar('sqliteConnect',      TValue.CreateNative(@Native_SQLiteConnect),      true);
  Env.DefineVar('sqliteExec',         TValue.CreateNative(@Native_SQLiteExec),         true);
  Env.DefineVar('sqliteQuery',        TValue.CreateNative(@Native_SQLiteQuery),        true);
  Env.DefineVar('sqliteClose',        TValue.CreateNative(@Native_SQLiteClose),        true);
  Env.DefineVar('sqliteLastInsertId', TValue.CreateNative(@Native_SQLiteLastInsertId), true);
  Env.DefineVar('sqliteChanges',      TValue.CreateNative(@Native_SQLiteChanges),      true);
end;

initialization
  SQLiteLock := TCriticalSection.Create;
  SQLiteConnections := TObjectList.Create(True);
  pascak_engine.RegisterSqliteNatives := @InitSqliteNatives;

finalization
  try
    if Assigned(SQLiteConnections) then
    begin
      while SQLiteConnections.Count > 0 do
      begin
        try
          if Assigned(SQLiteConnections[SQLiteConnections.Count - 1]) and
             TSQLite3Connection(SQLiteConnections[SQLiteConnections.Count - 1]).Connected then
            TSQLite3Connection(SQLiteConnections[SQLiteConnections.Count - 1]).Close;
        except end;
        SQLiteConnections.Delete(SQLiteConnections.Count - 1);
      end;
      SQLiteConnections.Free;
    end;
  except end;
  SQLiteConnections := nil;

  try
    if Assigned(SQLiteLock) then SQLiteLock.Free;
  except end;
  SQLiteLock := nil;

end.