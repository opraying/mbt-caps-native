///|
/// Platform implementation of `opraying/caps/Vision` (WindowsVisionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsVisionDriver {
  priv headless : Bool
  priv fallback : @caps_vision.MemoryVisionDriver
}

///|
/// Create a new `WindowsVisionDriver`.
pub fn WindowsVisionDriver::new(
  headless~ : Bool = false,
) -> WindowsVisionDriver {
  { headless, fallback: @caps_vision.MemoryVisionDriver::new(), }
}

///|
/// Access the underlying `MemoryVisionDriver` for configuring test fixtures.
pub fn WindowsVisionDriver::fallback(
  self : WindowsVisionDriver,
) -> @caps_vision.MemoryVisionDriver {
  self.fallback
}

///|
pub impl @caps_vision.VisionDriver for WindowsVisionDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_vision.VisionDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_vision.VisionDriver for WindowsVisionDriver with fn analyze_image(
  self,
  bytes,
  mime,
) {
  if self.headless {
    @caps_vision.VisionDriver::analyze_image(self.fallback, bytes, mime)
  } else {
    Err("Windows WinRT Media OCR is not yet bound")
  }
}

///|
pub impl @caps_vision.VisionDriver for WindowsVisionDriver with fn scan_barcodes(
  self,
  bytes,
  symbologies,
) {
  if self.headless {
    @caps_vision.VisionDriver::scan_barcodes(self.fallback, bytes, symbologies)
  } else {
    Err("Windows barcode scanning is not yet bound")
  }
}

// ---------------------------------------------------------------------------
// 10. WindowsGamepadDriver
// ---------------------------------------------------------------------------

///|
/// Windows XInput / `Windows.Gaming.Input` gamepad driver with fallback.
