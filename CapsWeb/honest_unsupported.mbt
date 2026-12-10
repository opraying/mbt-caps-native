///|
/// Honest unsupported drivers for capabilities that standard browser sandboxes
/// cannot provide (OS login-at-startup items, etc.). Never fake in-memory success
/// when `headless == false`.

///|
pub struct WebUnsupportedLoginItemDriver(Unit)

///|
pub fn WebUnsupportedLoginItemDriver::new() -> WebUnsupportedLoginItemDriver {
  WebUnsupportedLoginItemDriver(())
}

///|
pub impl @caps_app_links.LoginItemDriver for WebUnsupportedLoginItemDriver with fn is_enabled(
  _self,
  _app_id,
) {
  false
}

///|
pub impl @caps_app_links.LoginItemDriver for WebUnsupportedLoginItemDriver with fn set_enabled(
  _self,
  _app_id,
  _enabled,
) {
  Err("caps-web: OS login items are unsupported in browser sandboxes")
}
