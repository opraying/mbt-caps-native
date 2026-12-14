///|
/// Pure-MoonBit Apple macOS SQLite3 driver (`opraying/objc2/Sqlite3`) and
/// persistent `<HOME>/Library/Application Support/<app_id>` disk FS helpers
/// (`opraying/objc2/Foundation`) — zero `.c`/`.m` stubs.

///|
pub(all) struct AppleSqliteDriver {
  _pad : Int32
}

///|
pub fn AppleSqliteDriver::new() -> AppleSqliteDriver {
  { _pad: 0, }
}

///|
pub struct AppleSqliteConn {
  db : @Sqlite3.Database
  priv mut closed : Bool
}

///|
pub struct AppleSqliteStmt {
  conn : AppleSqliteConn
  stmt : @Sqlite3.Statement
  mut finalized : Bool
}

///|
fn map_sqlite_step_err(code : Int32, msg : String) -> @caps_db.DbError {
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
pub fn sqlite_version() -> String {
  @Sqlite3.sqlite_version()
}

///|
pub impl @caps_db.SqliteDriver for AppleSqliteDriver with fn driver_name(_) {
  "apple-sqlite3-objc2"
}

///|
pub impl @caps_db.SqliteDriver for AppleSqliteDriver with fn open(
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
  AppleSqliteConn::{ db, closed: false, }
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn prepare(self, sql) {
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
  AppleSqliteStmt::{ conn: self, stmt, finalized: false, }
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn exec(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  self.db.exec(sql) catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise map_sqlite_step_err(code, message)
  }
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn changes(self) {
  if self.closed {
    0
  } else {
    self.db.changes()
  }
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn last_insert_rowid(self) {
  if self.closed {
    0L
  } else {
    self.db.last_insert_rowid()
  }
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn begin_savepoint(
  self,
  name,
) {
  self.exec("SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn release_savepoint(
  self,
  name,
) {
  self.exec("RELEASE SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn rollback_to_savepoint(
  self,
  name,
) {
  self.exec("ROLLBACK TO SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn user_version(self) {
  let stmt = self.prepare("PRAGMA user_version;")
  defer stmt.finalize()
  let rows = stmt.rows()
  if rows.length() > 0 {
    match rows[0].get_int64(0) {
      Some(v) => v.to_int()
      None => 0
    }
  } else {
    0
  }
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn set_user_version(
  self,
  version,
) {
  self.exec("PRAGMA user_version = \{version};")
}

///|
pub impl @caps_db.SqliteConn for AppleSqliteConn with fn close(self) {
  if !self.closed {
    self.closed = true
    self.db.close()
  }
}

///|
pub impl @caps_db.PreparedStmt for AppleSqliteStmt with fn bind(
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
pub impl @caps_db.PreparedStmt for AppleSqliteStmt with fn bind_all(
  self,
  values,
) {
  for i in 0..<values.length() {
    self.bind(i + 1, values[i])
  }
}

///|
pub impl @caps_db.PreparedStmt for AppleSqliteStmt with fn step(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  ignore(self.conn)
  let has_row = self.stmt.step() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise map_sqlite_step_err(code, message)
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
pub impl @caps_db.PreparedStmt for AppleSqliteStmt with fn rows(self) {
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
pub impl @caps_db.PreparedStmt for AppleSqliteStmt with fn reset(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  self.stmt.reset() catch {
    @Sqlite3.SqliteError(code~, message~) =>
      raise map_sqlite_step_err(code, message)
  }
}

///|
pub impl @caps_db.PreparedStmt for AppleSqliteStmt with fn finalize(self) {
  if !self.finalized {
    self.finalized = true
    self.stmt.finalize()
  }
}

///|
pub extend AppleSqliteDriver with @caps_db.SqliteDriver::{driver_name, open}

///|
pub extend AppleSqliteConn with @caps_db.SqliteConn::{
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
pub extend AppleSqliteStmt with @caps_db.PreparedStmt::{
  bind,
  bind_all,
  step,
  rows,
  reset,
  finalize,
}

///|
pub fn macos_data_dir(app_id : String) -> String {
  let base = match @env.get_env_var("CAPS_DATA_DIR") {
    Some(d) if d != "" => d
    _ => "\{@Foundation.ns_home_directory()}/Library/Application Support"
  }
  let dir = "\{base}/\{app_id}"
  ignore(fs_ensure_dir(dir))
  dir
}

///|
pub fn fs_ensure_dir(path : String) -> Bool {
  let fm = @Foundation.NSFileManager::default()
  try {
    fm.create_directory_at_path_with_intermediate_directories(path, true)
    true
  } catch {
    _ => false
  }
}

///|
pub fn fs_read_all(path : String) -> Result[Bytes, String] {
  let fm = @Foundation.NSFileManager::default()
  let (exists, is_dir) = fm.exists_is_directory(path)
  if !exists {
    return Err("not found")
  }
  if is_dir {
    return Err("is a directory")
  }
  match @Foundation.NSData::data_with_contents_of_file(path) {
    Some(d) => Ok(d.to_bytes())
    None => Err("read failed")
  }
}

///|
pub fn fs_read_at(
  path : String,
  offset : Int64,
  max : Int32,
) -> Result[(Bytes, Int64), String] {
  if offset < 0L || max < 0 {
    return Err("negative offset or length")
  }
  let fm = @Foundation.NSFileManager::default()
  let (exists, is_dir) = fm.exists_is_directory(path)
  if !exists {
    return Err("not found")
  }
  if is_dir {
    return Err("is a directory")
  }
  match @Foundation.NSFileHandle::file_handle_for_reading_at_path(path) {
    Some(fh) => {
      defer (fh.close() catch { _ => () })
      let total = fh.seek_to_end_of_file().reinterpret_as_int64().max(0L)
      if max == 0 || offset >= total {
        return Ok((b"", total))
      }
      fh.seek_to_offset(offset.reinterpret_as_uint64()) catch {
        _ => return Err("seek failed")
      }
      let data = fh.read_data_up_to_length(
        max.to_int64().reinterpret_as_uint64(),
      ) catch {
        _ => return Err("read failed")
      }
      Ok((data.to_bytes(), total))
    }
    None =>
      match fs_read_all(path) {
        Ok(full) => {
          let total = full.length().to_int64()
          if max == 0 || offset >= total {
            Ok((b"", total))
          } else {
            let start = offset.to_int()
            let avail = full.length() - start
            let take = if max < avail { max } else { avail }
            Ok((full[start:start + take].to_owned(), total))
          }
        }
        Err(e) => Err(e)
      }
  }
}

///|
pub fn fs_write_all(path : String, data : Bytes) -> Result[Unit, String] {
  match path.rev_find("/") {
    Some(idx) if idx > 0 => ignore(fs_ensure_dir(path[:idx].to_owned()))
    _ => ()
  }
  let nsdata = @Foundation.NSData::from_bytes(data)
  if nsdata.write_to_file(path, atomically=true) {
    Ok(())
  } else {
    Err("write failed")
  }
}

///|
pub fn fs_stat(path : String) -> (Bool, Int64, Int64)? {
  let fm = @Foundation.NSFileManager::default()
  let (exists, is_dir) = fm.exists_is_directory(path)
  if !exists {
    return None
  }
  if is_dir {
    return Some((true, 0L, 0L))
  }
  let sz = @Foundation.NSURL::file_url_with_path(path).file_size().unwrap_or(0L)
  Some((false, sz.max(0L), 0L))
}

///|
pub fn fs_list(path : String) -> Result[Array[(String, Bool)], String] {
  let fm = @Foundation.NSFileManager::default()
  let (exists, is_dir) = fm.exists_is_directory(path)
  if !exists {
    return Err("not found")
  }
  if !is_dir {
    return Err("not a directory")
  }
  let arr = fm.contents_of_directory_at_path(path) catch {
    _ => return Err("list failed")
  }
  let out : Array[(String, Bool)] = []
  let n = arr.count().to_int()
  for i in 0..<n {
    let name = match arr.object_at_index(i.to_uint64()) {
      Some(s) => s.utf8_string()
      None => ""
    }
    if name != "" {
      let (_, sub_dir) = fm.exists_is_directory("\{path}/\{name}")
      out.push((name, sub_dir))
    }
  }
  Ok(out)
}

///|
pub fn fs_remove(path : String, recursive : Bool) -> Result[Unit, String] {
  let fm = @Foundation.NSFileManager::default()
  let (exists, is_dir) = fm.exists_is_directory(path)
  if !exists {
    return Err("not found")
  }
  if is_dir && !recursive {
    match fs_list(path) {
      Ok(items) if items.length() > 0 => return Err("directory not empty")
      _ => ()
    }
  }
  fm.remove_item_at_path(path) catch {
    _ => return Err("remove failed")
  }
  Ok(())
}

///|
pub fn fs_rename(src : String, dst : String) -> Result[Unit, String] {
  let fm = @Foundation.NSFileManager::default()
  let (exists, _) = fm.exists_is_directory(src)
  if !exists {
    return Err("not found")
  }
  match dst.rev_find("/") {
    Some(idx) if idx > 0 => ignore(fs_ensure_dir(dst[:idx].to_owned()))
    _ => ()
  }
  let (dst_exists, _) = fm.exists_is_directory(dst)
  if dst_exists {
    fm.remove_item_at_path(dst) catch {
      _ => ()
    }
  }
  fm.move_item_at_path(src, to_path=dst) catch {
    _ => return Err("rename failed")
  }
  Ok(())
}
