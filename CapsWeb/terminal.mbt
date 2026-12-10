///|
/// Honest alignment: the web platform does not provide a PTY.

///|
pub struct WebUnsupportedPtyDriver {
  _unused : Unit
}

///|
pub fn WebUnsupportedPtyDriver::new() -> WebUnsupportedPtyDriver {
  { _unused: (), }
}

///|
pub impl @caps_terminal.PtyDriver for WebUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_terminal.PtyDriver for WebUnsupportedPtyDriver with fn backend_name(
  _self,
) {
  "web-unsupported"
}

///|
pub impl @caps_terminal.PtyDriver for WebUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY terminal sessions are unavailable on the web platform")
}
