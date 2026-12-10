///|
/// Platform implementation of `opraying/caps/Gamepad` (WindowsGamepadDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsGamepadDriver {
  priv headless : Bool
  priv fallback : @caps_gamepad.MemoryGamepadDriver
}

///|
/// Create a new `WindowsGamepadDriver`.
pub fn WindowsGamepadDriver::new(
  headless~ : Bool = false,
) -> WindowsGamepadDriver {
  { headless, fallback: @caps_gamepad.MemoryGamepadDriver::new(), }
}

///|
/// Access the underlying `MemoryGamepadDriver` for virtual controller injection.
pub fn WindowsGamepadDriver::fallback(
  self : WindowsGamepadDriver,
) -> @caps_gamepad.MemoryGamepadDriver {
  self.fallback
}

///|
pub impl @caps_gamepad.GamepadDriver for WindowsGamepadDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for WindowsGamepadDriver with fn poll_pads(
  self,
) {
  if self.headless {
    @caps_gamepad.GamepadDriver::poll_pads(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_gamepad.GamepadDriver for WindowsGamepadDriver with fn rumble(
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
pub impl @caps_gamepad.GamepadDriver for WindowsGamepadDriver with fn stop_rumble(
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
// 11. WindowsCloudSyncDriver
// ---------------------------------------------------------------------------

///|
/// Windows cloud sync, Store review, and share target driver with fallback.
