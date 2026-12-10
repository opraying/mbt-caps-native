///|
/// Platform implementation of `opraying/caps/Camera` (WindowsCameraDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsCameraDriver {
  headless : Bool
  fallback : @caps_camera.MemoryCameraDriver
}

///|
pub fn WindowsCameraDriver::new(
  headless~ : Bool = false,
) -> WindowsCameraDriver {
  {
    headless,
    fallback: @caps_camera.MemoryCameraDriver::new(supported=headless),
  }
}

///|
pub impl @caps_camera.CameraDriver for WindowsCameraDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_camera.CameraDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_camera.CameraDriver for WindowsCameraDriver with fn create_preview(
  self,
  node_id,
  cfg,
) {
  if self.headless {
    @caps_camera.CameraDriver::create_preview(self.fallback, node_id, cfg)
  } else {
    Err("Windows Media Foundation camera capture is not yet bound")
  }
}

///|
pub impl @caps_camera.CameraDriver for WindowsCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::destroy_preview(self.fallback, handle)
  }
}

///|
pub impl @caps_camera.CameraDriver for WindowsCameraDriver with fn take_photo(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::take_photo(self.fallback, handle)
  } else {
    Err("Windows Media Foundation camera capture is not yet bound")
  }
}

///|
pub impl @caps_camera.CameraDriver for WindowsCameraDriver with fn scan_barcodes(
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
pub impl @caps_camera.CameraDriver for WindowsCameraDriver with fn pick_photos(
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
/// Windows Share driver over `@Shellapi.shell_execute` / `try_shell_execute_w`.
/// Uses `MemoryShareDriver` ONLY when `headless == true`. When `headless == false`,
/// launches `mailto:` and browser URLs via `Shellapi::shell_execute` and returns
/// explicit `ComposeOutcome::Unavailable` for SMS composer.
