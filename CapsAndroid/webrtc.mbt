///|
/// Platform implementation of `opraying/caps/WebRtc` (AndroidWebRtcDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidWebRtcDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_webrtc.MemoryWebRtcDriver
}

///|
pub fn AndroidWebRtcDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidWebRtcDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_webrtc.MemoryWebRtcDriver::new(available=true),
  }
}

///|
fn AndroidWebRtcDriver::live(self : AndroidWebRtcDriver) -> Bool {
  pd_live(self.headless)
}

///|
fn AndroidWebRtcDriver::forward(
  self : AndroidWebRtcDriver,
  peer : String,
  op : String,
  payload : String,
) -> Result[String, String] {
  match android_webrtc_hook.val {
    Some(h) => (h.signal)(peer, op, payload)
    None => {
      ignore(self)
      Err("webrtc_native_hook_not_registered")
    }
  }
}

///|
fn AndroidWebRtcDriver::forward_unit(
  self : AndroidWebRtcDriver,
  peer : String,
  op : String,
  payload : String,
) -> Result[Unit, String] {
  match self.forward(peer, op, payload) {
    Ok(_) => Ok(())
    Err(e) => Err(e)
  }
}

///|
/// Native -> Dart/JS: delivers an inbound data channel message.
pub fn AndroidWebRtcDriver::on_native_message(
  self : AndroidWebRtcDriver,
  peer_id : String,
  label : String,
  msg : @caps_webrtc.RtcDataMessage,
) -> Bool {
  self.mem.simulate_remote_message(peer_id, label, msg)
}

///|
/// Native -> host: the peer connection dropped.
pub fn AndroidWebRtcDriver::on_native_disconnect(
  self : AndroidWebRtcDriver,
  peer_id : String,
) -> Bool {
  self.mem.simulate_disconnect(peer_id)
}

///|
/// Native -> host: the peer connection recovered.
pub fn AndroidWebRtcDriver::on_native_reconnect(
  self : AndroidWebRtcDriver,
  peer_id : String,
) -> Bool {
  self.mem.simulate_reconnect(peer_id)
}

