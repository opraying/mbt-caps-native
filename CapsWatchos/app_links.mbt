///|
/// Platform implementation of `opraying/caps/AppLinks` (WatchOsSingleInstanceDriver, WatchOsUnsupportedLoginItemDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsSingleInstanceDriver {
  _unused : Unit
}

///|
pub fn WatchOsSingleInstanceDriver::new() -> WatchOsSingleInstanceDriver {
  { _unused: (), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WatchOsSingleInstanceDriver with fn try_acquire_lock(
  _self,
  _app_id,
) {
  true
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WatchOsSingleInstanceDriver with fn send_to_primary(
  _self,
  _app_id,
  _payload,
) {
  Err("multi-instance forwarding is unsupported on watchOS")
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WatchOsSingleInstanceDriver with fn release_lock(
  _self,
  _app_id,
) {
  ()
}

///|
pub struct WatchOsUnsupportedLoginItemDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedLoginItemDriver::new() -> WatchOsUnsupportedLoginItemDriver {
  { _unused: (), }
}

///|
pub impl @caps_app_links.LoginItemDriver for WatchOsUnsupportedLoginItemDriver with fn is_enabled(
  _self,
  _app_id,
) {
  false
}

///|
pub impl @caps_app_links.LoginItemDriver for WatchOsUnsupportedLoginItemDriver with fn set_enabled(
  _self,
  _app_id,
  _enabled,
) {
  Err("login items are unsupported on watchOS")
}

///|
