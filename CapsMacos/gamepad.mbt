///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/Gamepad` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosGamepadDriver = @apple_common.AppleGamepadDriver

///|
pub fn macos_gamepad_driver(headless~ : Bool = false) -> MacosGamepadDriver {
  @apple_common.AppleGamepadDriver::new(headless~, runtime_available=true)
}
