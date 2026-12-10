///|
/// Platform implementation of `opraying/caps` (shell_ops) (LinuxShellOpsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxShellOpsDriver {
  headless : Bool
}

///|
pub fn LinuxShellOpsDriver::new(
  headless~ : Bool = false,
) -> LinuxShellOpsDriver {
  { headless, }
}

///|
fn linux_parent_dir(path : String) -> String {
  let mut last = -1
  for i = 0; i < path.length(); i = i + 1 {
    if path[i] == '/' {
      last = i
    }
  }
  if last <= 0 {
    "/"
  } else {
    path[:last].to_owned()
  }
}

///|
fn linux_path_to_uri(path : String) -> String {
  if path.contains("://") {
    path
  } else {
    "file://" + path
  }
}

///|
pub impl @caps_desktop_io.ShellOpsDriver for LinuxShellOpsDriver with fn is_supported(
  self,
) {
  !self.headless
}

///|
pub impl @caps_desktop_io.ShellOpsDriver for LinuxShellOpsDriver with fn reveal_path(
  self,
  path,
) {
  if self.headless {
    return Err("shell ops unavailable in headless mode")
  }
  let dir_uri = linux_path_to_uri(linux_parent_dir(path))
  try {
    if @Gio.AppInfo::launch_default_for_uri(dir_uri) {
      Ok(())
    } else {
      Err("failed to reveal path: \{path}")
    }
  } catch {
    err => Err("reveal_path failed: \{err}")
  }
}

///|
pub impl @caps_desktop_io.ShellOpsDriver for LinuxShellOpsDriver with fn move_to_trash(
  self,
  path,
) {
  if self.headless {
    return Err("shell ops unavailable in headless mode")
  }
  try {
    let file = @Gio.File::new_for_path(path)
    if file.trash() {
      Ok(())
    } else {
      Err("move_to_trash returned false for \{path}")
    }
  } catch {
    err => Err("move_to_trash failed: \{err}")
  }
}

///|
pub impl @caps_desktop_io.ShellOpsDriver for LinuxShellOpsDriver with fn open_with_default(
  self,
  path,
) {
  if self.headless {
    return Err("shell ops unavailable in headless mode")
  }
  try {
    if @Gio.AppInfo::launch_default_for_uri(linux_path_to_uri(path)) {
      Ok(())
    } else {
      Err("open_with_default returned false for \{path}")
    }
  } catch {
    err => Err("open_with_default failed: \{err}")
  }
}

///|
/// Native Linux `libnotify` (`Notify`) notification driver with lazy init and
/// graceful headless/non-daemon fallback.
