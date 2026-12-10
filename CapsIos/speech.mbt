///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/Speech` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosSpeechDriver = @apple_common.AppleSpeechDriver

///|
pub fn ios_speech_driver(headless~ : Bool = false) -> IosSpeechDriver {
  @apple_common.AppleSpeechDriver::new(
    headless~,
    runtime_available=@UIKit.is_uikit_available(),
  )
}
