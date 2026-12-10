///|
/// Linux desktop `SingleInstanceDriver` (POSIX `flock(LOCK_EX | LOCK_NB)` +
/// runtime inbox file) and `LoginItemDriver` (XDG Autostart
/// `<$XDG_CONFIG_HOME or ~/.config>/autostart/<app_id>.desktop`).

///|
#borrow(path_utf8)
extern "C" fn caps_linux_flock_acquire(path_utf8 : Bytes) -> Int32 = "caps_linux_flock_acquire"

///|
extern "C" fn caps_linux_flock_release(fd : Int32) -> Unit = "caps_linux_flock_release"

///|
#cfg(platform="linux")
fn linux_is_host_os() -> Bool {
  true
}

///|
#cfg(not(platform="linux"))
fn linux_is_host_os() -> Bool {
  false
}

///|
fn linux_sanitize_app_id(raw : String) -> String {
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
fn linux_runtime_lock_dir() -> String {
  if linux_is_host_os() {
    let dir = @GLib.get_user_runtime_dir()
    if dir != "" {
      return dir
    }
  }
  "/tmp"
}

///|
fn linux_lock_path(app_id : String) -> String {
  let dir = linux_runtime_lock_dir()
  let sep = if dir.has_suffix("/") { "" } else { "/" }
  "\{dir}\{sep}single-instance-\{linux_sanitize_app_id(app_id)}.lock"
}

///|
fn linux_inbox_path(app_id : String) -> String {
  let dir = linux_runtime_lock_dir()
  let sep = if dir.has_suffix("/") { "" } else { "/" }
  "\{dir}\{sep}single-instance-\{linux_sanitize_app_id(app_id)}.inbox.json"
}

///|
pub struct LinuxSingleInstanceDriver {
  priv mem : @caps_app_links.MemorySingleInstanceDriver?
  priv fds : Map[String, Int32]
}

///|
pub fn LinuxSingleInstanceDriver::new(
  headless~ : Bool = false,
) -> LinuxSingleInstanceDriver {
  let mem = if headless {
    Some(@caps_app_links.MemorySingleInstanceDriver::new())
  } else {
    None
  }
  { mem, fds: Map([]), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for LinuxSingleInstanceDriver with fn try_acquire_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.SingleInstanceDriver::try_acquire_lock(m, app_id)
    None => ()
  }
  if self.fds.contains(app_id) {
    return false
  }
  let path = linux_lock_path(app_id)
  let fd = caps_linux_flock_acquire(@utf8.encode(path))
  if fd < 0 {
    return false
  }
  self.fds.set(app_id, fd)
  true
}

///|
pub impl @caps_app_links.SingleInstanceDriver for LinuxSingleInstanceDriver with fn send_to_primary(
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
  let path = linux_lock_path(app_id)
  // Verify another holder actually owns the flock before posting inbox payload.
  let probe_fd = caps_linux_flock_acquire(@utf8.encode(path))
  if probe_fd >= 0 {
    caps_linux_flock_release(probe_fd)
    return Err("no primary instance holds lock for: \{app_id}")
  }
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
  let inbox = linux_inbox_path(app_id)
  match linux_fs_write_all(inbox, @utf8.encode(Json::object(obj).stringify())) {
    Ok(_) => Ok(())
    Err(e) => Err("failed to write Linux single-instance inbox: \{e}")
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for LinuxSingleInstanceDriver with fn release_lock(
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
  match self.fds.get(app_id) {
    Some(fd) => {
      self.fds.remove(app_id)
      caps_linux_flock_release(fd)
    }
    None => ()
  }
}

///|
pub struct LinuxLoginItemDriver {
  priv mem : @caps_app_links.MemoryLoginItemDriver?
}

///|
pub fn LinuxLoginItemDriver::new(
  headless~ : Bool = false,
) -> LinuxLoginItemDriver {
  let mem = if headless {
    Some(@caps_app_links.MemoryLoginItemDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
fn linux_autostart_desktop_path(app_id : String) -> String? {
  if !linux_is_host_os() {
    return None
  }
  let cfg = @GLib.get_user_config_dir()
  if cfg == "" {
    return None
  }
  let sep = if cfg.has_suffix("/") { "" } else { "/" }
  Some("\{cfg}\{sep}autostart/\{linux_sanitize_app_id(app_id)}.desktop")
}

///|
pub impl @caps_app_links.LoginItemDriver for LinuxLoginItemDriver with fn is_enabled(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => return @caps_app_links.LoginItemDriver::is_enabled(m, app_id)
    None => ()
  }
  let path = match linux_autostart_desktop_path(app_id) {
    Some(p) => p
    None => return false
  }
  match linux_fs_read_all(path) {
    Ok(bytes) => {
      let content = @utf8.decode_lossy(bytes[:])
      !content.contains("Hidden=true")
    }
    Err(_) => false
  }
}

///|
pub impl @caps_app_links.LoginItemDriver for LinuxLoginItemDriver with fn set_enabled(
  self,
  app_id,
  enabled,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.LoginItemDriver::set_enabled(m, app_id, enabled)
    None => ()
  }
  let path = match linux_autostart_desktop_path(app_id) {
    Some(p) => p
    None =>
      return Err("XDG autostart login item is only supported on Linux hosts")
  }
  if !enabled {
    ignore(linux_fs_remove(path))
    return Ok(())
  }
  let exe = @GLib.executable_path().unwrap_or("")
  if exe == "" {
    return Err("unable to resolve executable path for XDG autostart entry")
  }
  let cfg = @GLib.get_user_config_dir()
  let sep = if cfg.has_suffix("/") { "" } else { "/" }
  ignore(linux_fs_ensure_dir("\{cfg}\{sep}autostart"))
  let entry = "[Desktop Entry]\nType=Application\nName=\{app_id}\nExec=\"\{exe}\"\nX-GNOME-Autostart-enabled=true\n"
  match linux_fs_write_all(path, @utf8.encode(entry)) {
    Ok(_) => Ok(())
    Err(e) => Err("failed to write XDG autostart desktop file: \{e}")
  }
}
