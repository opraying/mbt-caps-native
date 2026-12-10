///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/ImageEdit` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosImageEditDriver = @apple_common.AppleImageEditDriver

///|
pub fn macos_image_edit_driver(
  headless~ : Bool = false,
) -> MacosImageEditDriver {
  @apple_common.AppleImageEditDriver::new(headless~)
}
