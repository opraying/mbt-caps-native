///|
/// Platform implementation of `opraying/caps/Permissions` (LinuxPermissionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxPermissionDriver {
  headless : Bool
  fallback : @caps_permissions.MemoryPermissionDriver
}

///|
pub fn LinuxPermissionDriver::new(
  headless~ : Bool = false,
) -> LinuxPermissionDriver {
  { headless, fallback: @caps_permissions.MemoryPermissionDriver::new(), }
}

///|
pub impl @caps_permissions.PermissionDriver for LinuxPermissionDriver with fn check_status(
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
pub impl @caps_permissions.PermissionDriver for LinuxPermissionDriver with fn request_permission(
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
pub impl @caps_permissions.PermissionDriver for LinuxPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::open_system_settings(
      self.fallback,
      kind,
    )
  }
  @Gio.AppInfo::launch_default_for_uri("gnome-control-center://privacy") catch {
    _ => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for LinuxPermissionDriver with fn show_guide_panel(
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
pub impl @caps_permissions.PermissionDriver for LinuxPermissionDriver with fn hide_guide_panel(
  self,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::hide_guide_panel(self.fallback)
  }
}
