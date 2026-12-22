///|
/// Platform implementation of `opraying/caps/Process` (LinuxProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxProcessDriver {
  headless : Bool
  posix : @caps_process.PosixProcessDriver
  fallback : @caps_process.MemoryProcessDriver
}

///|
pub fn LinuxProcessDriver::new(headless~ : Bool = false) -> LinuxProcessDriver {
  {
    headless,
    posix: @caps_process.PosixProcessDriver::new(),
    fallback: @caps_process.MemoryProcessDriver::new(),
  }
}

///|
pub impl @caps_process.ProcessDriver for LinuxProcessDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_process.ProcessDriver for LinuxProcessDriver with fn run(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::run(self.fallback, spec)
  }
  @caps_process.ProcessDriver::run(self.posix, spec)
}

///|
pub impl @caps_process.ProcessDriver for LinuxProcessDriver with fn spawn(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::spawn(self.fallback, spec)
  }
  @caps_process.ProcessDriver::spawn(self.posix, spec)
}

///|
