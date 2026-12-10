///|
/// Platform implementation of `opraying/caps/Permissions` (WindowsPermissionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsPermissionDriver {
  headless : Bool
  hwnd_provider : () -> UInt64
  fallback : @caps_permissions.MemoryPermissionDriver
}

///|
pub fn WindowsPermissionDriver::new(
  headless~ : Bool = false,
  hwnd_provider~ : () -> UInt64 = fn() { 0UL },
) -> WindowsPermissionDriver {
  {
    headless,
    hwnd_provider,
    fallback: @caps_permissions.MemoryPermissionDriver::new(),
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WindowsPermissionDriver with fn check_status(
  self,
  kind,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::check_status(self.fallback, kind)
  } else {
    @caps_permissions.PermissionStatus::NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WindowsPermissionDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::request_permission(self.fallback, kind)
  } else {
    @caps_permissions.PermissionStatus::Denied
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WindowsPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::open_system_settings(
      self.fallback,
      kind,
    )
  }
  let uri = match kind {
    Camera => "ms-settings:privacy-webcam"
    Microphone => "ms-settings:privacy-microphone"
    Location => "ms-settings:privacy-location"
    Notifications => "ms-settings:notifications"
    Contacts => "ms-settings:privacy-contacts"
    _ => "ms-settings:privacy"
  }
  @Shellapi.try_shell_execute_w(
    (self.hwnd_provider)(),
    encode_utf16le_z("open"),
    encode_utf16le_z(uri),
    b"\x00\x00",
    b"\x00\x00",
    1,
  )
  is Ok(_)
}

///|
pub impl @caps_permissions.PermissionDriver for WindowsPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::show_guide_panel(self.fallback, spec)
  } else {
    false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WindowsPermissionDriver with fn hide_guide_panel(
  self,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::hide_guide_panel(self.fallback)
  }
}
