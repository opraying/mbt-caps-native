///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/NowPlaying` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosNowPlayingDriver = @apple_common.AppleNowPlayingDriver

///|
pub fn macos_now_playing_driver(
  headless~ : Bool = false,
) -> MacosNowPlayingDriver {
  @apple_common.AppleNowPlayingDriver::new(headless~, runtime_available=true)
}
