///|
/// Platform implementation of `opraying/caps/WebRtc` (TvOsUnsupportedWebRtcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedWebRtcDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedWebRtcDriver::new() -> TvOsUnsupportedWebRtcDriver {
  { _pad: (), }
}

///|
pub impl @caps_webrtc.WebRtcDriver for TvOsUnsupportedWebRtcDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_webrtc.WebRtcDriver for TvOsUnsupportedWebRtcDriver with fn create_peer(
  _self,
  _spec,
) {
  Err("tvOS does not include a native WebRTC peer driver")
}

///|
