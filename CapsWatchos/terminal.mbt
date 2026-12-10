///|
/// Platform implementation of `opraying/caps/Terminal` (WatchOsUnsupportedPtyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedPtyDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedPtyDriver::new() -> WatchOsUnsupportedPtyDriver {
  { _unused: (), }
}

///|
pub impl @caps_terminal.PtyDriver for WatchOsUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_terminal.PtyDriver for WatchOsUnsupportedPtyDriver with fn backend_name(
  _self,
) {
  "watchos-unsupported"
}

///|
pub impl @caps_terminal.PtyDriver for WatchOsUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY terminal sessions are unsupported on watchOS")
}
