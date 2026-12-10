///|
/// Platform implementation of `opraying/caps/Db` (WatchOsSqliteDriver, WatchOsSqliteConn, WatchOsSqliteStmt).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsSqliteDriver {
  _unused : Unit
}

///|
pub fn WatchOsSqliteDriver::new() -> WatchOsSqliteDriver {
  { _unused: (), }
}

///|
pub struct WatchOsSqliteConn {
  db : @Sqlite3.Database
  mut closed : Bool
}

///|
pub struct WatchOsSqliteStmt {
  conn : WatchOsSqliteConn
  stmt : @Sqlite3.Statement
  mut finalized : Bool
}

///|
fn watchos_map_sqlite_err(code : Int32, msg : String) -> @caps_db.DbError {
  let base = code & 0xff
  if base == 19 {
    @caps_db.DbError::ConstraintViolation(msg)
  } else if base == 5 || base == 6 {
    @caps_db.DbError::Busy(msg)
  } else {
    @caps_db.DbError::StepFailed(msg)
  }
}

///|
pub impl @caps_db.SqliteDriver for WatchOsSqliteDriver with fn driver_name(
  _self,
) {
  "watchos-sqlite3-objc2"
}

///|
pub impl @caps_db.SqliteDriver for WatchOsSqliteDriver with fn open(
  _self,
  path,
  options~,
) {
  let db = if options.read_only {
    @Sqlite3.Database::open_readonly(path) catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else if path == ":memory:" {
    @Sqlite3.Database::open_memory() catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else {
    @Sqlite3.Database::open(path) catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  }
  if options.wal_mode && !options.read_only && path != ":memory:" {
    db.exec("PRAGMA journal_mode=WAL;") catch {
      _ => ()
    }
  }
  if options.busy_timeout_ms > 0 {
    db.exec("PRAGMA busy_timeout=\{options.busy_timeout_ms};") catch {
      _ => ()
    }
  }
  WatchOsSqliteConn::{ db, closed: false, }
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn prepare(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  let stmt = self.db.prepare(sql) catch {
    @Sqlite3.SqliteError(message~, ..) =>
      raise @caps_db.DbError::PrepareFailed(message)
  }
  WatchOsSqliteStmt::{ conn: self, stmt, finalized: false, }
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn exec(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  self.db.exec(sql) catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise watchos_map_sqlite_err(code, message)
  }
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn changes(self) {
  if self.closed {
    0
  } else {
    self.db.changes()
  }
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn last_insert_rowid(
  self,
) {
  if self.closed {
    0L
  } else {
    self.db.last_insert_rowid()
  }
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn begin_savepoint(
  self,
  name,
) {
  @caps_db.SqliteConn::exec(self, "SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn release_savepoint(
  self,
  name,
) {
  @caps_db.SqliteConn::exec(self, "RELEASE SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn rollback_to_savepoint(
  self,
  name,
) {
  @caps_db.SqliteConn::exec(self, "ROLLBACK TO SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn user_version(self) {
  let stmt = @caps_db.SqliteConn::prepare(self, "PRAGMA user_version;")
  defer stmt.finalize()
  let rows = stmt.rows()
  if rows.length() > 0 {
    rows[0].get_int64(0).unwrap_or(0L).to_int()
  } else {
    0
  }
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn set_user_version(
  self,
  version,
) {
  @caps_db.SqliteConn::exec(self, "PRAGMA user_version = \{version};")
}

///|
pub impl @caps_db.SqliteConn for WatchOsSqliteConn with fn close(self) {
  if !self.closed {
    self.closed = true
    self.db.close()
  }
}

///|
pub impl @caps_db.PreparedStmt for WatchOsSqliteStmt with fn bind(
  self,
  index,
  val,
) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  match val {
    Null =>
      self.stmt.bind_null(index) catch {
        @Sqlite3.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Int64(v) =>
      self.stmt.bind_int64(index, v) catch {
        @Sqlite3.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Float64(v) =>
      self.stmt.bind_double(index, v) catch {
        @Sqlite3.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Text(s) =>
      self.stmt.bind_text(index, s) catch {
        @Sqlite3.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Blob(b) =>
      self.stmt.bind_blob(index, b) catch {
        @Sqlite3.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
  }
}

///|
pub impl @caps_db.PreparedStmt for WatchOsSqliteStmt with fn bind_all(
  self,
  values,
) {
  for i in 0..<values.length() {
    @caps_db.PreparedStmt::bind(self, i + 1, values[i])
  }
}

///|
pub impl @caps_db.PreparedStmt for WatchOsSqliteStmt with fn step(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  ignore(self.conn)
  let has_row = self.stmt.step() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise watchos_map_sqlite_err(code, message)
  }
  if !has_row {
    return @caps_db.StepResult::Done
  }
  let n = self.stmt.column_count()
  let cols : Array[String] = []
  let vals : Array[@caps_db.SqlValue] = []
  for i in 0..<n {
    cols.push(self.stmt.column_name(i))
    let cty = self.stmt.column_type(i)
    let v : @caps_db.SqlValue = if cty == @Sqlite3.SQLITE_INTEGER {
      @caps_db.SqlValue::Int64(self.stmt.column_int64(i))
    } else if cty == @Sqlite3.SQLITE_FLOAT {
      @caps_db.SqlValue::Float64(self.stmt.column_double(i))
    } else if cty == @Sqlite3.SQLITE_TEXT {
      @caps_db.SqlValue::Text(self.stmt.column_text(i))
    } else if cty == @Sqlite3.SQLITE_BLOB {
      @caps_db.SqlValue::Blob(self.stmt.column_blob(i))
    } else {
      @caps_db.SqlValue::Null
    }
    vals.push(v)
  }
  @caps_db.StepResult::Row({ columns: cols, values: vals, })
}

///|
pub impl @caps_db.PreparedStmt for WatchOsSqliteStmt with fn rows(self) {
  let out : Array[@caps_db.SqlRow] = []
  while true {
    match @caps_db.PreparedStmt::step(self) {
      Row(r) => out.push(r)
      Done => break
    }
  }
  out
}

///|
pub impl @caps_db.PreparedStmt for WatchOsSqliteStmt with fn reset(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  self.stmt.reset() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise watchos_map_sqlite_err(code, message)
  }
}

///|
pub impl @caps_db.PreparedStmt for WatchOsSqliteStmt with fn finalize(self) {
  if !self.finalized {
    self.finalized = true
    self.stmt.finalize()
  }
}

///|
