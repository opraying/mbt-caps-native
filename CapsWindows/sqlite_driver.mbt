///|
/// Pure-MoonBit Windows SQLite3 driver over `opraying/win32/Winsqlite` (lazy
/// `System32\winsqlite3.dll`, with macOS/POSIX `dlopen` test fallback) +
/// Win32 Fileapi disk FS helpers.

///|
pub(all) struct WindowsSqliteDriver {
  _pad : Int32
}

///|
pub fn WindowsSqliteDriver::new() -> WindowsSqliteDriver {
  { _pad: 0, }
}

///|
pub struct WindowsSqliteConn {
  db : @Winsqlite.Database
  priv mut closed : Bool
}

///|
pub struct WindowsSqliteStmt {
  conn : WindowsSqliteConn
  stmt : @Winsqlite.Statement
  mut finalized : Bool
}

///|
fn map_win_sqlite_err(code : Int32, msg : String) -> @caps_db.DbError {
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
pub fn windows_sqlite_version() -> String {
  @Winsqlite.sqlite_version()
}

///|
pub impl @caps_db.SqliteDriver for WindowsSqliteDriver with fn driver_name(_) {
  "windows-winsqlite3"
}

///|
pub impl @caps_db.SqliteDriver for WindowsSqliteDriver with fn open(
  _,
  path,
  options~,
) {
  if !@Winsqlite.is_available() {
    raise @caps_db.DbError::OpenFailed("winsqlite3.dll unavailable")
  }
  let db = if options.read_only {
    @Winsqlite.Database::open_readonly(path) catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else if path == ":memory:" {
    @Winsqlite.Database::open_memory() catch {
      e => raise @caps_db.DbError::OpenFailed("\{e}")
    }
  } else {
    @Winsqlite.Database::open(path) catch {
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
  WindowsSqliteConn::{ db, closed: false, }
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn prepare(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  let stmt = self.db.prepare(sql) catch {
    @Winsqlite.SqliteError(message~, ..) =>
      raise @caps_db.DbError::PrepareFailed(message)
  }
  WindowsSqliteStmt::{ conn: self, stmt, finalized: false, }
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn exec(self, sql) {
  if self.closed {
    raise @caps_db.DbError::Closed("sqlite connection closed")
  }
  match @caps_db.check_sql_authorizer(sql) {
    Ok(_) => ()
    Err(e) => raise @caps_db.DbError::AuthorizerDenied(e)
  }
  self.db.exec(sql) catch {
    @Winsqlite.SqliteError(code~, message~) =>
      raise map_win_sqlite_err(code, message)
  }
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn changes(self) {
  if self.closed {
    0
  } else {
    self.db.changes()
  }
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn last_insert_rowid(
  self,
) {
  if self.closed {
    0L
  } else {
    self.db.last_insert_rowid()
  }
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn begin_savepoint(
  self,
  name,
) {
  self.exec("SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn release_savepoint(
  self,
  name,
) {
  self.exec("RELEASE SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn rollback_to_savepoint(
  self,
  name,
) {
  self.exec("ROLLBACK TO SAVEPOINT \{name};")
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn user_version(self) {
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
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn set_user_version(
  self,
  version,
) {
  self.exec("PRAGMA user_version = \{version};")
}

///|
pub impl @caps_db.SqliteConn for WindowsSqliteConn with fn close(self) {
  if !self.closed {
    self.closed = true
    self.db.close() catch {
      _ => ()
    }
  }
}

///|
pub impl @caps_db.PreparedStmt for WindowsSqliteStmt with fn bind(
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
        @Winsqlite.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Int64(v) =>
      self.stmt.bind_int64(index, v) catch {
        @Winsqlite.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Float64(v) =>
      self.stmt.bind_double(index, v) catch {
        @Winsqlite.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Text(s) =>
      self.stmt.bind_text(index, s) catch {
        @Winsqlite.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
    Blob(b) =>
      self.stmt.bind_blob(index, b) catch {
        @Winsqlite.SqliteError(message~, ..) =>
          raise @caps_db.DbError::BindFailed(message)
      }
  }
}

///|
pub impl @caps_db.PreparedStmt for WindowsSqliteStmt with fn bind_all(
  self,
  values,
) {
  for i in 0..<values.length() {
    self.bind(i + 1, values[i])
  }
}

///|
pub impl @caps_db.PreparedStmt for WindowsSqliteStmt with fn step(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  ignore(self.conn)
  let has_row = self.stmt.step() catch {
    @Winsqlite.SqliteError(code~, message~) =>
      raise map_win_sqlite_err(code, message)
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
    let v : @caps_db.SqlValue = if cty == @Winsqlite.SQLITE_INTEGER {
      @caps_db.SqlValue::Int64(self.stmt.column_int64(i))
    } else if cty == @Winsqlite.SQLITE_FLOAT {
      @caps_db.SqlValue::Float64(self.stmt.column_double(i))
    } else if cty == @Winsqlite.SQLITE_TEXT {
      @caps_db.SqlValue::Text(self.stmt.column_text(i))
    } else if cty == @Winsqlite.SQLITE_BLOB {
      @caps_db.SqlValue::Blob(self.stmt.column_blob(i))
    } else {
      @caps_db.SqlValue::Null
    }
    vals.push(v)
  }
  @caps_db.StepResult::Row({ columns: cols, values: vals, })
}

///|
pub impl @caps_db.PreparedStmt for WindowsSqliteStmt with fn rows(self) {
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
pub impl @caps_db.PreparedStmt for WindowsSqliteStmt with fn reset(self) {
  if self.finalized {
    raise @caps_db.DbError::Closed("statement finalized")
  }
  self.stmt.reset() catch {
    @Winsqlite.SqliteError(code~, message~) =>
      raise map_win_sqlite_err(code, message)
  }
}

///|
pub impl @caps_db.PreparedStmt for WindowsSqliteStmt with fn finalize(self) {
  if !self.finalized {
    self.finalized = true
    self.stmt.finalize() catch {
      _ => ()
    }
  }
}

///|
pub extend WindowsSqliteDriver with @caps_db.SqliteDriver::{driver_name, open}

///|
pub extend WindowsSqliteConn with @caps_db.SqliteConn::{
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
pub extend WindowsSqliteStmt with @caps_db.PreparedStmt::{
  bind,
  bind_all,
  step,
  rows,
  reset,
  finalize,
}

///|
pub fn windows_data_dir(app_id : String) -> String {
  let base = match @env.get_env_var("CAPS_DATA_DIR") {
    Some(d) if d != "" => d
    _ =>
      match @env.get_env_var("LOCALAPPDATA") {
        Some(d) if d != "" => d
        _ => "."
      }
  }
  let dir = "\{base}/\{app_id}"
  ignore(win_fs_ensure_dir(dir))
  dir
}

///|
pub fn win_fs_ensure_dir(path : String) -> Bool {
  if path == "" {
    return false
  }
  let norm = path.replace(old="/", new="\\")
  let parts = norm.split("\\")
  let cur = StringBuilder()
  let mut first = true
  for p in parts {
    if p == "" {
      continue
    }
    if !first {
      cur.write_char('\\')
    }
    first = false
    cur.write_view(p)
    let sub = cur.to_string()
    if !sub.has_suffix(":") {
      @Fileapi.create_directory(sub) catch {
        _ => ()
      }
    }
  }
  true
}

///|
pub fn win_fs_read_at(
  path : String,
  offset : Int64,
  max : Int32,
) -> Result[(Bytes, Int64), String] {
  if offset < 0L || max < 0 {
    return Err("negative offset or length")
  }
  let win_path = path.replace(old="/", new="\\")
  let attrs = @Fileapi.file_attributes(win_path)
  if attrs == 0xFFFFFFFFU {
    return Err("not found")
  }
  if (attrs & 0x10U) != 0U {
    return Err("is a directory")
  }
  try {
    let h = @Fileapi.create_file_owned(win_path, 0x80000000U, 7U, 3U, 0x80U)
    defer ignore(h.close())
    let total = @Fileapi.get_file_size_ex(h).max(0L)
    if max == 0 || offset >= total {
      return Ok((b"", total))
    }
    ignore(@Fileapi.set_file_pointer_ex(h, offset, 0U))
    let avail = total - offset
    let want = if max.to_int64() < avail { max } else { avail.to_int() }
    let bytes = @Fileapi.read_handle(h.raw(), want)
    Ok((bytes, total))
  } catch {
    _ => Err("read_at failed")
  }
}

///|
pub fn win_fs_read_all(path : String) -> Result[Bytes, String] {
  let win_path = path.replace(old="/", new="\\")
  if !@Fileapi.file_exists(win_path) {
    return Err("not found")
  }
  Ok(@Fileapi.read_file_bytes(win_path)) catch {
    _ => Err("read failed")
  }
}

///|
pub fn win_fs_write_all(path : String, data : Bytes) -> Result[Unit, String] {
  let win_path = path.replace(old="/", new="\\")
  match win_path.rev_find("\\") {
    Some(idx) if idx > 0 => ignore(win_fs_ensure_dir(win_path[:idx].to_owned()))
    _ => ()
  }
  try {
    @Fileapi.write_file_bytes(win_path, data)
    Ok(())
  } catch {
    _ => Err("write failed")
  }
}

///|
pub fn win_fs_stat(path : String) -> (Bool, Int64, Int64)? {
  let win_path = path.replace(old="/", new="\\")
  let meta = @Fileapi.file_attribute_data(win_path) catch { _ => return None }
  let size = if meta.is_dir {
    0L
  } else if meta.size > 0x7FFFFFFFFFFFFFFFUL {
    0x7FFFFFFFFFFFFFFFL
  } else {
    meta.size.reinterpret_as_int64()
  }
  Some((meta.is_dir, size, meta.last_write_unix_ms()))
}

///|
pub fn win_fs_list(path : String) -> Result[Array[(String, Bool)], String] {
  let win_path = path.replace(old="/", new="\\")
  let attrs = @Fileapi.file_attributes(win_path)
  if attrs == 0xFFFFFFFFU {
    return Err("not found")
  }
  if (attrs & @Fileapi.FILE_ATTRIBUTE_DIRECTORY) == 0U {
    return Err("not a directory")
  }
  let entries = @Fileapi.read_dir(win_path) catch {
    _ => return Err("list failed")
  }
  Ok(entries.map(fn(e) { (e.name, e.is_dir) }))
}

///|
pub fn win_fs_remove(path : String, recursive : Bool) -> Result[Unit, String] {
  let win_path = path.replace(old="/", new="\\")
  let attrs = @Fileapi.file_attributes(win_path)
  if attrs == 0xFFFFFFFFU {
    return Err("not found")
  }
  if (attrs & @Fileapi.FILE_ATTRIBUTE_DIRECTORY) != 0U {
    if recursive && (attrs & @Fileapi.FILE_ATTRIBUTE_REPARSE_POINT) == 0U {
      let entries = @Fileapi.read_dir(win_path) catch {
        _ => return Err("remove failed")
      }
      for entry in entries {
        match win_fs_remove(win_path + "\\" + entry.name, true) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    }
    @Fileapi.remove_directory(win_path) catch {
      _ => return Err("remove failed")
    }
  } else {
    @Fileapi.delete_file(win_path) catch {
      _ => return Err("remove failed")
    }
  }
  Ok(())
}

///|
pub fn win_fs_rename(src : String, dst : String) -> Result[Unit, String] {
  if src == "" || dst == "" {
    return Err("invalid path")
  }
  let src_win = src.replace(old="/", new="\\")
  let dst_win = dst.replace(old="/", new="\\")
  let attrs = @Fileapi.file_attributes(src_win)
  if attrs == 0xFFFFFFFFU {
    return Err("not found")
  }
  match dst_win.rev_find("\\") {
    Some(idx) if idx > 0 => ignore(win_fs_ensure_dir(dst_win[:idx].to_owned()))
    _ => ()
  }
  let flags = if (attrs & @Fileapi.FILE_ATTRIBUTE_DIRECTORY) != 0U {
    0U
  } else {
    @Winbase.MOVEFILE_REPLACE_EXISTING | @Winbase.MOVEFILE_COPY_ALLOWED
  }
  @Winbase.move_file_ex(src_win, dst_win, flags~) catch {
    _ => return Err("rename failed")
  }
  Ok(())
}

///|
#cfg(platform="windows")
pub fn win_start_window_drag(hwnd : UInt64) -> Unit {
  if hwnd != 0UL {
    ignore(@Winuser.release_capture())
    ignore(@Winuser.send_message_w(hwnd, 0x00A1U, 2UL, 0L))
  }
}

///|
#cfg(not(platform="windows"))
pub fn win_start_window_drag(hwnd : UInt64) -> Unit {
  ignore(hwnd)
}

///|
pub fn apply_windows_dwm_chrome(
  hwnd : UInt64,
  titlebar_style : String,
  window_chrome : String?,
  window_material : String?,
  transparent : Bool,
  dark_mode : Bool,
) -> Unit {
  if hwnd == 0UL {
    return
  }
  ignore(@Dwmapi.set_immersive_dark_mode(hwnd, dark_mode))
  ignore(@Dwmapi.set_window_corner_preference(hwnd, @Dwmapi.DWMWCP_ROUND))
  let backdrop = match window_material {
    Some("hud") | Some("popover") | Some("menu") | Some("under-window") =>
      @Dwmapi.DWMSBT_TRANSIENTWINDOW
    Some("sidebar") => @Dwmapi.DWMSBT_MAINWINDOW
    Some(_) => @Dwmapi.DWMSBT_MAINWINDOW
    None =>
      match window_chrome {
        Some("glass") | Some("glass-hud") | Some("glass-popover") =>
          @Dwmapi.DWMSBT_TRANSIENTWINDOW
        Some("macos") | Some("glass-sidebar") => @Dwmapi.DWMSBT_MAINWINDOW
        _ => @Dwmapi.DWMSBT_AUTO
      }
  }
  ignore(@Dwmapi.set_system_backdrop(hwnd, backdrop))
  if transparent ||
    titlebar_style == "hidden" ||
    titlebar_style == "transparent" {
    ignore(@Dwmapi.extend_frame_into_client_area_margins(hwnd, -1, -1, -1, -1))
  }
}

///|
#cfg(platform="windows")
pub fn win_control_window(hwnd : UInt64, action : String) -> Unit {
  if hwnd == 0UL {
    return
  }
  match action {
    "minimize" => ignore(@Winuser.show_window(hwnd, 6))
    "maximize" => ignore(@Winuser.show_window(hwnd, 3))
    "close" => ignore(@Winuser.destroy_window(hwnd))
    _ => ()
  }
}

///|
#cfg(not(platform="windows"))
pub fn win_control_window(hwnd : UInt64, action : String) -> Unit {
  ignore(hwnd)
  ignore(action)
}
