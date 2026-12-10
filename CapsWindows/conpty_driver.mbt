///|
/// Windows ConPTY driver contract & headless-safe Win32 hook (`caps/terminal`).

///|
pub struct WindowsConPtyDriver {
  priv headless : Bool
  priv mem : @caps_terminal.MemoryPtyDriver
}

///|
pub fn WindowsConPtyDriver::new(
  headless~ : Bool = false,
) -> WindowsConPtyDriver {
  { headless, mem: @caps_terminal.MemoryPtyDriver::new(), }
}

///|
pub impl @caps_terminal.PtyDriver for WindowsConPtyDriver with fn is_supported(
  self,
) {
  self.headless
}

///|
pub impl @caps_terminal.PtyDriver for WindowsConPtyDriver with fn backend_name(
  self,
) {
  if self.headless {
    "windows-memory-pty"
  } else {
    "windows-conpty"
  }
}

///|
pub impl @caps_terminal.PtyDriver for WindowsConPtyDriver with fn spawn(
  self,
  spec,
) {
  if self.headless {
    @caps_terminal.PtyDriver::spawn(self.mem, spec)
  } else {
    Err(
      "Win32 ConPTY child-process attribute attachment (PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE) is not yet bound",
    )
  }
}
