///|
/// Platform implementation of `opraying/caps/Terminal` (TvOsUnsupportedPtyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedPtyDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedPtyDriver::new() -> TvOsUnsupportedPtyDriver {
  { _pad: (), }
}

///|
pub impl @caps_terminal.PtyDriver for TvOsUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_terminal.PtyDriver for TvOsUnsupportedPtyDriver with fn backend_name(
  _self,
) {
  "tvos-unsupported"
}

///|
pub impl @caps_terminal.PtyDriver for TvOsUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("tvOS does not support PTY / terminal subprocesses")
}

///|
