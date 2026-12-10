///|
/// Wave D browser drivers for `opraying/caps/WebRtc` (`WebRtcBrowserDriver`) and
/// `opraying/caps/Camera` (`WebCameraDriver`).
///
/// Both drivers call real W3C WebRTC / MediaDevices APIs when available and
/// fail honestly (`Err(...)` / `false`) in Node/SSR or non-secure browser
/// contexts — never substituting fake in-memory connections or synthetic frames.

// ============================================================================
// 1. WebRtcBrowserDriver (`RTCPeerConnection` + `RTCDataChannel` + `MediaDevices`)
// ============================================================================

///|
extern "js" fn js_wrtc_is_available() -> Bool =
  #| () => typeof RTCPeerConnection === "function"

///|
extern "js" fn js_wrtc_create_peer(
  ice_json : String,
  want_audio : Bool,
  want_video : Bool,
  want_screen : Bool,
  on_state : (String) -> Unit,
  on_remote_dc : (String, @JsRuntime.Any, String) -> Unit,
) -> @JsRuntime.Any =
  #| (iceJson, wantAudio, wantVideo, wantScreen, onState, onRemoteDc) => {
  #|   if (typeof RTCPeerConnection !== "function") return null;
  #|   let iceServers = [];
  #|   try { iceServers = JSON.parse(String(iceJson || "[]")); } catch {}
  #|   const pc = new RTCPeerConnection({ iceServers });
  #|   const box = { pc, localStreams: [], localSdpOffer: "", localSdpAnswer: "", lastErr: "" };
  #|   const emitState = () => {
  #|     const st = String(pc.connectionState || pc.iceConnectionState || "new");
  #|     try { onState(st); } catch {}
  #|   };
  #|   pc.onconnectionstatechange = emitState;
  #|   pc.oniceconnectionstatechange = emitState;
  #|   pc.ondatachannel = (ev) => {
  #|     try {
  #|       if (ev && ev.channel) onRemoteDc(String(ev.channel.label || ""), ev.channel, String(ev.channel.readyState || "connecting"));
  #|     } catch {}
  #|   };
  #|   if ((wantAudio || wantVideo) && typeof navigator !== "undefined" && navigator.mediaDevices && typeof navigator.mediaDevices.getUserMedia === "function") {
  #|     navigator.mediaDevices.getUserMedia({ audio: Boolean(wantAudio), video: Boolean(wantVideo) }).then((stream) => {
  #|       box.localStreams.push(stream);
  #|       for (const track of stream.getTracks()) pc.addTrack(track, stream);
  #|     }).catch((e) => { box.lastErr = String(e && e.message ? e.message : e); });
  #|   }
  #|   if (wantScreen && typeof navigator !== "undefined" && navigator.mediaDevices && typeof navigator.mediaDevices.getDisplayMedia === "function") {
  #|     navigator.mediaDevices.getDisplayMedia({ video: true, audio: false }).then((stream) => {
  #|       box.localStreams.push(stream);
  #|       for (const track of stream.getTracks()) { track.__hostScreen = true; pc.addTrack(track, stream); }
  #|     }).catch((e) => { box.lastErr = String(e && e.message ? e.message : e); });
  #|   }
  #|   return box;
  #| }

///|
extern "js" fn js_wrtc_is_null(v : @JsRuntime.Any) -> Bool =
  #| (v) => v === null || v === undefined

///|
extern "js" fn js_wrtc_request_sdp(
  box : @JsRuntime.Any,
  is_answer : Bool,
  on_ready : () -> Unit,
) -> String =
  #| (box, isAnswer, onReady) => {
  #|   if (!box || !box.pc) return "";
  #|   const cached = isAnswer ? box.localSdpAnswer : box.localSdpOffer;
  #|   if (cached) return String(cached);
  #|   const pc = box.pc;
  #|   if (pc.localDescription && pc.localDescription.sdp) {
  #|     const wantType = isAnswer ? "answer" : "offer";
  #|     if (pc.localDescription.type === wantType) return String(pc.localDescription.sdp);
  #|   }
  #|   const p = isAnswer ? pc.createAnswer() : pc.createOffer();
  #|   Promise.resolve(p).then(async (desc) => {
  #|     await pc.setLocalDescription(desc);
  #|     if (isAnswer) box.localSdpAnswer = String(desc && desc.sdp ? desc.sdp : "");
  #|     else box.localSdpOffer = String(desc && desc.sdp ? desc.sdp : "");
  #|     try { onReady(); } catch {}
  #|   }).catch((e) => {
  #|     box.lastErr = String(e && e.message ? e.message : e);
  #|     try { onReady(); } catch {}
  #|   });
  #|   return "";
  #| }

