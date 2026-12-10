///|
/// Thin macOS adapter over the shared Apple-family `opraying/caps/WebRtc` driver.
/// Native calls are gated only by `headless` (`runtime_available=true`), matching the previous macOS drivers.
pub type MacosWebRtcDriver = @apple_common.AppleWebRtcDriver

///|
pub fn macos_web_rtc_driver(headless~ : Bool = false) -> MacosWebRtcDriver {
  @apple_common.AppleWebRtcDriver::new(headless~)
}
