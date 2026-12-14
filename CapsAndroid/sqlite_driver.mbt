///|
/// Pure-MoonBit Android SQLite driver (`opraying/jni/AndroidDatabaseSqlite`)
/// and `<filesDir>/<app_id>` disk FS helpers (`opraying/jni/JavaIo`).

///|
pub(all) struct AndroidSqliteDriver {
  _pad : Int32
}

///|
pub fn AndroidSqliteDriver::new() -> AndroidSqliteDriver {
  { _pad: 0, }
}

///|
pub struct AndroidSqliteConn {
  db : @AndroidDatabaseSqlite.Database
  priv mut closed : Bool
  priv mut changes_count : Int32
  priv mut last_rowid : Int64
}

///|
pub struct AndroidSqliteStmt {
  conn : AndroidSqliteConn
  sql : String
  bindings : Array[@AndroidDatabaseSqlite.SqlValue]
  mut cursor : Int32
  mut cached_rows : Array[@caps_db.SqlRow]?
  mut finalized : Bool
}

///|
fn to_jni_val(v : @caps_db.SqlValue) -> @AndroidDatabaseSqlite.SqlValue {
  match v {
    Null => @AndroidDatabaseSqlite.SqlValue::Null
    Int64(n) => @AndroidDatabaseSqlite.SqlValue::Int(n)
    Float64(f) => @AndroidDatabaseSqlite.SqlValue::Float(f)
    Text(s) => @AndroidDatabaseSqlite.SqlValue::Text(s)
    Blob(b) => @AndroidDatabaseSqlite.SqlValue::Blob(b)
  }
}

///|
fn from_jni_val(v : @AndroidDatabaseSqlite.SqlValue) -> @caps_db.SqlValue {
  match v {
    Null => @caps_db.SqlValue::Null
    Int(n) => @caps_db.SqlValue::Int64(n)
    Float(f) => @caps_db.SqlValue::Float64(f)
    Text(s) => @caps_db.SqlValue::Text(s)
    Blob(b) => @caps_db.SqlValue::Blob(b)
  }
}

///|
fn is_query_sql(sql : String) -> Bool {
  let mut up = sql.trim().to_upper()
  while up.has_suffix(";") {
    up = up[:up.length() - 1].trim().to_owned()
  }
  if up.has_prefix("SELECT ") ||
    up.has_prefix("WITH ") ||
    up.contains(" RETURNING ") {
    return true
  }
  if up.has_prefix("PRAGMA ") && !up.contains("=") {
    return true
  }
  false
}

///|
pub impl @caps_db.SqliteDriver for AndroidSqliteDriver with fn driver_name(_) {
  "android-sqlite-jni"
}

