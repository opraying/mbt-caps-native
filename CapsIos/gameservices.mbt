///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/GameServices` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosGameServicesDriver = @apple_common.AppleGameServicesDriver

///|
pub fn ios_game_services_driver(
  headless~ : Bool = false,
) -> IosGameServicesDriver {
  @apple_common.AppleGameServicesDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
