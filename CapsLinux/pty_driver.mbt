///|
/// Linux POSIX PTY driver wiring `@caps_terminal.PosixPtyDriver` inside
/// `CapsLinux` (never imported by headless core).

///|
pub struct LinuxPtyDriver {
  priv headless : Bool
  priv posix : @caps_terminal.PosixPtyDriver
  priv mem : @caps_terminal.MemoryPtyDriver
}

///|
pub fn LinuxPtyDriver::new(headless~ : Bool = false) -> LinuxPtyDriver {
  {
    headless,
    posix: @caps_terminal.PosixPtyDriver::new(),
    mem: @caps_terminal.MemoryPtyDriver::new(),
  }
}

///|
pub impl @caps_terminal.PtyDriver for LinuxPtyDriver with fn is_supported(self) {
  if self.headless {
    true
  } else {
    @caps_terminal.PtyDriver::is_supported(self.posix)
  }
}

///|
pub impl @caps_terminal.PtyDriver for LinuxPtyDriver with fn backend_name(self) {
  if self.headless {
    "linux-memory-pty"
  } else {
    "linux-posix-pty"
  }
}

///|
pub impl @caps_terminal.PtyDriver for LinuxPtyDriver with fn spawn(self, spec) {
  if self.headless {
    @caps_terminal.PtyDriver::spawn(self.mem, spec)
  } else {
    @caps_terminal.PtyDriver::spawn(self.posix, spec)
  }
}
