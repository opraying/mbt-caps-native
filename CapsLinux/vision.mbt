///|
/// Platform implementation of `opraying/caps/Vision` (LinuxVisionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxVisionDriver {
  priv headless : Bool
  priv fallback : @caps_vision.MemoryVisionDriver
}

///|
/// Create a new `LinuxVisionDriver`.
pub fn LinuxVisionDriver::new(headless~ : Bool = false) -> LinuxVisionDriver {
  { headless, fallback: @caps_vision.MemoryVisionDriver::new(), }
}

///|
/// Access the underlying `MemoryVisionDriver` for test fixtures.
pub fn LinuxVisionDriver::fallback(
  self : LinuxVisionDriver,
) -> @caps_vision.MemoryVisionDriver {
  self.fallback
}

///|
pub impl @caps_vision.VisionDriver for LinuxVisionDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_vision.VisionDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_vision.VisionDriver for LinuxVisionDriver with fn analyze_image(
  self,
  bytes,
  mime,
) {
  if self.headless {
    @caps_vision.VisionDriver::analyze_image(self.fallback, bytes, mime)
  } else {
    Err("Linux on-device Vision OCR/analysis is not yet bound")
  }
}

///|
pub impl @caps_vision.VisionDriver for LinuxVisionDriver with fn scan_barcodes(
  self,
  bytes,
  symbologies,
) {
  if self.headless {
    @caps_vision.VisionDriver::scan_barcodes(self.fallback, bytes, symbologies)
  } else {
    Err("Linux barcode scanning is not yet bound")
  }
}

// ---------------------------------------------------------------------------
// 10. LinuxGamepadDriver
// ---------------------------------------------------------------------------

///|
/// Linux `evdev` / `libevdev` gamepad driver with fallback.
