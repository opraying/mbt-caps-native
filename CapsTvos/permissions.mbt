///|
/// Platform implementation of `opraying/caps/Permissions` (TvOsPermissionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsPermissionDriver {
  priv mem : @caps_permissions.MemoryPermissionDriver?
}

///|
pub fn TvOsPermissionDriver::new(
  headless~ : Bool = false,
) -> TvOsPermissionDriver {
  let mem = if headless {
    Some(@caps_permissions.MemoryPermissionDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_permissions.PermissionDriver for TvOsPermissionDriver with fn check_status(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::check_status(m, kind)
    None =>
      match kind {
        @caps_permissions.PermissionKind::Location
        | @caps_permissions.PermissionKind::Notifications =>
          @caps_permissions.PermissionStatus::NotDetermined
        _ => @caps_permissions.PermissionStatus::Restricted
      }
  }
}

///|
pub impl @caps_permissions.PermissionDriver for TvOsPermissionDriver with fn request_permission(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::request_permission(m, kind)
    None => @caps_permissions.PermissionDriver::check_status(self, kind)
  }
}

///|
pub impl @caps_permissions.PermissionDriver for TvOsPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::open_system_settings(m, kind)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for TvOsPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::show_guide_panel(m, spec)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for TvOsPermissionDriver with fn hide_guide_panel(
  self,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::hide_guide_panel(m)
    None => ()
  }
}

///|
