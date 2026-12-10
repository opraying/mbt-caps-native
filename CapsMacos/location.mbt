///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/Location` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosLocationDriver = @apple_common.AppleLocationDriver

///|
pub fn macos_location_driver(headless~ : Bool = false) -> MacosLocationDriver {
  @apple_common.AppleLocationDriver::new(headless~, runtime_available=true)
}
