///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/NowPlaying` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosNowPlayingDriver = @apple_common.AppleNowPlayingDriver

///|
pub fn ios_now_playing_driver(headless~ : Bool = false) -> IosNowPlayingDriver {
  @apple_common.AppleNowPlayingDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
