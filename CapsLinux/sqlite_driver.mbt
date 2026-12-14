///|
/// Pure-MoonBit Linux SQLite3 driver over `opraying/linux/Sqlite3` (lazy
/// `dlopen("libsqlite3.so.0")`) + zero-GTK libc FS helpers so both `linux-shell`
/// and `linux-shell-headless` persist SQLite DBs and FS files with 0 `DT_NEEDED`
/// for `libsqlite3.so` or `libgtk-4.so`.

///|
pub(all) struct LinuxSqliteDriver {
  _pad : Int32
}

///|
pub fn LinuxSqliteDriver::new() -> LinuxSqliteDriver {
  { _pad: 0, }
}

///|
pub struct LinuxSqliteConn {
  db : @Sqlite3.Database
  priv mut closed : Bool
}

///|
pub struct LinuxSqliteStmt {
  conn : LinuxSqliteConn
  stmt : @Sqlite3.Statement
  mut finalized : Bool
}

///|
fn map_lin_sqlite_err(code : Int32, msg : String) -> @caps_db.DbError {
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
pub fn linux_sqlite_version() -> String {
  @Sqlite3.sqlite_version()
}

///|
pub impl @caps_db.SqliteDriver for LinuxSqliteDriver with fn driver_name(_) {
  "linux-sqlite3-dlopen"
}

///|
pub impl @caps_db.SqliteDriver for LinuxSqliteDriver with fn open(
  _,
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
  LinuxSqliteConn::{ db, closed: false, }
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn prepare(self, sql) {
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
  LinuxSqliteStmt::{ conn: self, stmt, finalized: false, }
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn exec(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  self.db.exec(sql) catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise map_lin_sqlite_err(code, message)
  }
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn changes(self) {
  if self.closed {
    0
  } else {
    self.db.changes()
  }
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn last_insert_rowid(self) {
  if self.closed {
    0L
  } else {
    self.db.last_insert_rowid()
  }
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn begin_savepoint(
  self,
  name,
) {
  self.exec("SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn release_savepoint(
  self,
  name,
) {
  self.exec("RELEASE SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn rollback_to_savepoint(
  self,
  name,
) {
  self.exec("ROLLBACK TO SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn user_version(self) {
  let stmt = self.prepare("PRAGMA user_version;")
  defer stmt.finalize()
  let rows = stmt.rows()
  if rows.length() > 0 {
    rows[0].get_int64(0).unwrap_or(0L).to_int()
  } else {
    0
  }
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn set_user_version(
  self,
  version,
) {
  self.exec("PRAGMA user_version = \{version};")
}

///|
pub impl @caps_db.SqliteConn for LinuxSqliteConn with fn close(self) {
  if !self.closed {
    self.closed = true
    self.db.close() catch {
      _ => ()
    }
  }
}

///|
pub impl @caps_db.PreparedStmt for LinuxSqliteStmt with fn bind(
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
pub impl @caps_db.PreparedStmt for LinuxSqliteStmt with fn bind_all(
  self,
  values,
) {
  for i in 0..<values.length() {
    self.bind(i + 1, values[i])
  }
}

///|
pub impl @caps_db.PreparedStmt for LinuxSqliteStmt with fn step(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  ignore(self.conn)
  let has_row = self.stmt.step() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise map_lin_sqlite_err(code, message)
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
pub impl @caps_db.PreparedStmt for LinuxSqliteStmt with fn rows(self) {
  let out : Array[@caps_db.SqlRow] = []
  while true {
    match self.step() {
      Row(r) => out.push(r)
      Done => break
    }
  }
  out
}

///|
pub impl @caps_db.PreparedStmt for LinuxSqliteStmt with fn reset(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  self.stmt.reset() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise map_lin_sqlite_err(code, message)
  }
}

///|
pub impl @caps_db.PreparedStmt for LinuxSqliteStmt with fn finalize(self) {
  if !self.finalized {
    self.finalized = true
    self.stmt.finalize()
  }
}

///|
pub extend LinuxSqliteDriver with @caps_db.SqliteDriver::{driver_name, open}

///|
pub extend LinuxSqliteConn with @caps_db.SqliteConn::{
  prepare,
  exec,
  changes,
  last_insert_rowid,
  begin_savepoint,
  release_savepoint,
  rollback_to_savepoint,
  user_version,
  set_user_version,
  close,
}

///|
pub extend LinuxSqliteStmt with @caps_db.PreparedStmt::{
  bind,
  bind_all,
  step,
  rows,
  reset,
  finalize,
}

///|
pub fn linux_data_dir(app_id : String) -> String {
  let base = match @env.get_env_var("CAPS_DATA_DIR") {
    Some(d) if d != "" => d
    _ =>
      match @env.get_env_var("XDG_DATA_HOME") {
        Some(d) if d != "" => d
        _ =>
          match @env.get_env_var("HOME") {
            Some(h) if h != "" => "\{h}/.local/share"
            _ => "/tmp"
          }
      }
  }
  let dir = "\{base}/\{app_id}"
  ignore(linux_fs_ensure_dir(dir))
  dir
}

///|
pub fn linux_fs_ensure_dir(path : String) -> Bool {
  if path == "" {
    return false
  }
  @Posix.mkdir_p(path) catch {
    _ => return false
  }
  @Posix.is_dir(path)
}

///|
#borrow(path_utf8, out_buf, total_out)
extern "C" fn caps_linux_pread(
  path_utf8 : Bytes,
  out_buf : FixedArray[Byte],
  offset : Int64,
  max_len : Int32,
  total_out : Ref[Int64],
) -> Int32 = "caps_linux_pread"

///|
pub fn linux_fs_read_at(
  path : String,
  offset : Int64,
  max : Int32,
) -> Result[(Bytes, Int64), String] {
  if offset < 0L || max < 0 {
    return Err("negative offset or length")
  }
  if @Posix.is_dir(path) {
    return Err("is a directory")
  }
  let path_bytes = @utf8.encode(path)
  let total = caps_linux_stat_size(path_bytes)
  if total < 0L {
    return Err("read_at failed")
  }
  if max == 0 || offset >= total {
    return Ok((b"", total))
  }
  let buf_cap = max.to_int64().min(total - offset).to_int().max(1)
  let buf = FixedArray::make(buf_cap, b'\x00')
  let total_ref : Ref[Int64] = { val: 0L, }
  let n = caps_linux_pread(path_bytes, buf, offset, buf_cap, total_ref)
  if n == -2 {
    return Err("is a directory")
  }
  if n < 0 {
    return Err("read_at failed")
  }
  if n == 0 {
    return Ok((b"", total_ref.val.max(0L)))
  }
  Ok((Bytes::from_array(buf[:n]), total_ref.val.max(0L)))
}

///|
pub fn linux_fs_read_all(path : String) -> Result[Bytes, String] {
  if @Posix.is_dir(path) {
    return Err("is a directory")
  }
  Ok(@Posix.read_file_bytes(path)) catch {
    _ => Err("not found")
  }
}

///|
pub fn linux_fs_write_all(path : String, data : Bytes) -> Result[Unit, String] {
  match path.rev_find("/") {
    Some(idx) if idx > 0 => ignore(linux_fs_ensure_dir(path[:idx].to_owned()))
    _ => ()
  }
  try {
    @Posix.write_file_bytes(path, data[:])
    Ok(())
  } catch {
    _ => Err("write failed")
  }
}

///|
#borrow(path_utf8)
extern "C" fn caps_linux_stat_size(path_utf8 : Bytes) -> Int64 = "caps_linux_stat_size"

///|
pub fn linux_fs_stat(path : String) -> (Bool, Int64, Int64)? {
  if @Posix.is_dir(path) {
    return Some((true, 0L, 0L))
  }
  if !@Posix.file_exists(path) {
    return None
  }
  let sz = caps_linux_stat_size(@utf8.encode(path))
  if sz < 0L {
    None
  } else {
    Some((false, sz, 0L))
  }
}

///|
pub fn linux_fs_remove(path : String) -> Result[Unit, String] {
  if @GLib.remove(path) == 0 {
    Ok(())
  } else {
    Err("not found")
  }
}

///|
pub fn linux_fs_rename(src : String, dst : String) -> Result[Unit, String] {
  match dst.rev_find("/") {
    Some(idx) if idx > 0 => ignore(linux_fs_ensure_dir(dst[:idx].to_owned()))
    _ => ()
  }
  if @GLib.rename(src, dst) == 0 {
    Ok(())
  } else {
    Err("rename failed")
  }
}
