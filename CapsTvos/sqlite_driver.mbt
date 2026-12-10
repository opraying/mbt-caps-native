///|
/// Unified tvOS `NativeCapBundle` factory (`tvos_cap_bundle`) and Caches-only
/// storage invariant (`tvos_caches_dir` / `NSCachesDirectory`).
///
/// CRITICAL tvOS STORAGE INVARIANT:
/// tvOS has NO persistent `Documents/` or `Application Support/` directory
/// (writes fail on device or are rejected by App Store Review). Every SQLite
/// database, disk cache, and sandboxed FS root MUST route strictly under
/// `NSCachesDirectory` (`tvos_caches_dir()`), with `NSTemporaryDirectory()` /
/// `/tmp/holt-tvos-caches` host fallback only if `URLsForDirectory` is empty.

///|
fn tvos_ensure_dir(path : String) -> Bool {
  let fm = @Foundation.NSFileManager::default()
  try {
    fm.create_directory_at_path_with_intermediate_directories(path, true)
    true
  } catch {
    _ => false
  }
}

///|
/// Returns the tvOS writable Caches directory resolved from
/// `NSFileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)`
/// (`NSCachesDirectory`), falling back to `NSTemporaryDirectory()` /
/// `/tmp/holt-tvos-caches` only if Foundation returns no URLs.
///
/// tvOS provides NO persistent `Documents/` or `Application Support/` storage;
/// all SQLite files and caches MUST live under this directory.
pub fn tvos_caches_dir() -> String {
  let fm = @Foundation.NSFileManager::default()
  let urls = fm.urls_for_directory(
    @Foundation.NSSearchPathDirectory::caches_directory(),
    in_domains=@Foundation.NSSearchPathDomainMask::user_domain_mask(),
  )
  let base = if urls.count() > 0UL {
    match urls.object_at_index(0UL).bind(fn(u) { u.path() }) {
      Some(p) if p != "" => p
      _ => ""
    }
  } else {
    ""
  }
  let resolved = if base != "" {
    if base.has_suffix("/") {
      base + "holt-tvos"
    } else {
      base + "/holt-tvos"
    }
  } else {
    let tmp = @Foundation.ns_temporary_directory()
    if tmp != "" {
      if tmp.has_suffix("/") {
        tmp + "holt-tvos-caches"
      } else {
        tmp + "/holt-tvos-caches"
      }
    } else {
      "/tmp/holt-tvos-caches"
    }
  }
  ignore(tvos_ensure_dir(resolved))
  resolved
}

///|
/// Routes any file or SQLite path strictly inside `tvos_caches_dir()` when
/// relative or when targeting forbidden tvOS directories (`Documents/`,
/// `Application Support/`). Leaves `:memory:` unchanged.
pub fn tvos_resolve_caches_path(path : String) -> String {
  if path == ":memory:" || path == "" {
    return path
  }
  let caches = tvos_caches_dir()
  if !path.has_prefix("/") {
    let full = caches + "/" + path
    match full.rev_find("/") {
      Some(idx) if idx > 0 => ignore(tvos_ensure_dir(full[:idx].to_owned()))
      _ => ()
    }
    return full
  }
  if path.contains("/Documents/") ||
    path.has_suffix("/Documents") ||
    path.contains("/Application Support/") ||
    path.has_suffix("/Application Support") {
    let base_name = match path.rev_find("/") {
      Some(idx) if idx + 1 < path.length() => path[idx + 1:].to_owned()
      _ => "cache.db"
    }
    let dir = caches + "/rerouted"
    ignore(tvos_ensure_dir(dir))
    return dir + "/" + base_name
  }
  match path.rev_find("/") {
    Some(idx) if idx > 0 => ignore(tvos_ensure_dir(path[:idx].to_owned()))
    _ => ()
  }
  path
}

// ============================================================================
// 1. TvOsSqliteDriver (`opraying/objc2/Sqlite3` routed to `tvos_caches_dir()`)
// ============================================================================

///|
pub struct TvOsSqliteDriver {
  priv mem : @caps_db.MemorySqliteDriver?
}

