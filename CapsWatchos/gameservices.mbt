///|
/// Platform implementation of `opraying/caps/GameServices` (WatchOsUnsupportedGameServicesDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedGameServicesDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedGameServicesDriver::new() -> WatchOsUnsupportedGameServicesDriver {
  { _unused: (), }
}

///|
pub impl @caps_gameservices.GameServicesDriver for WatchOsUnsupportedGameServicesDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_gameservices.GameServicesDriver for WatchOsUnsupportedGameServicesDriver with fn authenticate(
  _self,
) {
  Err("GameKit Game Services are unsupported on watchOS")
}

///|
