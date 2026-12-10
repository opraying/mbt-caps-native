///|
/// Honest alignment: the web platform cannot spawn host processes.

///|
pub struct WebUnsupportedProcessDriver {
  _unused : Unit
}

///|
pub fn WebUnsupportedProcessDriver::new() -> WebUnsupportedProcessDriver {
  { _unused: (), }
}

///|
pub impl @caps_process.ProcessDriver for WebUnsupportedProcessDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_process.ProcessDriver for WebUnsupportedProcessDriver with fn run(
  _self,
  _spec,
) {
  Err("host processes are unavailable on the web platform")
}

///|
pub impl @caps_process.ProcessDriver for WebUnsupportedProcessDriver with fn spawn(
  _self,
  _spec,
) {
  Err("host processes are unavailable on the web platform")
}
