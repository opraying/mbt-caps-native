///|
/// macOS POSIX PTY driver wiring `@caps_terminal.PosixPtyDriver` (with optional
/// memory fallback for headless unit tests).

///|
pub struct MacosPtyDriver {
  priv headless : Bool
  priv posix : @caps_terminal.PosixPtyDriver
  priv mem : @caps_terminal.MemoryPtyDriver
}

///|
pub fn MacosPtyDriver::new(headless~ : Bool = false) -> MacosPtyDriver {
  {
    headless,
    posix: @caps_terminal.PosixPtyDriver::new(),
    mem: @caps_terminal.MemoryPtyDriver::new(),
  }
}

///|
pub impl @caps_terminal.PtyDriver for MacosPtyDriver with fn is_supported(self) {
  if self.headless {
    true
  } else {
    @caps_terminal.PtyDriver::is_supported(self.posix)
  }
}

///|
pub impl @caps_terminal.PtyDriver for MacosPtyDriver with fn backend_name(self) {
  if self.headless {
    "macos-memory-pty"
  } else {
    "macos-posix-pty"
  }
}

///|
pub impl @caps_terminal.PtyDriver for MacosPtyDriver with fn spawn(self, spec) {
  if self.headless {
    @caps_terminal.PtyDriver::spawn(self.mem, spec)
  } else {
    @caps_terminal.PtyDriver::spawn(self.posix, spec)
  }
}
