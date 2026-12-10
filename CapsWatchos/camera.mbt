///|
/// Platform implementation of `opraying/caps/Camera` (WatchOsUnsupportedCameraDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedCameraDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedCameraDriver::new() -> WatchOsUnsupportedCameraDriver {
  { _unused: (), }
}

///|
pub impl @caps_camera.CameraDriver for WatchOsUnsupportedCameraDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_camera.CameraDriver for WatchOsUnsupportedCameraDriver with fn create_preview(
  _self,
  _node_id,
  _cfg,
) {
  Err("watchOS devices do not have a camera")
}

///|
pub impl @caps_camera.CameraDriver for WatchOsUnsupportedCameraDriver with fn destroy_preview(
  _self,
  _handle,
) {
  ()
}

///|
pub impl @caps_camera.CameraDriver for WatchOsUnsupportedCameraDriver with fn take_photo(
  _self,
  _handle,
) {
  Err("watchOS devices do not have a camera")
}

///|
pub impl @caps_camera.CameraDriver for WatchOsUnsupportedCameraDriver with fn scan_barcodes(
  _self,
  _handle,
) {
  []
}

///|
pub impl @caps_camera.CameraDriver for WatchOsUnsupportedCameraDriver with fn pick_photos(
  _self,
  _max_count,
) {
  []
}

///|
