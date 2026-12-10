///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/GameServices` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosGameServicesDriver = @apple_common.AppleGameServicesDriver

///|
pub fn macos_game_services_driver(
  headless~ : Bool = false,
) -> MacosGameServicesDriver {
  @apple_common.AppleGameServicesDriver::new(headless~, runtime_available=true)
}
