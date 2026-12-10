///|
/// Platform implementation of `opraying/caps/Vision` (WatchOsUnsupportedVisionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedVisionDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedVisionDriver::new() -> WatchOsUnsupportedVisionDriver {
  { _unused: (), }
}

///|
pub impl @caps_vision.VisionDriver for WatchOsUnsupportedVisionDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_vision.VisionDriver for WatchOsUnsupportedVisionDriver with fn analyze_image(
  _self,
  _bytes,
  _mime,
) {
  Err("Vision framework is unavailable on watchOS")
}

///|
pub impl @caps_vision.VisionDriver for WatchOsUnsupportedVisionDriver with fn scan_barcodes(
  _self,
  _bytes,
  _syms,
) {
  Err("Vision barcode scanning is unavailable on watchOS")
}

///|
