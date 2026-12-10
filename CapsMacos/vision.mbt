///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/Vision` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosVisionDriver = @apple_common.AppleVisionDriver

///|
pub fn macos_vision_driver(headless~ : Bool = false) -> MacosVisionDriver {
  @apple_common.AppleVisionDriver::new(headless~, runtime_available=true)
}
