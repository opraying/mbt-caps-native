///|
/// Platform implementation of `opraying/caps` (launcher) (WindowsLauncherDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsLauncherDriver {
  headless : Bool
  fallback : @caps_desktop_io.MemoryLauncherDriver
  probe_exes : Array[String]
}

///|
pub fn WindowsLauncherDriver::new(
  headless~ : Bool = false,
  fallback_apps~ : Array[@caps_desktop_io.InstalledApp] = [],
  probe_exes~ : Array[String] = [
    "msedge.exe", "chrome.exe", "firefox.exe", "Code.exe", "WindowsTerminal.exe",
    "notepad.exe", "explorer.exe", "powershell.exe",
  ],
) -> WindowsLauncherDriver {
  {
    headless,
    fallback: @caps_desktop_io.MemoryLauncherDriver::new(apps=fallback_apps),
    probe_exes: probe_exes.copy(),
  }
}

///|
pub extend WindowsLauncherDriver with @caps_desktop_io.LauncherDriver::{
  is_supported,
  list_installed_apps,
  launch_app,
  frontmost_app,
}

///|
pub impl @caps_desktop_io.LauncherDriver for WindowsLauncherDriver with fn is_supported(
  self,
) {
  !self.headless && win_desktop_supported()
}

///|
pub impl @caps_desktop_io.LauncherDriver for WindowsLauncherDriver with fn list_installed_apps(
  self,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::list_installed_apps(self.fallback)
  }
  if !win_desktop_supported() {
    return []
  }
  let out : Array[@caps_desktop_io.InstalledApp] = []
  let seen : Map[String, Bool] = Map([])
  for exe in self.probe_exes {
    let resolved = match win_resolve_app_path(exe) {
      Some(p) => Some(p)
      None => {
        let sys_path = "C:\\Windows\\System32\\\{exe}"
        let attrs = @Fileapi.file_attributes(sys_path)
        if attrs != 0xFFFFFFFFU {
          Some(sys_path)
        } else {
          None
        }
      }
    }
    match resolved {
      Some(path) if !seen.contains(exe.to_lower()) => {
        seen.set(exe.to_lower(), true)
        out.push(
          @caps_desktop_io.InstalledApp::new(
            exe.to_lower(),
            win_strip_exe_suffix(exe),
            path,
          ),
        )
      }
      _ => ()
    }
  }
  out
}

///|
pub impl @caps_desktop_io.LauncherDriver for WindowsLauncherDriver with fn launch_app(
  self,
  target,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::launch_app(self.fallback, target)
  }
  if !win_desktop_supported() {
    return Err("Windows app launcher requires Windows runtime")
  }
  let resolved = match win_resolve_app_path(target) {
    Some(p) => p
    None => target
  }
  let code = @Shellapi.shell_execute(
    resolved,
    @Winuser.SW_SHOWNORMAL,
    operation="open",
  )
  if code > 32UL {
    Ok(())
  } else {
    Err("ShellExecuteW failed with code \{code} for \{target}")
  }
}

///|
pub impl @caps_desktop_io.LauncherDriver for WindowsLauncherDriver with fn frontmost_app(
  self,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::frontmost_app(self.fallback)
  }
  if !win_desktop_supported() {
    return None
  }
  let hwnd = @Winuser.foreground_window()
  if hwnd == 0UL {
    return None
  }
  let title = @Winuser.window_text(hwnd)
  let name = if title == "" { "hwnd:\{hwnd}" } else { title }
  Some(
    @caps_desktop_io.FrontmostApp::new(
      "hwnd:\{hwnd}",
      name,
      0,
      window_title=title,
    ),
  )
}
