///|
/// Platform implementation of `opraying/caps/Permissions` (MacosPermissionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosPermissionDriver {
  headless : Bool
  fallback : @caps_permissions.MemoryPermissionDriver
  mut guide_panel : @AppKit.NSWindow?
}

///|
pub fn MacosPermissionDriver::new(
  headless~ : Bool = false,
) -> MacosPermissionDriver {
  {
    headless,
    fallback: @caps_permissions.MemoryPermissionDriver::new(),
    guide_panel: None,
  }
}

///|
fn macos_privacy_settings_url(
  kind : @caps_permissions.PermissionKind,
) -> String {
  let pane = match kind {
    Camera => "Privacy_Camera"
    Microphone => "Privacy_Microphone"
    ScreenRecording => "Privacy_ScreenCapture"
    Accessibility => "Privacy_Accessibility"
    Notifications => "Privacy_Notifications"
    Location => "Privacy_LocationServices"
    Photos => "Privacy_Photos"
    Contacts => "Privacy_Contacts"
  }
  "x-apple.systempreferences:com.apple.preference.security?" + pane
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn check_status(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::check_status(self.fallback, kind)
  }
  match kind {
    ScreenRecording =>
      if @CoreGraphics.cg_preflight_screen_capture_access() {
        @caps_permissions.PermissionStatus::Granted
      } else {
        @caps_permissions.PermissionStatus::Denied
      }
    _ => @caps_permissions.PermissionStatus::NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::request_permission(
      self.fallback,
      kind,
    )
  }
  match kind {
    ScreenRecording =>
      if @CoreGraphics.cg_preflight_screen_capture_access() {
        @caps_permissions.PermissionStatus::Granted
      } else {
        @caps_permissions.PermissionStatus::Denied
      }
    _ => @caps_permissions.PermissionStatus::Denied
  }
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::open_system_settings(
      self.fallback,
      kind,
    )
  }
  match @Foundation.NSURL::url_with_string(macos_privacy_settings_url(kind)) {
    Some(url) => @AppKit.NSWorkspace::shared_workspace().open_url(url)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::show_guide_panel(
      self.fallback,
      spec,
    )
  }
  let (x, y, w, h) = spec.settings_pane_rect.unwrap_or(
    (120.0, 120.0, 360.0, 180.0),
  )
  let win = @AppKit.NSWindow::create_secondary(
    w,
    h,
    title=spec.app_name + " Permission Guide",
    x~,
    y~,
    resizable=false,
    closable=true,
    floating=true,
    center_on_screen=false,
  )
  win.show_window(make_key=false)
  self.guide_panel = Some(win)
  true
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn hide_guide_panel(
  self,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::hide_guide_panel(self.fallback)
    return
  }
  match self.guide_panel {
    Some(w) => {
      w.close_window()
      self.guide_panel = None
    }
    None => ()
  }
}