///|
/// Native -> host: the peer connection failed.
pub fn AndroidWebRtcDriver::on_native_failure(
  self : AndroidWebRtcDriver,
  peer_id : String,
  reason : String,
) -> Bool {
  self.mem.simulate_failure(peer_id, reason)
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn is_available(
  self,
) {
  if self.headless {
    @caps_webrtc.WebRtcDriver::is_available(self.mem)
  } else if self.live() {
    android_webrtc_hook.val is Some(_)
  } else {
    false
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn create_peer(
  self,
  spec,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::create_peer(self.mem, spec)
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  if android_webrtc_hook.val is None {
    return Err("webrtc_native_hook_not_registered")
  }
  match @caps_webrtc.WebRtcDriver::create_peer(self.mem, spec) {
    Err(e) => Err(e)
    Ok(_) =>
      match self.forward_unit(spec.peer_id, "create_peer", spec.peer_id) {
        Ok(_) => Ok(())
        Err(e) => {
          ignore(@caps_webrtc.WebRtcDriver::close_peer(self.mem, spec.peer_id))
          Err(e)
        }
      }
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn create_offer(
  self,
  peer,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::create_offer(self.mem, peer)
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match @caps_webrtc.WebRtcDriver::create_offer(self.mem, peer) {
    Err(e) => Err(e)
    Ok(_) => self.forward(peer, "create_offer", "")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn create_answer(
  self,
  peer,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::create_answer(self.mem, peer)
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match @caps_webrtc.WebRtcDriver::create_answer(self.mem, peer) {
    Err(e) => Err(e)
    Ok(_) => self.forward(peer, "create_answer", "")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn set_remote_description(
  self,
  peer,
  kind,
  sdp,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::set_remote_description(
      self.mem,
      peer,
      kind,
      sdp,
    )
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match
    @caps_webrtc.WebRtcDriver::set_remote_description(self.mem, peer, kind, sdp) {
    Err(e) => Err(e)
    Ok(_) => {
      let op = match kind {
        Offer => "set_remote_offer"
        Answer => "set_remote_answer"
      }
      self.forward_unit(peer, op, sdp)
    }
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn add_ice_candidate(
  self,
  peer,
  candidate,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::add_ice_candidate(
      self.mem,
      peer,
      candidate,
    )
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match
    @caps_webrtc.WebRtcDriver::add_ice_candidate(self.mem, peer, candidate) {
    Err(e) => Err(e)
    Ok(_) => self.forward_unit(peer, "add_ice_candidate", candidate)
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn open_data_channel(
  self,
  peer,
  label,
  ordered,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::open_data_channel(
      self.mem,
      peer,
      label,
      ordered,
    )
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match
    @caps_webrtc.WebRtcDriver::open_data_channel(self.mem, peer, label, ordered) {
    Err(e) => Err(e)
    Ok(_) =>
      self.forward_unit(
        peer,
        if ordered {
          "open_data_channel_ordered"
        } else {
          "open_data_channel_unordered"
        },
        label,
      )
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn data_channel_state(
  self,
  peer,
  label,
) {
  if !self.headless && !self.live() {
    return None
  }
  @caps_webrtc.WebRtcDriver::data_channel_state(self.mem, peer, label)
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn send_data(
  self,
  peer,
  label,
  msg,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::send_data(self.mem, peer, label, msg)
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match @caps_webrtc.WebRtcDriver::send_data(self.mem, peer, label, msg) {
    Err(e) => Err(e)
    Ok(_) =>
      match android_webrtc_hook.val {
        Some(h) => (h.send_data)(peer, label, msg)
        None => Err("webrtc_native_hook_not_registered")
      }
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn set_media_enabled(
  self,
  peer,
  kind,
  enabled,
) {
  if self.headless {
    return @caps_webrtc.WebRtcDriver::set_media_enabled(
      self.mem,
      peer,
      kind,
      enabled,
    )
  }
  if !self.live() {
    return Err("Android WebRTC requires Android JNI runtime")
  }
  match
    @caps_webrtc.WebRtcDriver::set_media_enabled(self.mem, peer, kind, enabled) {
    Err(e) => Err(e)
    Ok(_) => {
      let k = match kind {
        Audio => "audio"
        Video => "video"
        ScreenShare => "screen_share"
      }
      self.forward_unit(
        peer,
        "set_media_\{k}",
        if enabled {
          "on"
        } else {
          "off"
        },
      )
    }
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn peer_state(
  self,
  peer,
) {
  if !self.headless && !self.live() {
    return None
  }
  @caps_webrtc.WebRtcDriver::peer_state(self.mem, peer)
}

///|
pub impl @caps_webrtc.WebRtcDriver for AndroidWebRtcDriver with fn close_peer(
  self,
  peer,
) {
  if !self.headless && !self.live() {
    return false
  }
  let closed = @caps_webrtc.WebRtcDriver::close_peer(self.mem, peer)
  if closed && self.live() {
    // Best-effort native teardown; the local session is already closed.
    ignore(self.forward(peer, "close_peer", ""))
  }
  closed
}

// ============================================================================
// 7. AndroidMapsDriver
// ============================================================================

///|
/// Android Maps / Android Auto rendering bridge installed by the app shell.
pub(all) struct AndroidMapsBridge {
  apply_camera : (@caps_maps.MapCamera) -> Result[Unit, String]
  apply_markers : (Array[@caps_maps.MapMarker]) -> Result[Unit, String]
  apply_shapes : (Array[@caps_maps.MapShape]) -> Result[Unit, String]
  car_connected : () -> Bool
  car_navigation : (@caps_maps.CarNavState) -> Result[Unit, String]
}

///|
let android_maps_bridge : Ref[AndroidMapsBridge?] = { val: None, }

///|
/// Registers (or detaches with `None`) the Maps / Android Auto bridge.
pub fn set_android_maps_bridge(bridge : AndroidMapsBridge?) -> Unit {
  android_maps_bridge.val = bridge
}

///|
/// Maps driver: camera / markers / shapes / car navigation state is validated and
/// stored by the portable driver, then mirrored into the bridge on Android.
