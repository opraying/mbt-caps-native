///|
/// Platform implementation of `opraying/caps/Process` (TvOsUnsupportedProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedProcessDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedProcessDriver::new() -> TvOsUnsupportedProcessDriver {
  { _pad: (), }
}

///|
pub impl @caps_process.ProcessDriver for TvOsUnsupportedProcessDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_process.ProcessDriver for TvOsUnsupportedProcessDriver with fn run(
  _self,
  _spec,
) {
  Err("tvOS sandbox forbids spawning child processes")
}

///|
pub impl @caps_process.ProcessDriver for TvOsUnsupportedProcessDriver with fn spawn(
  _self,
  _spec,
) {
  Err("tvOS sandbox forbids spawning child processes")
}

///|
