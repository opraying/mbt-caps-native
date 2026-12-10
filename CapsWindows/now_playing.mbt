///|
/// Platform implementation of `opraying/caps/NowPlaying` (WindowsNowPlayingDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsNowPlayingDriver {
  priv headless : Bool
  priv fallback : @caps_now_playing.MemoryNowPlayingDriver
}

///|
/// Create a new `WindowsNowPlayingDriver`.
pub fn WindowsNowPlayingDriver::new(
  headless~ : Bool = false,
) -> WindowsNowPlayingDriver {
  { headless, fallback: @caps_now_playing.MemoryNowPlayingDriver::new(), }
}

///|
/// Access the underlying `MemoryNowPlayingDriver` for remote-command simulation.
pub fn WindowsNowPlayingDriver::fallback(
  self : WindowsNowPlayingDriver,
) -> @caps_now_playing.MemoryNowPlayingDriver {
  self.fallback
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WindowsNowPlayingDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WindowsNowPlayingDriver with fn set_info(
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
pub impl @caps_now_playing.NowPlayingDriver for WindowsNowPlayingDriver with fn clear(
  self,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::clear(self.fallback)
  }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WindowsNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  if self.headless {
    @caps_now_playing.NowPlayingDriver::on_command(self.fallback, cb)
  }
}

// ---------------------------------------------------------------------------
// 9. WindowsVisionDriver
// ---------------------------------------------------------------------------

///|
/// Windows on-device Vision driver (`Windows.Media.Ocr` / barcode bridge with fallback).
