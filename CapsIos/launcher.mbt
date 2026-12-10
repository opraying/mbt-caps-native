///|
/// Platform implementation of `opraying/caps/DesktopIo` `LauncherDriver` on iOS.
/// iOS sandboxes forbid enumerating installed apps or reading frontmost apps;
/// `launch_app` opens registered URL schemes via `UIApplication.shared.openURL`.

///|
pub struct IosLauncherDriver {
  priv headless : Bool
}

///|
pub fn IosLauncherDriver::new(headless~ : Bool = false) -> IosLauncherDriver {
  { headless, }
}

///|
pub impl @caps_desktop_io.LauncherDriver for IosLauncherDriver with fn is_supported(
  self,
) {
  if self.headless {
    return true
  }
  @UIKit.is_uikit_available()
}

///|
pub impl @caps_desktop_io.LauncherDriver for IosLauncherDriver with fn list_installed_apps(
  _self,
) {
  []
}

///|
pub impl @caps_desktop_io.LauncherDriver for IosLauncherDriver with fn launch_app(
  self,
  target,
) {
  if target.trim().to_owned() == "" {
    return Err("iOS launch_app target URL/scheme must not be empty")
  }
  if self.headless {
    return Ok(())
  }
  if !@UIKit.is_uikit_available() {
    return Err("UIKit UIApplication is unavailable on this host")
  }
  let app = match @UIKit.UIApplication::shared_application() {
    Some(a) => a
    None => return Err("UIApplication.shared is unavailable")
  }
  let url = match @Foundation.NSURL::url_with_string(target) {
    Some(u) => u
    None => return Err("invalid URL or scheme for iOS launch_app: \{target}")
  }
  if !app.can_open_url(url) {
    return Err(
      "iOS cannot open URL scheme (missing LSApplicationQueriesSchemes or app not installed): \{target}",
    )
  }
  // openURL:options:completionHandler: is asynchronous; can_open_url above
  // already rejected URLs that cannot open.
  app.open_url_options(url, @Foundation.NSDictionary::new(), fn(_) { () })
  Ok(())
}

///|
pub impl @caps_desktop_io.LauncherDriver for IosLauncherDriver with fn frontmost_app(
  _self,
) {
  None
}
