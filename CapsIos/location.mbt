///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/Location` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosLocationDriver = @apple_common.AppleLocationDriver

///|
pub fn ios_location_driver(headless~ : Bool = false) -> IosLocationDriver {
  @apple_common.AppleLocationDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
