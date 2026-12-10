///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/Bluetooth` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosBleDriver = @apple_common.AppleBleDriver

///|
pub fn ios_ble_driver(headless~ : Bool = false) -> IosBleDriver {
  @apple_common.AppleBleDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