///|
pub impl @caps_db.SqliteDriver for AndroidSqliteDriver with fn open(
  _,
  path,
  options~,
) {
  let db = if path == ":memory:" {
    @AndroidDatabaseSqlite.Database::open_memory() catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else {
    @AndroidDatabaseSqlite.Database::open_file(
      path,
      read_only=options.read_only,
      create_if_missing=options.create_if_missing,
    ) catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  }
  AndroidSqliteConn::{ db, closed: false, changes_count: 0, last_rowid: 0L, }
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn prepare(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("android sqlite closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  AndroidSqliteStmt::{
    conn: self,
    sql,
    bindings: [],
    cursor: 0,
    cached_rows: None,
    finalized: false,
  }
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn exec(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("android sqlite closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  self.db.exec(sql) catch {
    e => raise @caps_db.DbError::StepFailed("\{e}")
  }
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn changes(self) {
  self.changes_count
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn last_insert_rowid(
  self,
) {
  self.last_rowid
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn begin_savepoint(
  self,
  name,
) {
  self.exec("SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn release_savepoint(
  self,
  name,
) {
  self.exec("RELEASE SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn rollback_to_savepoint(
  self,
  name,
) {
  self.exec("ROLLBACK TO SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn user_version(self) {
  let rows = self.db.query_rows("PRAGMA user_version;") catch { _ => return 0 }
  if rows.length() > 0 && rows[0].length() > 0 {
    match rows[0][0].1 {
      Int(v) => v.to_int()
      _ => 0
    }
  } else {
    0
  }
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn set_user_version(
  self,
  version,
) {
  self.exec("PRAGMA user_version = \{version};")
}

///|
pub impl @caps_db.SqliteConn for AndroidSqliteConn with fn close(self) {
  if !self.closed {
    self.closed = true
    self.db.close()
  }
}

///|
pub impl @caps_db.PreparedStmt for AndroidSqliteStmt with fn bind(
  self,
  index,
  val,
) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  if index <= 0 {
    raise @caps_db.DbError::BindFailed("1-based parameter index required")
  }
  while self.bindings.length() < index {
    self.bindings.push(@AndroidDatabaseSqlite.SqlValue::Null)
  }
  self.bindings[index - 1] = to_jni_val(val)
}

///|
pub impl @caps_db.PreparedStmt for AndroidSqliteStmt with fn bind_all(
  self,
  values,
) {
  for i in 0..<values.length() {
    self.bind(i + 1, values[i])
  }
}

///|
pub impl @caps_db.PreparedStmt for AndroidSqliteStmt with fn step(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  if self.cached_rows is None {
    let trimmed = self.sql.trim().to_owned()
    if is_query_sql(trimmed) {
      let jrows = self.conn.db.query_rows(trimmed, params=self.bindings) catch {
        e => raise @caps_db.DbError::StepFailed("\{e}")
      }
      let rows : Array[@caps_db.SqlRow] = []
      for jr in jrows {
        let cols : Array[String] = []
        let vals : Array[@caps_db.SqlValue] = []
        for pair in jr {
          cols.push(pair.0)
          vals.push(from_jni_val(pair.1))
        }
        rows.push({ columns: cols, values: vals, })
      }
      self.cached_rows = Some(rows)
    } else {
      let up = trimmed.to_upper()
      if up.has_prefix("INSERT") {
        let st = self.conn.db.prepare(trimmed) catch {
          e => raise @caps_db.DbError::PrepareFailed("\{e}")
        }
        defer st.close()
        st.bind(self.bindings) catch {
          e => raise @caps_db.DbError::BindFailed("\{e}")
        }
        let rid = st.execute_insert() catch {
          e => raise @caps_db.DbError::StepFailed("\{e}")
        }
        self.conn.last_rowid = rid
        self.conn.changes_count = 1
      } else if up.has_prefix("UPDATE") || up.has_prefix("DELETE") {
        let st = self.conn.db.prepare(trimmed) catch {
          e => raise @caps_db.DbError::PrepareFailed("\{e}")
        }
        defer st.close()
        st.bind(self.bindings) catch {
          e => raise @caps_db.DbError::BindFailed("\{e}")
        }
        let chg = st.execute_update_delete() catch {
          e => raise @caps_db.DbError::StepFailed("\{e}")
        }
        self.conn.changes_count = chg
      } else if self.bindings.is_empty() {
        self.conn.db.exec(trimmed) catch {
          e => raise @caps_db.DbError::StepFailed("\{e}")
        }
      } else {
        self.conn.db.exec_params(trimmed, self.bindings) catch {
          e => raise @caps_db.DbError::StepFailed("\{e}")
        }
      }
      self.cached_rows = Some([])
    }
  }
  match self.cached_rows {
    Some(rows) =>
      if self.cursor < rows.length() {
        let row = rows[self.cursor]
        self.cursor = self.cursor + 1
        @caps_db.StepResult::Row(row)
      } else {
        @caps_db.StepResult::Done
      }
    None => @caps_db.StepResult::Done
  }
}

///|
pub impl @caps_db.PreparedStmt for AndroidSqliteStmt with fn rows(self) {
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
pub impl @caps_db.PreparedStmt for AndroidSqliteStmt with fn reset(self) {
  self.cursor = 0
  self.cached_rows = None
}

///|
pub impl @caps_db.PreparedStmt for AndroidSqliteStmt with fn finalize(self) {
  self.finalized = true
}

///|
pub extend AndroidSqliteDriver with @caps_db.SqliteDriver::{driver_name, open}

///|
pub extend AndroidSqliteConn with @caps_db.SqliteConn::{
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
pub extend AndroidSqliteStmt with @caps_db.PreparedStmt::{
  bind,
  bind_all,
  step,
  rows,
  reset,
  finalize,
}

///|
pub fn android_data_dir(
  activity : @AndroidApp.Activity,
  app_id : String,
) -> String {
  let base = activity.as_context().files_dir().absolute_path()
  let dir = "\{base}/\{app_id}"
  ignore(android_fs_ensure_dir(dir))
  dir
}

///|
pub fn android_fs_ensure_dir(path : String) -> Bool {
  if !@JniRuntime.is_android() {
    return false
  }
  let f = @JavaIo.File::new_string(None, path)
  if f.exists() {
    f.is_directory()
  } else {
    f.mkdirs()
  }
}

///|
pub fn android_fs_read_at(
  path : String,
  offset : Int64,
  max : Int32,
) -> Result[(Bytes, Int64), String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  if offset < 0L || max < 0 {
    return Err("negative offset or length")
  }
  let f = @JavaIo.File::new_string(None, path)
  if !f.exists() {
    return Err("not found")
  }
  if f.is_directory() {
    return Err("is a directory")
  }
  try {
    let raf = @JavaIo.RandomAccessFile::new_string_string(path, "r")
    defer (raf.close() catch { _ => () })
    let total = raf.length().max(0L)
    if max == 0 || offset >= total {
      return Ok((b"", total))
    }
    raf.seek(offset)
    let avail = total - offset
    let want = if max.to_int64() < avail { max } else { avail.to_int() }
    let buf = match @JniRuntime.JByteArray::make(want) {
      Some(b) => b
      None => return Err("failed to allocate byte array")
    }
    let mut got = 0
    while got < want {
      let n = raf.read_array_byte_int_int(buf, got, want - got)
      if n <= 0 {
        break
      }
      got += n
    }
    let slice = if got <= 0 { b"" } else { buf.clamped_view(start=0, end=got) }
    Ok((slice, total))
  } catch {
    e => Err("\{e}")
  }
}

///|
pub fn android_fs_read_all(path : String) -> Result[Bytes, String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  let f = @JavaIo.File::new_string(None, path)
  if !f.exists() {
    return Err("not found")
  }
  if f.is_directory() {
    return Err("is a directory")
  }
  try {
    let fis = @JavaIo.FileInputStream::new_string(path)
    defer (fis.close() catch { _ => () })
    let jbytes = fis.read_all_bytes()
    Ok(jbytes.to_bytes())
  } catch {
    e => Err("\{e}")
  }
}

///|
pub fn android_fs_write_all(
  path : String,
  data : Bytes,
) -> Result[Unit, String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  match path.rev_find("/") {
    Some(idx) if idx > 0 => ignore(android_fs_ensure_dir(path[:idx].to_owned()))
    _ => ()
  }
  try {
    let fos = @JavaIo.FileOutputStream::new_string(path)
    defer (fos.close() catch { _ => () })
    let arr = @JniRuntime.JByteArray::of_bytes(data[:])
    fos.write(arr)
    Ok(())
  } catch {
    e => Err("\{e}")
  }
}

///|
pub fn android_fs_stat(path : String) -> (Bool, Int64, Int64)? {
  if !@JniRuntime.is_android() {
    return None
  }
  let f = @JavaIo.File::new_string(None, path)
  if !f.exists() {
    return None
  }
  Some((f.is_directory(), f.length(), f.last_modified()))
}

///|
pub fn android_fs_list(path : String) -> Result[Array[(String, Bool)], String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  let f = @JavaIo.File::new_string(None, path)
  if !f.exists() {
    return Err("not found")
  }
  if !f.is_directory() {
    return Err("not a directory")
  }
  let out : Array[(String, Bool)] = []
  match f.list_files() {
    Some(files) => {
      let n = files.length()
      for i in 0..<n {
        match files.get(i) {
          Some(child) => out.push((child.name(), child.is_directory()))
          None => ()
        }
      }
    }
    None => ()
  }
  Ok(out)
}

///|
pub fn android_fs_remove(
  path : String,
  recursive : Bool,
) -> Result[Unit, String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  let f = @JavaIo.File::new_string(None, path)
  if !f.exists() {
    return Err("not found")
  }
  if f.is_directory() && recursive {
    match f.list_files() {
      Some(files) =>
        for i in 0..<files.length() {
          match files.get(i) {
            Some(child) =>
              ignore(android_fs_remove(child.absolute_path(), true))
            None => ()
          }
        }
      None => ()
    }
  }
  if f.delete() {
    Ok(())
  } else {
    Err("remove failed")
  }
}

///|
pub fn android_fs_rename(src : String, dst : String) -> Result[Unit, String] {
  if !@JniRuntime.is_android() {
    return Err("unavailable")
  }
  let sf = @JavaIo.File::new_string(None, src)
  if !sf.exists() {
    return Err("not found")
  }
  match dst.rev_find("/") {
    Some(idx) if idx > 0 => ignore(android_fs_ensure_dir(dst[:idx].to_owned()))
    _ => ()
  }
  let df = @JavaIo.File::new_string(None, dst)
  if sf.rename_to(df) {
    Ok(())
  } else {
    Err("rename failed")
  }
}
