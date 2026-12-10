///|
/// Platform implementation of `opraying/caps/AppLinks` (TvOsUnsupportedLoginItemDriver, TvOsSingleInstanceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedLoginItemDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedLoginItemDriver::new() -> TvOsUnsupportedLoginItemDriver {
  { _pad: (), }
}

///|
pub impl @caps_app_links.LoginItemDriver for TvOsUnsupportedLoginItemDriver with fn is_enabled(
  _self,
  _app_id,
) {
  false
}

///|
pub impl @caps_app_links.LoginItemDriver for TvOsUnsupportedLoginItemDriver with fn set_enabled(
  _self,
  _app_id,
  _enabled,
) {
  Err("tvOS does not support login items")
}

///|
pub struct TvOsSingleInstanceDriver {
  _pad : Unit
}

///|
pub fn TvOsSingleInstanceDriver::new() -> TvOsSingleInstanceDriver {
  { _pad: (), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for TvOsSingleInstanceDriver with fn try_acquire_lock(
  _self,
  _app_id,
) {
  true
}

///|
pub impl @caps_app_links.SingleInstanceDriver for TvOsSingleInstanceDriver with fn send_to_primary(
  _self,
  _app_id,
  _payload,
) {
  Err("tvOS apps run as a single instance")
}

///|
pub impl @caps_app_links.SingleInstanceDriver for TvOsSingleInstanceDriver with fn release_lock(
  _self,
  _app_id,
) {
  ()
}
