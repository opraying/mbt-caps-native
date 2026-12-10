///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/Bluetooth` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosBleDriver = @apple_common.AppleBleDriver

///|
pub fn macos_ble_driver(headless~ : Bool = false) -> MacosBleDriver {
  @apple_common.AppleBleDriver::new(headless~, runtime_available=true)
}
