///|
/// Platform implementation of `opraying/caps/Gamepad` (WatchOsUnsupportedGamepadDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedGamepadDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedGamepadDriver::new() -> WatchOsUnsupportedGamepadDriver {
  { _unused: (), }
}

///|
pub impl @caps_gamepad.GamepadDriver for WatchOsUnsupportedGamepadDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_gamepad.GamepadDriver for WatchOsUnsupportedGamepadDriver with fn poll_pads(
  _self,
) {
  []
}

///|
pub impl @caps_gamepad.GamepadDriver for WatchOsUnsupportedGamepadDriver with fn rumble(
  _self,
  _idx,
  _spec,
) {
  false
}

///|
pub impl @caps_gamepad.GamepadDriver for WatchOsUnsupportedGamepadDriver with fn stop_rumble(
  _self,
  _idx,
) {
  false
}

///|
