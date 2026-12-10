///|
/// Platform implementation of `opraying/caps/Camera` (MacosCameraDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosCameraDriver {
  headless : Bool
  fallback : @caps_camera.MemoryCameraDriver
}

///|
pub fn MacosCameraDriver::new(headless~ : Bool = false) -> MacosCameraDriver {
  { headless, fallback: @caps_camera.MemoryCameraDriver::new(supported=true), }
}

///|
pub impl @caps_camera.CameraDriver for MacosCameraDriver with fn is_supported(
  self,
) {
  self.headless
}

///|
pub impl @caps_camera.CameraDriver for MacosCameraDriver with fn create_preview(
  self,
  node_id,
  cfg,
) {
  if self.headless {
    return @caps_camera.CameraDriver::create_preview(
      self.fallback,
      node_id,
      cfg,
    )
  }
  ignore(node_id)
  ignore(cfg)
  Err("macOS AVFoundation camera preview session is not yet bound")
}

///|
pub impl @caps_camera.CameraDriver for MacosCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::destroy_preview(self.fallback, handle)
    return
  }
  ignore(handle)
}

///|
pub impl @caps_camera.CameraDriver for MacosCameraDriver with fn take_photo(
  self,
  handle,
) {
  if self.headless {
    return @caps_camera.CameraDriver::take_photo(self.fallback, handle)
  }
  ignore(handle)
  Err("macOS AVFoundation camera photo capture is not yet bound")
}

///|
pub impl @caps_camera.CameraDriver for MacosCameraDriver with fn scan_barcodes(
  self,
  handle,
) {
  if self.headless {
    return @caps_camera.CameraDriver::scan_barcodes(self.fallback, handle)
  }
  ignore(handle)
  []
}

///|
pub impl @caps_camera.CameraDriver for MacosCameraDriver with fn pick_photos(
  self,
  max_count,
) {
  if self.headless {
    return @caps_camera.CameraDriver::pick_photos(self.fallback, max_count)
  }
  ignore(max_count)
  []
}

///|
/// macOS Force Touch haptics driver (`NSHapticFeedbackManager`).
