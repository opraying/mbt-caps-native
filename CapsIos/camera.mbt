///|
/// Platform implementation of `opraying/caps/Camera` (IosCameraDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosCameraDriver {
  headless : Bool
  fallback : @caps_camera.MemoryCameraDriver
}

///|
pub fn IosCameraDriver::new(headless~ : Bool = false) -> IosCameraDriver {
  { headless, fallback: @caps_camera.MemoryCameraDriver::new(supported=true), }
}

///|
/// Construct a `@PhotosUI.PHPickerConfiguration` configured for image selection.
pub fn build_ios_photo_picker_config(
  selection_limit : Int32,
) -> @PhotosUI.PHPickerConfiguration {
  let cfg = @PhotosUI.PHPickerConfiguration::new()
  cfg.set_selection_limit(selection_limit.max(1).to_int64())
  cfg.set_filter(Some(@PhotosUI.PHPickerFilter::images_filter()))
  cfg
}

///|
pub impl @caps_camera.CameraDriver for IosCameraDriver with fn is_supported(
  self,
) {
  if self.headless {
    false
  } else if !@UIKit.is_uikit_available() {
    false
  } else {
    false
  }
}

///|
pub impl @caps_camera.CameraDriver for IosCameraDriver with fn create_preview(
  self,
  node_id,
  cfg,
) {
  if self.headless {
    @caps_camera.CameraDriver::create_preview(self.fallback, node_id, cfg)
  } else {
    Err("iOS camera preview capture is not yet bound")
  }
}

///|
pub impl @caps_camera.CameraDriver for IosCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::destroy_preview(self.fallback, handle)
  }
}

///|
pub impl @caps_camera.CameraDriver for IosCameraDriver with fn take_photo(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::take_photo(self.fallback, handle)
  } else {
    Err("iOS camera photo capture is not yet bound")
  }
}

///|
pub impl @caps_camera.CameraDriver for IosCameraDriver with fn scan_barcodes(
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
pub impl @caps_camera.CameraDriver for IosCameraDriver with fn pick_photos(
  self,
  max_count,
) {
  if self.headless {
    @caps_camera.CameraDriver::pick_photos(self.fallback, max_count)
  } else {
    []
  }
}
