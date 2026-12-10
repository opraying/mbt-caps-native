///|
/// Platform implementation of `opraying/caps/NowPlaying` (LinuxNowPlayingDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxNowPlayingDriver {
  priv headless : Bool
  priv fallback : @caps_now_playing.MemoryNowPlayingDriver
}

///|
/// Create a new `LinuxNowPlayingDriver`.
pub fn LinuxNowPlayingDriver::new(
  headless~ : Bool = false,
) -> LinuxNowPlayingDriver {
  { headless, fallback: @caps_now_playing.MemoryNowPlayingDriver::new(), }
}

///|
/// Access the underlying `MemoryNowPlayingDriver` for remote-command simulation.
pub fn LinuxNowPlayingDriver::fallback(
  self : LinuxNowPlayingDriver,
) -> @caps_now_playing.MemoryNowPlayingDriver {
  self.fallback
}

///|
pub impl @caps_now_playing.NowPlayingDriver for LinuxNowPlayingDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for LinuxNowPlayingDriver with fn set_info(
  self,
  info,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::set_info(self.fallback, info)
  } else {
    false
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for LinuxNowPlayingDriver with fn clear(
  self,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::clear(self.fallback)
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for LinuxNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::on_command(self.fallback, cb)
  }
}

// ---------------------------------------------------------------------------
// 9. LinuxVisionDriver
// ---------------------------------------------------------------------------

///|
/// Linux on-device Vision driver (Tesseract/ZBar/ONNX bridge with fallback).
