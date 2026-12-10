///|
/// Platform implementation of `opraying/caps/WebRtc` (WatchOsUnsupportedWebRtcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedWebRtcDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedWebRtcDriver::new() -> WatchOsUnsupportedWebRtcDriver {
  { _unused: (), }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WatchOsUnsupportedWebRtcDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_webrtc.WebRtcDriver for WatchOsUnsupportedWebRtcDriver with fn create_peer(
  _self,
  _spec,
) {
  Err("WebRTC peer connections are unsupported on watchOS")
}

///|
