///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/ImageEdit` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosImageEditDriver = @apple_common.AppleImageEditDriver

///|
pub fn ios_image_edit_driver(headless~ : Bool = false) -> IosImageEditDriver {
  @apple_common.AppleImageEditDriver::new(headless~)
}
