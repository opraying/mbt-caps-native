///|
/// Platform implementation of `opraying/caps/Process` (MacosProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosProcessDriver {
  headless : Bool
  posix : @caps_process.PosixProcessDriver
  fallback : @caps_process.MemoryProcessDriver
}

///|
pub fn MacosProcessDriver::new(headless~ : Bool = false) -> MacosProcessDriver {
  {
    headless,
    posix: @caps_process.PosixProcessDriver::new(),
    fallback: @caps_process.MemoryProcessDriver::new(),
  }
}

///|
pub impl @caps_process.ProcessDriver for MacosProcessDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_process.ProcessDriver for MacosProcessDriver with fn run(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::run(self.fallback, spec)
  }
  @caps_process.ProcessDriver::run(self.posix, spec)
}

///|
pub impl @caps_process.ProcessDriver for MacosProcessDriver with fn spawn(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::spawn(self.fallback, spec)
  }
  @caps_process.ProcessDriver::spawn(self.posix, spec)
}

///|
/// macOS network proxy resolver reading standard environment & macOS env overrides.
