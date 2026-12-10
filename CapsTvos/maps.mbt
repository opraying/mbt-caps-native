///|
/// Platform implementation of `opraying/caps/Maps` (TvOsUnsupportedMapsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedMapsDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedMapsDriver::new() -> TvOsUnsupportedMapsDriver {
  { _pad: (), }
}

///|
pub impl @caps_maps.MapsDriver for TvOsUnsupportedMapsDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_maps.MapsDriver for TvOsUnsupportedMapsDriver with fn set_camera(
  _self,
  _cam,
) {
  Err("tvOS Maps / CarPlay navigation is unavailable")
}

///|
pub impl @caps_maps.MapsDriver for TvOsUnsupportedMapsDriver with fn set_markers(
  _self,
  _markers,
) {
  Err("tvOS Maps / CarPlay navigation is unavailable")
}

///|
pub impl @caps_maps.MapsDriver for TvOsUnsupportedMapsDriver with fn set_shapes(
  _self,
  _shapes,
) {
  Err("tvOS Maps / CarPlay navigation is unavailable")
}

///|
pub impl @caps_maps.MapsDriver for TvOsUnsupportedMapsDriver with fn is_car_connected(
  _self,
) {
  false
}

///|
pub impl @caps_maps.MapsDriver for TvOsUnsupportedMapsDriver with fn update_car_navigation(
  _self,
  _nav,
) {
  Err("tvOS Maps / CarPlay navigation is unavailable")
}

///|
