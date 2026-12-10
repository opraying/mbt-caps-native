///|
/// Platform implementation of `opraying/caps/Permissions` (WatchOsPermissionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsPermissionsDriver {
  _unused : Unit
}

///|
pub fn WatchOsPermissionsDriver::new() -> WatchOsPermissionsDriver {
  { _unused: (), }
}

///|
pub impl @caps_permissions.PermissionDriver for WatchOsPermissionsDriver with fn check_status(
  _self,
  kind,
) {
  match kind {
    Camera | Photos | Contacts | ScreenRecording | Accessibility =>
      @caps_permissions.PermissionStatus::Restricted
    Location =>
      if @CoreLocation.CLLocationManager::static_class() is Some(_) &&
        @CoreLocation.CLLocationManager::location_services_enabled_cls() {
        @caps_permissions.PermissionStatus::NotDetermined
      } else {
        @caps_permissions.PermissionStatus::Restricted
      }
    Notifications | Microphone =>
      @caps_permissions.PermissionStatus::NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WatchOsPermissionsDriver with fn request_permission(
  self,
  kind,
) {
  @caps_permissions.PermissionDriver::check_status(self, kind)
}

///|
pub impl @caps_permissions.PermissionDriver for WatchOsPermissionsDriver with fn open_system_settings(
  _self,
  _kind,
) {
  false
}

///|
pub impl @caps_permissions.PermissionDriver for WatchOsPermissionsDriver with fn show_guide_panel(
  _self,
  _spec,
) {
  false
}

///|
pub impl @caps_permissions.PermissionDriver for WatchOsPermissionsDriver with fn hide_guide_panel(
  _self,
) {
  ()
}

// ============================================================================
// 18. Honest Unsupported Drivers for watchOS-absent capabilities
// ============================================================================

///|