///|
extern "js" fn js_wrtc_set_remote_desc(
  box : @JsRuntime.Any,
  sdp_type : String,
  sdp : String,
  on_wake : () -> Unit,
) -> String =
  #| (box, sdpType, sdp, onWake) => {
  #|   if (!box || !box.pc) return "peer connection is closed";
  #|   try {
  #|     Promise.resolve(box.pc.setRemoteDescription({ type: String(sdpType), sdp: String(sdp) }))
  #|       .then(() => { try { onWake(); } catch {} })
  #|       .catch((e) => { box.lastErr = String(e && e.message ? e.message : e); try { onWake(); } catch {} });
  #|     return "";
  #|   } catch (e) {
  #|     return String(e && e.message ? e.message : e);
  #|   }
  #| }

///|
extern "js" fn js_wrtc_add_ice(
  box : @JsRuntime.Any,
  cand_json : String,
) -> String =
  #| (box, candJson) => {
  #|   if (!box || !box.pc) return "peer connection is closed";
  #|   try {
  #|     let cand = String(candJson);
  #|     try {
  #|       const parsed = JSON.parse(cand);
  #|       if (parsed && typeof parsed === "object") cand = parsed;
  #|     } catch {
  #|       cand = { candidate: cand };
  #|     }
  #|     Promise.resolve(box.pc.addIceCandidate(cand)).catch((e) => {
  #|       box.lastErr = String(e && e.message ? e.message : e);
  #|     });
  #|     return "";
  #|   } catch (e) {
  #|     return String(e && e.message ? e.message : e);
  #|   }
  #| }

///|
extern "js" fn js_wrtc_open_dc(
  box : @JsRuntime.Any,
  label : String,
  ordered : Bool,
  on_state : (String) -> Unit,
) -> @JsRuntime.Any =
  #| (box, label, ordered, onState) => {
  #|   if (!box || !box.pc) return null;
  #|   try {
  #|     const dc = box.pc.createDataChannel(String(label), { ordered: Boolean(ordered) });
  #|     const emit = () => { try { onState(String(dc.readyState || "connecting")); } catch {} };
  #|     dc.onopen = emit;
  #|     dc.onclose = emit;
  #|     dc.onerror = emit;
  #|     return dc;
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
extern "js" fn js_wrtc_dc_state(dc : @JsRuntime.Any) -> String =
  #| (dc) => (dc && typeof dc.readyState === "string") ? dc.readyState : "closed"

///|
extern "js" fn js_wrtc_dc_send_text(
  dc : @JsRuntime.Any,
  text : String,
) -> String =
  #| (dc, text) => {
  #|   if (!dc || dc.readyState !== "open") return "data channel is not open";
  #|   try { dc.send(String(text)); return ""; } catch (e) { return String(e && e.message ? e.message : e); }
  #| }

///|
extern "js" fn js_wrtc_dc_send_bytes(
  dc : @JsRuntime.Any,
  data : Bytes,
) -> String =
  #| (dc, data) => {
  #|   if (!dc || dc.readyState !== "open") return "data channel is not open";
  #|   try { dc.send(data); return ""; } catch (e) { return String(e && e.message ? e.message : e); }
  #| }

