///|
/// Platform implementation of `opraying/caps` (notification) (WindowsNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsNotificationDriver {
  active : Map[String, Bool]
  tray_balloon : ((String, String) -> Unit)?
}

///|
pub fn WindowsNotificationDriver::new(
  tray_balloon~ : ((String, String) -> Unit)? = None,
) -> WindowsNotificationDriver {
  { active: Map([]), tray_balloon, }
}

///|
pub extend WindowsNotificationDriver with @caps_desktop_io.NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl @caps_desktop_io.NotificationDriver for WindowsNotificationDriver with fn show(
  self,
  spec,
) {
  self.active.set(spec.id, true)
  match self.tray_balloon {
    Some(f) => f(spec.title, spec.body)
    None => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for WindowsNotificationDriver with fn close(
  self,
  id,
) {
  self.active.remove(id)
}

///|
pub impl @caps_desktop_io.NotificationDriver for WindowsNotificationDriver with fn close_all(
  self,
) {
  self.active.clear()
}

///|
#cfg(platform="windows")
pub fn win_enable_file_drop(hwnd : UInt64) -> Unit {
  if hwnd != 0UL {
    @Shellapi.drag_accept_files(hwnd, 1)
  }
}

///|
#cfg(not(platform="windows"))
pub fn win_enable_file_drop(hwnd : UInt64) -> Unit {
  ignore(hwnd)
}

///|
pub fn win_extract_drop_paths(hdrop : UInt64) -> Array[String] {
  if !win_desktop_supported() || hdrop == 0UL {
    return []
  }
  let count = @Shellapi.try_drag_query_file_w(hdrop, 0xFFFFFFFFU, b"", 0U)
  let out : Array[String] = []
  let n = count.reinterpret_as_int()
  for i in 0..<n {
    let needed = @Shellapi.try_drag_query_file_w(
      hdrop,
      i.reinterpret_as_uint(),
      b"",
      0U,
    ).reinterpret_as_int()
    if needed > 0 && needed < 32768 {
      let cch = needed + 1
      let buf = Bytes::make(cch * 2, b'\x00')
      defer @Win32Runtime.keep_alive(buf)
      let wrote = @Shellapi.try_drag_query_file_w(
        hdrop,
        i.reinterpret_as_uint(),
        buf,
        cch.reinterpret_as_uint(),
      )
      if wrote > 0U {
        out.push(@Win32Runtime.from_wide_cstr(buf))
      }
    }
  }
  out
}

///|
const WIN_APP_PATHS_SUBKEY : String = "SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths"

///|
fn win_strip_exe_suffix(exe_name : String) -> String {
  let lower = exe_name.to_lower()
  if lower.has_suffix(".exe") && exe_name.length() > 4 {
    exe_name[0:exe_name.length() - 4].to_owned()
  } else {
    exe_name
  }
}

///|
fn win_query_app_path_in_hive(root : UInt64, exe_name : String) -> String? {
  if !win_desktop_supported() {
    return None
  }
  let subkey = "\{WIN_APP_PATHS_SUBKEY}\\\{exe_name}"
  try {
    let key = @Winreg.reg_open_key(root, subkey, access=@Winreg.KEY_READ)
    defer (key.close() catch { _ => () })
    let resolved = @Winreg.reg_get_string(key, "")
    if resolved != "" {
      Some(resolved)
    } else {
      None
    }
  } catch {
    _ => None
  }
}

///|
fn win_resolve_app_path(exe_name : String) -> String? {
  match win_query_app_path_in_hive(@Winreg.HKEY_CURRENT_USER, exe_name) {
    Some(p) => Some(p)
    None => win_query_app_path_in_hive(@Winreg.HKEY_LOCAL_MACHINE, exe_name)
  }
}

///|
/// Native Windows application launcher backed by `Winuser::foreground_window`
/// (`GetForegroundWindow`) + `Winuser::get_window_text`, Win32 App Paths
/// registry probing (`Winreg`), and `Shellapi::shell_execute` (`ShellExecuteW`).
