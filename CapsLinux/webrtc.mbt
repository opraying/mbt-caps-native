///|
/// Platform implementation of `opraying/caps/WebRtc` (LinuxWebRtcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxWebRtcDriver {
  priv headless : Bool
  priv fallback : @caps_webrtc.MemoryWebRtcDriver
}

///|
pub fn LinuxWebRtcDriver::new(
  headless~ : Bool = false,
  available~ : Bool? = None,
) -> LinuxWebRtcDriver {
  let eff = match available {
    Some(a) => a
    None => !headless
  }
  { headless, fallback: @caps_webrtc.MemoryWebRtcDriver::new(available=eff), }
}

///|
pub fn LinuxWebRtcDriver::headless(self : LinuxWebRtcDriver) -> Bool {
  self.headless
}

///|
pub fn LinuxWebRtcDriver::fallback(
  self : LinuxWebRtcDriver,
) -> @caps_webrtc.MemoryWebRtcDriver {
  self.fallback
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn is_available(
  self,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn create_peer(
  self,
  spec,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::create_peer(self.fallback, spec)
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn create_offer(
  self,
  peer_id,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::create_offer(self.fallback, peer_id)
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn create_answer(
  self,
  peer_id,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::create_answer(self.fallback, peer_id)
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn set_remote_description(
  self,
  peer_id,
  kind,
  sdp,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::set_remote_description(
      self.fallback,
      peer_id,
      kind,
      sdp,
    )
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn add_ice_candidate(
  self,
  peer_id,
  candidate,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::add_ice_candidate(
      self.fallback,
      peer_id,
      candidate,
    )
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn open_data_channel(
  self,
  peer_id,
  label,
  ordered,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::open_data_channel(
      self.fallback,
      peer_id,
      label,
      ordered,
    )
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn data_channel_state(
  self,
  peer_id,
  label,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::data_channel_state(self.fallback, peer_id, label)
  } else {
    None
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn send_data(
  self,
  peer_id,
  label,
  msg,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::send_data(self.fallback, peer_id, label, msg)
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn set_media_enabled(
  self,
  peer_id,
  kind,
  enabled,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::set_media_enabled(
      self.fallback,
      peer_id,
      kind,
      enabled,
    )
  } else {
    Err("Linux native WebRTC stack is not yet bound")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn peer_state(
  self,
  peer_id,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::peer_state(self.fallback, peer_id)
  } else {
    None
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for LinuxWebRtcDriver with fn close_peer(
  self,
  peer_id,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::close_peer(self.fallback, peer_id)
  } else {
    false
  }
}

// ---------------------------------------------------------------------------
// 7. LinuxMapsDriver
// ---------------------------------------------------------------------------

///|
/// Linux `MapsDriver`. Maps render in a WebKitGTK-hosted tile surface, so the
/// driver is available on a desktop session; camera/markers/shapes state is
/// kept in-process.