///|
extern "js" fn js_wrtc_set_media_enabled(
  box : @JsRuntime.Any,
  kind : String,
  enabled : Bool,
) -> Bool =
  #| (box, kind, enabled) => {
  #|   if (!box || !box.pc) return false;
  #|   try {
  #|     const senders = typeof box.pc.getSenders === "function" ? box.pc.getSenders() : [];
  #|     for (const s of senders) {
  #|       const t = s && s.track;
  #|       if (!t) continue;
  #|       if (kind === "screen" && t.__hostScreen) t.enabled = Boolean(enabled);
  #|       else if (kind === "audio" && t.kind === "audio") t.enabled = Boolean(enabled);
  #|       else if (kind === "video" && t.kind === "video" && !t.__hostScreen) t.enabled = Boolean(enabled);
  #|     }
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_wrtc_close_peer(box : @JsRuntime.Any) -> Unit =
  #| (box) => {
  #|   if (!box) return;
  #|   try {
  #|     if (Array.isArray(box.localStreams)) {
  #|       for (const s of box.localStreams) {
  #|         if (s && typeof s.getTracks === "function") {
  #|           for (const t of s.getTracks()) { try { t.stop(); } catch {} }
  #|         }
  #|       }
  #|     }
  #|     if (box.pc && typeof box.pc.close === "function") box.pc.close();
  #|   } catch {}
  #| }

///|
fn wrtc_parse_session_state(raw : String) -> @caps_webrtc.RtcSessionState {
  match raw {
    "new" => New
    "connecting" | "checking" => Connecting
    "connected" | "completed" => Connected
    "disconnected" => Disconnected
    "closed" => Closed
    "failed" => Failed("WebRTC ICE/DTLS connection failed")
    other => Failed(other)
  }
}

///|
fn wrtc_parse_dc_state(raw : String) -> @caps_webrtc.RtcDataChannelState {
  match raw {
    "open" => Open
    "closing" => Closing
    "closed" => Closed
    _ => Connecting
  }
}

///|
fn wrtc_ice_servers_json(servers : Array[@caps_webrtc.IceServer]) -> String {
  let arr : Array[Json] = []
  for s in servers {
    let m : Map[String, Json] = Map([])
    let urls : Array[Json] = []
    for u in s.urls {
      urls.push(Json::string(u))
    }
    m.set("urls", Json::array(urls))
    match s.username {
      Some(u) => m.set("username", Json::string(u))
      None => ()
    }
    match s.credential {
      Some(c) => m.set("credential", Json::string(c))
      None => ()
    }
    arr.push(Json::object(m))
  }
  Json::array(arr).stringify()
}

///|
priv struct WebRtcPeerRecord {
  handle : @JsRuntime.Any
  mut state : @caps_webrtc.RtcSessionState
  channels : Map[String, @JsRuntime.Any]
  channel_states : Map[String, @caps_webrtc.RtcDataChannelState]
}

///|
pub struct WebRtcBrowserDriver {
  priv peers : Map[String, WebRtcPeerRecord]
  priv on_wake : () -> Unit
}

