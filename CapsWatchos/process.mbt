///|
/// Platform implementation of `opraying/caps/Process` (WatchOsUnsupportedProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedProcessDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedProcessDriver::new() -> WatchOsUnsupportedProcessDriver {
  { _unused: (), }
}

///|
pub impl @caps_process.ProcessDriver for WatchOsUnsupportedProcessDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_process.ProcessDriver for WatchOsUnsupportedProcessDriver with fn run(
  _self,
  _spec,
) {
  Err("watchOS sandbox prohibits spawning subprocesses")
}

///|
pub impl @caps_process.ProcessDriver for WatchOsUnsupportedProcessDriver with fn spawn(
  _self,
  _spec,
) {
  Err("watchOS sandbox prohibits spawning subprocesses")
}

///|
