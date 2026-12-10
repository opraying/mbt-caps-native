///|
/// Platform implementation of `opraying/caps/Camera` (LinuxCameraDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxCameraDriver {
  headless : Bool
  fallback : @caps_camera.MemoryCameraDriver
}

///|
pub fn LinuxCameraDriver::new(headless~ : Bool = false) -> LinuxCameraDriver {
  {
    headless,
    fallback: @caps_camera.MemoryCameraDriver::new(supported=headless),
  }
}

///|
pub impl @caps_camera.CameraDriver for LinuxCameraDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_camera.CameraDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_camera.CameraDriver for LinuxCameraDriver with fn create_preview(
  self,
  node_id,
  cfg,
) {
  if self.headless {
    @caps_camera.CameraDriver::create_preview(self.fallback, node_id, cfg)
  } else {
    Err("Linux PipeWire/V4L2 camera capture is not yet bound")
  }
}

///|
pub impl @caps_camera.CameraDriver for LinuxCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::destroy_preview(self.fallback, handle)
  }
}

///|
pub impl @caps_camera.CameraDriver for LinuxCameraDriver with fn take_photo(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::take_photo(self.fallback, handle)
  } else {
    Err("Linux PipeWire/V4L2 camera capture is not yet bound")
  }
}

///|
pub impl @caps_camera.CameraDriver for LinuxCameraDriver with fn scan_barcodes(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::scan_barcodes(self.fallback, handle)
  } else {
    []
  }
}

///|
pub impl @caps_camera.CameraDriver for LinuxCameraDriver with fn pick_photos(
  self,
  max_count,
) {
  if self.headless {
    @caps_camera.CameraDriver::pick_photos(self.fallback, max_count)
  } else {
    []
  }
}

///|
