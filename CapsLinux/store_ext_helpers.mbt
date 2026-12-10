///|
/// Linux Store, Diagnostics, Compliance, Extensions, Recorder, and XDG Desktop
/// Launcher drivers over `opraying/linux` (`GLib`, `Gio`) and the UI driver
/// filesystem helpers, with deterministic host-safe fallbacks when headless or
/// running on non-Linux hosts.

///|
fn linux_xdg_state_dir(app_id : String) -> String {
  let clean_app = if app_id.trim().to_owned() == "" { "app" } else { app_id }
  let base = match @env.get_env_var("XDG_STATE_HOME") {
    Some(d) if d != "" => d
    _ =>
      match @env.get_env_var("HOME") {
        Some(h) if h != "" => "\{h}/.local/state"
        _ => "/tmp"
      }
  }
  let sep = if base.has_suffix("/") { "" } else { "/" }
  "\{base}\{sep}\{clean_app}"
}

///|
fn linux_xdg_data_base(app_id : String) -> String {
  let clean_app = if app_id.trim().to_owned() == "" { "app" } else { app_id }
  let base = match @env.get_env_var("XDG_DATA_HOME") {
    Some(d) if d != "" => d
    _ =>
      match @env.get_env_var("HOME") {
        Some(h) if h != "" => "\{h}/.local/share"
        _ => "/tmp"
      }
  }
  let sep = if base.has_suffix("/") { "" } else { "/" }
  "\{base}\{sep}\{clean_app}"
}

///|
fn linux_sanitize_component(raw : String) -> String {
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
fn linux_is_safe_rel_path(rel_path : String) -> Bool {
  let trimmed = rel_path.trim().to_owned()
  if trimmed == "" || trimmed.contains("\u0000") {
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
fn linux_now_ms() -> Int64 {
  if linux_ecosystem_native_host() {
    @GLib.get_real_time() / 1000L
  } else {
    1700000000000L
  }
}
