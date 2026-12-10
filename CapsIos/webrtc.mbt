///|
/// Thin iOS adapter over the shared Apple-family `opraying/caps/WebRtc` driver.
/// Native calls are gated by UIKit availability, matching the previous `ios_native_active` helper.
pub type IosWebRtcDriver = @apple_common.AppleWebRtcDriver

///|
pub fn ios_web_rtc_driver(headless~ : Bool = false) -> IosWebRtcDriver {
  @apple_common.AppleWebRtcDriver::new(headless~)
}
