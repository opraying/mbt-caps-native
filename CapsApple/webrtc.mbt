///|
/// Shared Apple-family implementation of `opraying/caps/WebRtc`.
/// iOS and macOS construct this type from a thin adapter; the public
/// platform identity stays `ios` / `macos` (not this module's name).
pub struct AppleWebRtcDriver {
  headless : Bool
  mem : @caps_webrtc.MemoryWebRtcDriver
  fb : &@caps_webrtc.WebRtcDriver
  mut signaling_hook : ((String, String, String) -> Unit)?
  mut media_hook : ((String, @caps_webrtc.RtcMediaKind, Bool) -> Unit)?
}

///|
pub fn AppleWebRtcDriver::new(headless~ : Bool = false) -> AppleWebRtcDriver {
  let mem = @caps_webrtc.MemoryWebRtcDriver::new(available=true)
  { headless, mem, fb: mem, signaling_hook: None, media_hook: None, }
}

///|
pub fn AppleWebRtcDriver::fallback(
  self : AppleWebRtcDriver,
) -> @caps_webrtc.MemoryWebRtcDriver {
  self.mem
}

///|
/// Called with `(peer_id, "offer" | "answer" | "candidate", payload)`.
pub fn AppleWebRtcDriver::set_signaling_hook(
  self : AppleWebRtcDriver,
  hook : ((String, String, String) -> Unit)?,
) -> Unit {
  self.signaling_hook = hook
}

///|
/// Called when a media track is enabled / disabled on a peer.
pub fn AppleWebRtcDriver::set_media_hook(
  self : AppleWebRtcDriver,
  hook : ((String, @caps_webrtc.RtcMediaKind, Bool) -> Unit)?,
) -> Unit {
  self.media_hook = hook
}

///|
fn AppleWebRtcDriver::signal(
  self : AppleWebRtcDriver,
  peer : String,
  kind : String,
  payload : String,
) -> Unit {
  match self.signaling_hook {
    Some(h) => h(peer, kind, payload)
    None => ()
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn is_available(
  self,
) {
  if self.headless {
    return self.fb.is_available()
  }
  false
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn create_peer(
  self,
  spec,
) {
  if self.headless {
    return self.fb.create_peer(spec)
  }
  ignore(spec)
  Err("native WebRTC engine is not linked on Apple host")
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn create_offer(
  self,
  peer,
) {
  if !self.headless {
    ignore(peer)
    return Err("native WebRTC engine is not linked on Apple host")
  }
  let r = self.fb.create_offer(peer)
  match r {
    Ok(sdp) => self.signal(peer, "offer", sdp)
    Err(_) => ()
  }
  r
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn create_answer(
  self,
  peer,
) {
  if !self.headless {
    ignore(peer)
    return Err("native WebRTC engine is not linked on Apple host")
  }
  let r = self.fb.create_answer(peer)
  match r {
    Ok(sdp) => self.signal(peer, "answer", sdp)
    Err(_) => ()
  }
  r
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn set_remote_description(
  self,
  peer,
  kind,
  sdp,
) {
  if self.headless {
    return self.fb.set_remote_description(peer, kind, sdp)
  }
  ignore(peer)
  ignore(kind)
  ignore(sdp)
  Err("native WebRTC engine is not linked on Apple host")
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn add_ice_candidate(
  self,
  peer,
  candidate,
) {
  if !self.headless {
    ignore(peer)
    ignore(candidate)
    return Err("native WebRTC engine is not linked on Apple host")
  }
  let r = self.fb.add_ice_candidate(peer, candidate)
  match r {
    Ok(_) => self.signal(peer, "candidate", candidate)
    Err(_) => ()
  }
  r
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn open_data_channel(
  self,
  peer,
  label,
  ordered,
) {
  if self.headless {
    return self.fb.open_data_channel(peer, label, ordered)
  }
  ignore(peer)
  ignore(label)
  ignore(ordered)
  Err("native WebRTC engine is not linked on Apple host")
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn data_channel_state(
  self,
  peer,
  label,
) {
  if self.headless {
    return self.fb.data_channel_state(peer, label)
  }
  ignore(peer)
  ignore(label)
  None
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn send_data(
  self,
  peer,
  label,
  msg,
) {
  if self.headless {
    return self.fb.send_data(peer, label, msg)
  }
  ignore(peer)
  ignore(label)
  ignore(msg)
  Err("native WebRTC engine is not linked on Apple host")
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn set_media_enabled(
  self,
  peer,
  kind,
  enabled,
) {
  if !self.headless {
    ignore(peer)
    ignore(kind)
    ignore(enabled)
    return Err("native WebRTC engine is not linked on Apple host")
  }
  let r = self.fb.set_media_enabled(peer, kind, enabled)
  match r {
    Ok(_) =>
      match self.media_hook {
        Some(h) => h(peer, kind, enabled)
        None => ()
      }
    Err(_) => ()
  }
  r
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn peer_state(
  self,
  peer,
) {
  if self.headless {
    return self.fb.peer_state(peer)
  }
  ignore(peer)
  None
}

///|
pub impl @caps_webrtc.WebRtcDriver for AppleWebRtcDriver with fn close_peer(
  self,
  peer,
) {
  if self.headless {
    return self.fb.close_peer(peer)
  }
  ignore(peer)
  false
}

// ============================================================================
// 7. Maps (`MapKit` + `CarPlay` state + marker clustering)
// ============================================================================

///|
