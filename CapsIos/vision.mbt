///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/Vision` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosVisionDriver = @apple_common.AppleVisionDriver

///|
pub fn ios_vision_driver(headless~ : Bool = false) -> IosVisionDriver {
  @apple_common.AppleVisionDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
