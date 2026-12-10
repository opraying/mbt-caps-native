///|
/// Platform implementation of `opraying/caps/Gamepad` (LinuxGamepadDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxGamepadDriver {
  priv headless : Bool
  priv fallback : @caps_gamepad.MemoryGamepadDriver
}

///|
/// Create a new `LinuxGamepadDriver`.
pub fn LinuxGamepadDriver::new(headless~ : Bool = false) -> LinuxGamepadDriver {
  { headless, fallback: @caps_gamepad.MemoryGamepadDriver::new(), }
}

///|
/// Access the underlying `MemoryGamepadDriver` for virtual controller injection.
pub fn LinuxGamepadDriver::fallback(
  self : LinuxGamepadDriver,
) -> @caps_gamepad.MemoryGamepadDriver {
  self.fallback
}

///|
pub impl @caps_gamepad.GamepadDriver for LinuxGamepadDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for LinuxGamepadDriver with fn poll_pads(
  self,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::poll_pads(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for LinuxGamepadDriver with fn rumble(
  self,
  index,
  spec,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::rumble(self.fallback, index, spec)
  } else {
    false
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for LinuxGamepadDriver with fn stop_rumble(
  self,
  index,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::stop_rumble(self.fallback, index)
  } else {
    false
  }
}

// ---------------------------------------------------------------------------
// 11. LinuxCloudSyncDriver
// ---------------------------------------------------------------------------

///|
/// Linux XDG cloud sync & incoming share driver with `MemoryCloudSyncDriver` fallback.
