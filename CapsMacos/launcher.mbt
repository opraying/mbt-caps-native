///|
/// Platform implementation of `opraying/caps` (launcher) (MacosLauncherDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosLauncherDriver {
  headless : Bool
  app_dirs : Array[String]
  fallback : @caps_desktop_io.MemoryLauncherDriver
}

///|
pub fn MacosLauncherDriver::new(
  headless~ : Bool = false,
  app_dirs~ : Array[String] = ["/Applications", "/System/Applications"],
  fallback_apps~ : Array[@caps_desktop_io.InstalledApp] = [],
) -> MacosLauncherDriver {
  {
    headless,
    app_dirs: app_dirs.copy(),
    fallback: @caps_desktop_io.MemoryLauncherDriver::new(apps=fallback_apps),
  }
}

///|
pub extend MacosLauncherDriver with @caps_desktop_io.LauncherDriver::{
  is_supported,
  list_installed_apps,
  launch_app,
  frontmost_app,
}

///|
pub impl @caps_desktop_io.LauncherDriver for MacosLauncherDriver with fn is_supported(
  self,
) {
  !self.headless
}

///|
pub impl @caps_desktop_io.LauncherDriver for MacosLauncherDriver with fn list_installed_apps(
  self,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::list_installed_apps(self.fallback)
  }
  let fm = @Foundation.NSFileManager::default()
  let out : Array[@caps_desktop_io.InstalledApp] = []
  let seen : Map[String, Bool] = Map([])
  for dir in self.app_dirs {
    let dir_url = @Foundation.NSURL::file_url_with_path_is_directory(dir, true)
    let entries : Array[@Foundation.NSURL] = (fm.contents_of_directory_at_url(
      dir_url,
      options=@Objc2Runtime.Bitflags::empty(),
    ) catch {
      _ => continue
    }).to_array()
    for entry_url in entries {
      let path = match entry_url.path() {
        Some(p) if p.has_suffix(".app") => p
        _ => continue
      }
      if seen.contains(path) {
        continue
      }
      seen.set(path, true)
      let fallback_name = macos_basename_without_app_suffix(path)
      let (id, name, version, icon_path) = match
        @Foundation.NSBundle::bundle_with_url(entry_url) {
        Some(bundle) => {
          let bid = bundle.bundle_id().unwrap_or(path)
          let bname = bundle.name_string().unwrap_or(fallback_name)
          let bver = match bundle.short_version() {
            Some(v) if v != "" => v
            _ => bundle.build_version().unwrap_or("")
          }
          let icon = bundle.path_for_resource_string("AppIcon", of_type="icns")
          (bid, bname, bver, icon)
        }
        None => (path, fallback_name, "", None)
      }
      out.push(
        @caps_desktop_io.InstalledApp::new(id, name, path, version~, icon_path~),
      )
    }
  }
  out
}

///|
pub impl @caps_desktop_io.LauncherDriver for MacosLauncherDriver with fn launch_app(
  self,
  target,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::launch_app(self.fallback, target)
  }
  let ws = @AppKit.NSWorkspace::shared_workspace()
  let app_url : @Foundation.NSURL? = if target.has_prefix("/") {
    Some(@Foundation.NSURL::file_url_with_path(target))
  } else {
    match ws.url_for_application_with_bundle_identifier(target) {
      Some(u) => Some(u)
      None => {
        let mut found : @Foundation.NSURL? = None
        let needle = target.to_lower()
        for app in @caps_desktop_io.LauncherDriver::list_installed_apps(self) {
          if app.id == target ||
            app.name.to_lower() == needle ||
            app.path == target {
            found = Some(@Foundation.NSURL::file_url_with_path(app.path))
            break
          }
        }
        found
      }
    }
  }
  match app_url {
    None => Err("application not found: \{target}")
    Some(url) => {
      let cfg = @AppKit.NSWorkspaceOpenConfiguration::configuration()
      ws.open_application_at_url(url, configuration=cfg, completion_handler=fn(
        _running,
        _err,
      ) {
        ()
      })
      Ok(())
    }
  }
}

///|
pub impl @caps_desktop_io.LauncherDriver for MacosLauncherDriver with fn frontmost_app(
  self,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::frontmost_app(self.fallback)
  }
  match @AppKit.NSWorkspace::shared_workspace().frontmost_application() {
    None => None
    Some(app) => {
      let id = app.bundle_identifier().unwrap_or("")
      let name = app.localized_name().unwrap_or(id)
      let pid = app.process_identifier()
      Some(@caps_desktop_io.FrontmostApp::new(id, name, pid))
    }
  }
}
