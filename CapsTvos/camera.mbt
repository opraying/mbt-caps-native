///|
/// Platform implementation of `opraying/caps/Camera` (TvOsUnsupportedCameraDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedCameraDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedCameraDriver::new() -> TvOsUnsupportedCameraDriver {
  { _pad: (), }
}

///|
pub impl @caps_camera.CameraDriver for TvOsUnsupportedCameraDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_camera.CameraDriver for TvOsUnsupportedCameraDriver with fn create_preview(
  _self,
  _node_id,
  _cfg,
) {
  Err("tvOS does not include a built-in camera")
}

///|
pub impl @caps_camera.CameraDriver for TvOsUnsupportedCameraDriver with fn destroy_preview(
  _self,
  _handle,
) {
  ()
}

///|
pub impl @caps_camera.CameraDriver for TvOsUnsupportedCameraDriver with fn take_photo(
  _self,
  _handle,
) {
  Err("tvOS does not include a built-in camera")
}

///|
pub impl @caps_camera.CameraDriver for TvOsUnsupportedCameraDriver with fn scan_barcodes(
  _self,
  _handle,
) {
  []
}

///|
pub impl @caps_camera.CameraDriver for TvOsUnsupportedCameraDriver with fn pick_photos(
  _self,
  _max_count,
) {
  []
}

///|
