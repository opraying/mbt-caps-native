///|
/// Windows Store, Diagnostics, Compliance, Extensions, and Recorder drivers
/// over `opraying/win32` (`Fileapi`, `Sysinfoapi`, `Bcrypt`, `Win32Runtime`)
/// with deterministic host-safe fallbacks when headless or on non-Windows hosts.

///|
fn win_local_app_data_dir(app_id : String) -> String {
  let base = match @env.get_env_var("LOCALAPPDATA") {
    Some(d) if d != "" => d
    _ =>
      match @env.get_env_var("APPDATA") {
        Some(d) if d != "" => d
        _ => "C:\\ProgramData"
      }
  }
  let clean_app = if app_id.trim().to_owned() == "" { "app" } else { app_id }
  let sep = if base.has_suffix("\\") || base.has_suffix("/") {
    ""
  } else {
    "\\"
  }
  "\{base}\{sep}\{clean_app}"
}

///|
fn win_sanitize_path_component(raw : String) -> String {
  let sb = StringBuilder()
  for c in raw {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.' {
      sb.write_char(c)
    } else {
      sb.write_char('_')
    }
  }
  let s = sb.to_string()
  if s == "" {
    "default"
  } else {
    s
  }
}

///|
fn win_is_safe_rel_path(rel_path : String) -> Bool {
  let trimmed = rel_path.trim().to_owned()
  if trimmed == "" || trimmed.contains("\u0000") || trimmed.contains(":") {
    return false
  }
  if trimmed.has_prefix("/") || trimmed.has_prefix("\\") {
    return false
  }
  for part in trimmed.split("/") {
    if part == ".." {
      return false
    }
  }
  for part in trimmed.split("\\") {
    if part == ".." {
      return false
    }
  }
  true
}

///|
fn win_now_ms() -> Int64 {
  if win_desktop_supported() {
    @Sysinfoapi.tick_ms64().reinterpret_as_int64()
  } else {
    1700000000000L
  }
}
