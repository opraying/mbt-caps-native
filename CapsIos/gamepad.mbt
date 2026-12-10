///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/Gamepad` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosGamepadDriver = @apple_common.AppleGamepadDriver

///|
pub fn ios_gamepad_driver(headless~ : Bool = false) -> IosGamepadDriver {
  @apple_common.AppleGamepadDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