///|
pub fn WebRtcBrowserDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebRtcBrowserDriver {
  { peers: Map([]), on_wake, }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn is_available(
  _self,
) {
  js_wrtc_is_available()
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn create_peer(
  self,
  spec,
) {
  match spec.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !js_wrtc_is_available() {
    return Err("caps-web: RTCPeerConnection is unavailable in this environment")
  }
  if self.peers.contains(spec.peer_id) {
    return Err("caps-web: peer already exists: \{spec.peer_id}")
  }
  let rec : WebRtcPeerRecord = {
    handle: @JsRuntime.null(),
    state: New,
    channels: Map([]),
    channel_states: Map([]),
  }
  let box = js_wrtc_create_peer(
    wrtc_ice_servers_json(spec.ice_servers),
    spec.tracks.audio,
    spec.tracks.video,
    spec.tracks.screen_share,
    fn(st) {
      rec.state = wrtc_parse_session_state(st)
      (self.on_wake)()
    },
    fn(label, dc, st) {
      rec.channels.set(label, dc)
      rec.channel_states.set(label, wrtc_parse_dc_state(st))
      (self.on_wake)()
    },
  )
  if js_wrtc_is_null(box) {
    return Err("caps-web: failed to construct RTCPeerConnection")
  }
  self.peers.set(spec.peer_id, { ..rec, handle: box, })
  Ok(())
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn create_offer(
  self,
  peer_id,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  let sdp = js_wrtc_request_sdp(rec.handle, false, self.on_wake)
  if sdp == "" {
    Err("caps-web: WebRTC offer generation dispatched asynchronously")
  } else {
    Ok(sdp)
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn create_answer(
  self,
  peer_id,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  let sdp = js_wrtc_request_sdp(rec.handle, true, self.on_wake)
  if sdp == "" {
    Err("caps-web: WebRTC answer generation dispatched asynchronously")
  } else {
    Ok(sdp)
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn set_remote_description(
  self,
  peer_id,
  sdp_type,
  sdp,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  if sdp.trim().to_owned() == "" {
    return Err("caps-web: remote SDP must not be empty")
  }
  let kind = match sdp_type {
    Offer => "offer"
    Answer => "answer"
  }
  let err = js_wrtc_set_remote_desc(rec.handle, kind, sdp, self.on_wake)
  if err == "" {
    Ok(())
  } else {
    Err("caps-web: setRemoteDescription failed: \{err}")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn add_ice_candidate(
  self,
  peer_id,
  candidate,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  if candidate.trim().to_owned() == "" {
    return Err("caps-web: ICE candidate must not be empty")
  }
  let err = js_wrtc_add_ice(rec.handle, candidate)
  if err == "" {
    Ok(())
  } else {
    Err("caps-web: addIceCandidate failed: \{err}")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn open_data_channel(
  self,
  peer_id,
  label,
  ordered,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  if label.trim().to_owned() == "" {
    return Err("caps-web: data channel label must not be empty")
  }
  let dc = js_wrtc_open_dc(rec.handle, label, ordered, fn(st) {
    rec.channel_states.set(label, wrtc_parse_dc_state(st))
    (self.on_wake)()
  })
  if js_wrtc_is_null(dc) {
    return Err("caps-web: createDataChannel failed for '\{label}'")
  }
  rec.channels.set(label, dc)
  rec.channel_states.set(label, wrtc_parse_dc_state(js_wrtc_dc_state(dc)))
  Ok(())
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn data_channel_state(
  self,
  peer_id,
  label,
) {
  match self.peers.get(peer_id) {
    Some(rec) =>
      match rec.channels.get(label) {
        Some(dc) => Some(wrtc_parse_dc_state(js_wrtc_dc_state(dc)))
        None => rec.channel_states.get(label)
      }
    None => None
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn send_data(
  self,
  peer_id,
  label,
  msg,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  let dc = match rec.channels.get(label) {
    Some(c) => c
    None => return Err("caps-web: unknown data channel: \{label}")
  }
  let err = match msg {
    Text(s) => js_wrtc_dc_send_text(dc, s)
    Binary(b) => js_wrtc_dc_send_bytes(dc, b)
  }
  if err == "" {
    Ok(())
  } else {
    Err("caps-web: send_data failed: \{err}")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn set_media_enabled(
  self,
  peer_id,
  kind,
  enabled,
) {
  let rec = match self.peers.get(peer_id) {
    Some(r) => r
    None => return Err("caps-web: unknown WebRTC peer: \{peer_id}")
  }
  let k = match kind {
    Audio => "audio"
    Video => "video"
    ScreenShare => "screen"
  }
  if js_wrtc_set_media_enabled(rec.handle, k, enabled) {
    Ok(())
  } else {
    Err("caps-web: failed to update media track state")
  }
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn peer_state(
  self,
  peer_id,
) {
  self.peers.get(peer_id).map(fn(r) { r.state })
}

///|
pub impl @caps_webrtc.WebRtcDriver for WebRtcBrowserDriver with fn close_peer(
  self,
  peer_id,
) {
  match self.peers.get(peer_id) {
    Some(rec) => {
      js_wrtc_close_peer(rec.handle)
      rec.state = Closed
      self.peers.remove(peer_id)
      true
    }
    None => false
  }
}

// ============================================================================
// 2. WebCameraDriver (`navigator.mediaDevices.getUserMedia` + Canvas capture)
// ============================================================================

///|
extern "js" fn js_wcam_is_supported() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.mediaDevices && typeof navigator.mediaDevices.getUserMedia === "function"

///|
extern "js" fn js_wcam_open_preview(
  el : @JsRuntime.Any,
  facing : String,
  width : Int32,
  height : Int32,
  torch : Bool,
  on_wake : () -> Unit,
) -> @JsRuntime.Any =
  #| (el, facing, width, height, torch, onWake) => {
  #|   if (typeof navigator === "undefined" || !navigator.mediaDevices || typeof navigator.mediaDevices.getUserMedia !== "function") return null;
  #|   let video = null;
  #|   if (el && el.tagName === "VIDEO") video = el;
  #|   else if (el && typeof el.querySelector === "function") video = el.querySelector("video");
  #|   if (!video && typeof document !== "undefined" && typeof document.createElement === "function") {
  #|     video = document.createElement("video");
  #|     video.autoplay = true;
  #|     video.playsInline = true;
  #|     video.muted = true;
  #|   }
  #|   const box = { video, stream: null, ready: false, err: "", barcodes: [] };
  #|   const constraints = {
  #|     audio: false,
  #|     video: {
  #|       facingMode: facing === "front" ? "user" : facing === "back" ? "environment" : undefined,
  #|       width: width > 0 ? { ideal: width } : undefined,
  #|       height: height > 0 ? { ideal: height } : undefined,
  #|     },
  #|   };
  #|   navigator.mediaDevices.getUserMedia(constraints).then((stream) => {
  #|     box.stream = stream;
  #|     if (torch) {
  #|       const vt = stream.getVideoTracks()[0];
  #|       if (vt && typeof vt.applyConstraints === "function") {
  #|         vt.applyConstraints({ advanced: [{ torch: true }] }).catch(() => {});
  #|       }
  #|     }
  #|     if (video) {
  #|       video.srcObject = stream;
  #|       Promise.resolve(video.play && video.play()).catch(() => {});
  #|     }
  #|     box.ready = true;
  #|     try { onWake(); } catch {}
  #|   }).catch((e) => {
  #|     box.err = String(e && e.message ? e.message : e);
  #|     try { onWake(); } catch {}
  #|   });
  #|   return box;
  #| }

///|
extern "js" fn js_wcam_destroy_preview(box : @JsRuntime.Any) -> Unit =
  #| (box) => {
  #|   if (!box) return;
  #|   try {
  #|     if (box.stream && typeof box.stream.getTracks === "function") {
  #|       for (const t of box.stream.getTracks()) { try { t.stop(); } catch {} }
  #|     }
  #|     if (box.video) box.video.srcObject = null;
  #|     box.ready = false;
  #|   } catch {}
  #| }

///|
extern "js" fn js_wcam_capture_rgba(
  box : @JsRuntime.Any,
  out_meta : FixedArray[Int32],
) -> Bytes =
  #| (box, outMeta) => {
  #|   outMeta[0] = 0; outMeta[1] = 0;
  #|   if (!box || !box.ready || !box.video) return new Uint8Array(0);
  #|   const v = box.video;
  #|   const w = (v.videoWidth | 0);
  #|   const h = (v.videoHeight | 0);
  #|   if (w <= 0 || h <= 0 || typeof document === "undefined") return new Uint8Array(0);
  #|   try {
  #|     const c = document.createElement("canvas");
  #|     c.width = w;
  #|     c.height = h;
  #|     const ctx = c.getContext("2d");
  #|     if (!ctx) return new Uint8Array(0);
  #|     ctx.drawImage(v, 0, 0, w, h);
  #|     const img = ctx.getImageData(0, 0, w, h);
  #|     outMeta[0] = w;
  #|     outMeta[1] = h;
  #|     return new Uint8Array(img.data.buffer, img.data.byteOffset, img.data.byteLength);
  #|   } catch {
  #|     return new Uint8Array(0);
  #|   }
  #| }

///|
extern "js" fn js_wcam_poll_barcodes(
  box : @JsRuntime.Any,
) -> FixedArray[String] =
  #| (box) => {
  #|   if (!box || !box.ready || !box.video) return [];
  #|   if (typeof BarcodeDetector === "function" && !box._detecting) {
  #|     box._detecting = true;
  #|     try {
  #|       const det = box._detector || (box._detector = new BarcodeDetector());
  #|       Promise.resolve(det.detect(box.video)).then((items) => {
  #|         const flat = [];
  #|         for (const it of items || []) {
  #|           flat.push(String(it.format || "unknown"), String(it.rawValue || ""));
  #|         }
  #|         box.barcodes = flat;
  #|         box._detecting = false;
  #|       }).catch(() => { box._detecting = false; });
  #|     } catch {
  #|       box._detecting = false;
  #|     }
  #|   }
  #|   return Array.isArray(box.barcodes) ? box.barcodes : [];
  #| }

///|
pub struct WebCameraDriver {
  store : WebIndexedDbStore
  lookup_el : (Int32) -> @JsRuntime.Any?
  on_wake : () -> Unit
  mut next_handle : Int32
  previews : Map[Int32, @JsRuntime.Any]
}

///|
pub fn WebCameraDriver::new(
  store~ : WebIndexedDbStore,
  lookup_el~ : (Int32) -> @JsRuntime.Any? = web_lookup_data_node_id,
  on_wake~ : () -> Unit = fn() { () },
) -> WebCameraDriver {
  { store, lookup_el, on_wake, next_handle: 1, previews: Map([]), }
}

///|
pub impl @caps_camera.CameraDriver for WebCameraDriver with fn is_supported(
  _self,
) {
  js_wcam_is_supported()
}

///|
pub impl @caps_camera.CameraDriver for WebCameraDriver with fn create_preview(
  self,
  node_id,
  cfg,
) {
  if !js_wcam_is_supported() {
    return Err(
      "caps-web: navigator.mediaDevices.getUserMedia is unavailable in this environment",
    )
  }
  let el = match (self.lookup_el)(node_id) {
    Some(e) => e
    None => @JsRuntime.null()
  }
  let facing = match cfg.facing {
    Front => "front"
    Back => "back"
    External => "external"
  }
  let box = js_wcam_open_preview(
    el,
    facing,
    cfg.width,
    cfg.height,
    cfg.torch,
    self.on_wake,
  )
  if js_wrtc_is_null(box) {
    return Err("caps-web: failed to open browser camera preview")
  }
  let handle = self.next_handle
  self.next_handle += 1
  self.previews.set(handle, box)
  Ok(handle)
}

///|
pub impl @caps_camera.CameraDriver for WebCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  match self.previews.get(handle) {
    Some(box) => {
      js_wcam_destroy_preview(box)
      self.previews.remove(handle)
    }
    None => ()
  }
}

///|
pub impl @caps_camera.CameraDriver for WebCameraDriver with fn take_photo(
  self,
  handle,
) {
  let box = match self.previews.get(handle) {
    Some(b) => b
    None => return Err("caps-web: unknown camera preview handle: \{handle}")
  }
  let meta = FixedArray::make(2, 0)
  let rgba = js_wcam_capture_rgba(box, meta)
  let w = meta[0]
  let h = meta[1]
  if w <= 0 || h <= 0 || rgba.length() == 0 {
    return Err(
      "caps-web: camera preview stream is not ready for synchronous frame capture",
    )
  }
  let img = match @caps_imageedit.RgbaImage::new(w, h, rgba) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let png = @caps_imageedit.encode_rgba_png(img)
  let path : String? = if self.store.has_persistent_backing() {
    Some(self.store.put_bytes("camera/photo_\{handle}.png", png))
  } else {
    None
  }
  Ok({ width: w, height: h, mime_type: "image/png", bytes: png, path, })
}

///|
pub impl @caps_camera.CameraDriver for WebCameraDriver with fn scan_barcodes(
  self,
  handle,
) {
  let box = match self.previews.get(handle) {
    Some(b) => b
    None => return []
  }
  let flat = js_wcam_poll_barcodes(box)
  let out : Array[@caps_camera.BarcodeResult] = []
  let mut i = 0
  while i + 1 < flat.length() {
    out.push({ format: flat[i], value: flat[i + 1], })
    i += 2
  }
  out
}

///|
pub impl @caps_camera.CameraDriver for WebCameraDriver with fn pick_photos(
  _self,
  _max_count,
) {
  []
}
