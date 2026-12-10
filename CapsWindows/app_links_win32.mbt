///|
/// Windows desktop `SingleInstanceDriver` (`CreateMutexW` + `ERROR_ALREADY_EXISTS`)
/// and `LoginItemDriver` (`HKCU\Software\Microsoft\Windows\CurrentVersion\Run`
/// + `GetModuleFileNameW`).

///|
#cfg(platform="windows")
extern "C" fn win32_get_last_error() -> UInt32 = "GetLastError"

///|
#cfg(not(platform="windows"))
fn win32_get_last_error() -> UInt32 {
  0U
}

///|
#cfg(platform="windows")
#borrow(buf)
extern "C" fn win32_get_module_file_name_w(
  hmodule : UInt64,
  buf : Bytes,
  size_chars : UInt32,
) -> UInt32 = "GetModuleFileNameW"

///|
#cfg(not(platform="windows"))
fn win32_get_module_file_name_w(
  _hmodule : UInt64,
  _buf : Bytes,
  _size_chars : UInt32,
) -> UInt32 {
  0U
}

///|
fn win_current_exe_path() -> String {
  let buf = Bytes::make(2048, b'\x00')
  let n = win32_get_module_file_name_w(0UL, buf, 1024U)
  if n == 0U {
    return ""
  }
  let sb = StringBuilder()
  let count = n.reinterpret_as_int().min(1024)
  for i in 0..<count {
    let lo = buf[i * 2].to_int()
    let hi = buf[i * 2 + 1].to_int()
    let cu = lo | (hi << 8)
    if cu == 0 {
      break
    }
    match cu.to_char() {
      Some(c) => sb.write_char(c)
      None => ()
    }
  }
  sb.to_string()
}

///|
fn win_sanitize_single_id(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' ||
      ch == '.' {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  let s = sb.to_string()
  if s == "" {
    "app"
  } else {
    s
  }
}

///|
pub struct WindowsSingleInstanceDriver {
  priv mem : @caps_app_links.MemorySingleInstanceDriver?
  priv handles : Map[String, @Win32Runtime.OwnedHandle]
}

///|
pub fn WindowsSingleInstanceDriver::new(
  headless~ : Bool = false,
) -> WindowsSingleInstanceDriver {
  let mem = if headless {
    Some(@caps_app_links.MemorySingleInstanceDriver::new())
  } else {
    None
  }
  { mem, handles: Map([]), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WindowsSingleInstanceDriver with fn try_acquire_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.SingleInstanceDriver::try_acquire_lock(m, app_id)
    None => ()
  }
  if !win_desktop_supported() || self.handles.contains(app_id) {
    return false
  }
  let name = "Local\\CapsSingleInstance_\{win_sanitize_single_id(app_id)}"
  let h = @Synchapi.create_mutex(true, name~) catch { _ => return false }
  // ERROR_ALREADY_EXISTS == 183
  if win32_get_last_error() == 183U {
    return false
  }
  self.handles.set(app_id, h)
  true
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WindowsSingleInstanceDriver with fn send_to_primary(
  self,
  app_id,
  payload,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.SingleInstanceDriver::send_to_primary(
        m, app_id, payload,
      )
    None => ()
  }
  if !win_desktop_supported() {
    return Err("Windows single-instance IPC requires a Windows host")
  }
  let clean = win_sanitize_single_id(app_id)
  let dir = win_analytics_state_dir(clean)
  let inbox = win_media_join_path(dir, "second_instance.json")
  let args_json : Array[Json] = []
  for a in payload.args {
    args_json.push(Json::string(a))
  }
  let obj : Map[String, Json] = Map([])
  obj.set("args", Json::array(args_json))
  obj.set("cwd", Json::string(payload.cwd))
  match payload.activation_token {
    Some(tok) => obj.set("activation_token", Json::string(tok))
    None => ()
  }
  match win_fs_write_all(inbox, @utf8.encode(Json::object(obj).stringify())) {
    Ok(_) => Ok(())
    Err(e) => Err("failed to deliver Windows second-instance payload: \{e}")
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WindowsSingleInstanceDriver with fn release_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => {
      @caps_app_links.SingleInstanceDriver::release_lock(m, app_id)
      return
    }
    None => ()
  }
  match self.handles.get(app_id) {
    Some(h) => {
      self.handles.remove(app_id)
      @Synchapi.release_mutex(h) catch {
        _ => ()
      }
    }
    None => ()
  }
}

///|
const WIN_RUN_SUBKEY : String = "Software\\Microsoft\\Windows\\CurrentVersion\\Run"

///|
pub struct WindowsLoginItemDriver {
  priv mem : @caps_app_links.MemoryLoginItemDriver?
}

///|
pub fn WindowsLoginItemDriver::new(
  headless~ : Bool = false,
) -> WindowsLoginItemDriver {
  let mem = if headless {
    Some(@caps_app_links.MemoryLoginItemDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_app_links.LoginItemDriver for WindowsLoginItemDriver with fn is_enabled(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => return @caps_app_links.LoginItemDriver::is_enabled(m, app_id)
    None => ()
  }
  if !win_desktop_supported() {
    return false
  }
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, WIN_RUN_SUBKEY)
    let val = @Winreg.reg_get_string(rk, app_id)
    val.trim().to_owned() != ""
  } catch {
    _ => false
  }
}

///|
pub impl @caps_app_links.LoginItemDriver for WindowsLoginItemDriver with fn set_enabled(
  self,
  app_id,
  enabled,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.LoginItemDriver::set_enabled(m, app_id, enabled)
    None => ()
  }
  if !win_desktop_supported() {
    return Err("Windows HKCU Run login item requires a Windows host")
  }
  if !enabled {
    try {
      let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, WIN_RUN_SUBKEY)
      @Winreg.reg_delete_value(rk, app_id)
      Ok(())
    } catch {
      _ => Ok(())
    }
  } else {
    let exe = win_current_exe_path()
    if exe == "" {
      return Err("GetModuleFileNameW returned empty executable path")
    }
    try {
      let rk = @Winreg.reg_create_key(WIN_HKEY_CURRENT_USER, WIN_RUN_SUBKEY)
      @Winreg.reg_set_string(rk, app_id, "\"\{exe}\"")
      Ok(())
    } catch {
      e => Err("Windows HKCU Run registry update failed: \{e}")
    }
  }
}