///|
pub fn TvOsSqliteDriver::new(headless~ : Bool = false) -> TvOsSqliteDriver {
  let mem = if headless {
    Some(@caps_db.MemorySqliteDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub struct TvOsSqliteConn {
  db : @Sqlite3.Database
  priv mut closed : Bool
}

///|
pub struct TvOsSqliteStmt {
  conn : TvOsSqliteConn
  stmt : @Sqlite3.Statement
  mut finalized : Bool
}

///|
fn tvos_map_sqlite_step_err(code : Int32, msg : String) -> @caps_db.DbError {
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
pub impl @caps_db.SqliteDriver for TvOsSqliteDriver with fn driver_name(self) {
  match self.mem {
    Some(m) => @caps_db.SqliteDriver::driver_name(m)
    None => "tvos-sqlite3-caches-objc2"
  }
}

///|
pub impl @caps_db.SqliteDriver for TvOsSqliteDriver with fn open(
  self,
  path,
  options~,
) {
  match self.mem {
    Some(m) => return @caps_db.SqliteDriver::open(m, path, options~)
    None => ()
  }
  let resolved = tvos_resolve_caches_path(path)
  let db = if options.read_only {
    @Sqlite3.Database::open_readonly(resolved) catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else if resolved == ":memory:" {
    @Sqlite3.Database::open_memory() catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else {
    @Sqlite3.Database::open(resolved) catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  }
  if options.wal_mode && !options.read_only && resolved != ":memory:" {
    db.exec("PRAGMA journal_mode=WAL;") catch {
      _ => ()
    }
  }
  if options.busy_timeout_ms > 0 {
    db.exec("PRAGMA busy_timeout=\{options.busy_timeout_ms};") catch {
      _ => ()
    }
  }
  TvOsSqliteConn::{ db, closed: false, }
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn prepare(self, sql) {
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
  TvOsSqliteStmt::{ conn: self, stmt, finalized: false, }
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn exec(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  self.db.exec(sql) catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise tvos_map_sqlite_step_err(code, message)
  }
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn changes(self) {
  if self.closed {
    0
  } else {
    self.db.changes()
  }
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn last_insert_rowid(self) {
  if self.closed {
    0L
  } else {
    self.db.last_insert_rowid()
  }
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn begin_savepoint(
  self,
  name,
) {
  @caps_db.SqliteConn::exec(self, "SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn release_savepoint(
  self,
  name,
) {
  @caps_db.SqliteConn::exec(self, "RELEASE SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn rollback_to_savepoint(
  self,
  name,
) {
  @caps_db.SqliteConn::exec(self, "ROLLBACK TO SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn user_version(self) {
  let stmt = @caps_db.SqliteConn::prepare(self, "PRAGMA user_version;")
  defer @caps_db.PreparedStmt::finalize(stmt)
  let rows = @caps_db.PreparedStmt::rows(stmt)
  if rows.length() > 0 {
    rows[0].get_int64(0).unwrap_or(0L).to_int()
  } else {
    0
  }
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn set_user_version(
  self,
  version,
) {
  @caps_db.SqliteConn::exec(self, "PRAGMA user_version = \{version};")
}

///|
pub impl @caps_db.SqliteConn for TvOsSqliteConn with fn close(self) {
  if !self.closed {
    self.closed = true
    self.db.close()
  }
}

///|
pub impl @caps_db.PreparedStmt for TvOsSqliteStmt with fn bind(self, index, val) {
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
pub impl @caps_db.PreparedStmt for TvOsSqliteStmt with fn bind_all(self, values) {
  for i in 0..<values.length() {
    @caps_db.PreparedStmt::bind(self, i + 1, values[i])
  }
}

///|
pub impl @caps_db.PreparedStmt for TvOsSqliteStmt with fn step(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  ignore(self.conn)
  let has_row = self.stmt.step() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise tvos_map_sqlite_step_err(code, message)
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
pub impl @caps_db.PreparedStmt for TvOsSqliteStmt with fn rows(self) {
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
pub impl @caps_db.PreparedStmt for TvOsSqliteStmt with fn reset(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  self.stmt.reset() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise tvos_map_sqlite_step_err(code, message)
  }
}

///|
pub impl @caps_db.PreparedStmt for TvOsSqliteStmt with fn finalize(self) {
  if !self.finalized {
    self.finalized = true
    self.stmt.finalize()
  }
}
