///|
/// Platform implementation of `opraying/caps/Maps` (WatchOsUnsupportedMapsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedMapsDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedMapsDriver::new() -> WatchOsUnsupportedMapsDriver {
  { _unused: (), }
}

///|
pub impl @caps_maps.MapsDriver for WatchOsUnsupportedMapsDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_maps.MapsDriver for WatchOsUnsupportedMapsDriver with fn set_camera(
  _self,
  _camera,
) {
  Err("interactive MapKit maps are unsupported on watchOS")
}

///|
pub impl @caps_maps.MapsDriver for WatchOsUnsupportedMapsDriver with fn is_car_connected(
  _self,
) {
  false
}

///|
