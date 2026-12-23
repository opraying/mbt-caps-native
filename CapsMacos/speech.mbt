///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/Speech` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosSpeechDriver = @apple_common.AppleSpeechDriver

///|
pub fn macos_speech_driver(
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
) -> MacosSpeechDriver {
  @apple_common.AppleSpeechDriver::new(headless~, runtime_available=true, wake~)
}
