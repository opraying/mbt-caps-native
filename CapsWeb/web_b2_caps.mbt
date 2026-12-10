///|
/// Scoped Group B2 W3C Web API drivers: Geolocation, Web Share, Vibration
/// Haptics, Media Session (Now Playing), Gamepad, Web Speech (TTS/STT), and
/// Browser Print (`window.print`). Heavy media-streaming graphs (WebRTC,
/// Camera, MediaRecorder, ImageEdit, Vision, Push, Sensors) remain honestly
/// unavailable for Wave D rather than bloating Wave C.

// ---- 1. WebLocationDriver (navigator.geolocation) ----

///|
extern "js" fn js_web_geo_locate(
  high_acc : Bool,
  on_ok : (Double, Double, Double, Double, Double, Double, Double) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (highAcc, onOk, onErr) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.geolocation || typeof navigator.geolocation.getCurrentPosition !== "function") {
  #|       onErr("caps-web: Geolocation API is unavailable");
  #|       return;
  #|     }
  #|     navigator.geolocation.getCurrentPosition(
  #|       (pos) => {
  #|         const c = pos.coords || {};
  #|         onOk(c.latitude || 0, c.longitude || 0, c.altitude || 0, c.accuracy || 0, c.speed || 0, c.heading || 0, pos.timestamp || Date.now());
  #|       },
  #|       (err) => onErr(String(err && err.message ? err.message : "geolocation error")),
  #|       { enableHighAccuracy: Boolean(highAcc) }
  #|     );
  #|   } catch (e) {
  #|     onErr(String(e && e.message ? e.message : e));
  #|   }
  #| }

///|
extern "js" fn js_web_geo_watch(
  high_acc : Bool,
  on_pos : (Double, Double, Double, Double, Double, Double, Double) -> Unit,
) -> Int32 =
  #| (highAcc, onPos) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.geolocation || typeof navigator.geolocation.watchPosition !== "function") return -1;
  #|     return navigator.geolocation.watchPosition(
  #|       (pos) => {
  #|         const c = pos.coords || {};
  #|         onPos(c.latitude || 0, c.longitude || 0, c.altitude || 0, c.accuracy || 0, c.speed || 0, c.heading || 0, pos.timestamp || Date.now());
  #|       },
  #|       () => {},
  #|       { enableHighAccuracy: Boolean(highAcc) }
  #|     ) | 0;
  #|   } catch {
  #|     return -1;
  #|   }
  #| }

///|
extern "js" fn js_web_geo_clear_watch(wid : Int32) -> Unit =
  #| (id) => { try { if (typeof navigator !== "undefined" && navigator.geolocation && typeof navigator.geolocation.clearWatch === "function") navigator.geolocation.clearWatch(id | 0); } catch {} }

///|
pub struct WebLocationDriver {
  priv on_wake : () -> Unit
}

///|
pub fn WebLocationDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebLocationDriver {
  { on_wake, }
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn is_supported(
  _self,
) {
  js_web_has_geolocation()
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn locate(
  self,
  req,
  cb,
) {
  let high = req.precision == @caps_location.LocationPrecision::Precise
  js_web_geo_locate(
    high,
    fn(lat, lon, alt, acc, spd, hdg, ts) {
      cb(
        Ok(
          @caps_location.Coordinates::new(
            lat,
            lon,
            altitude=alt,
            accuracy_m=acc,
            speed_mps=spd,
            heading_deg=hdg,
            timestamp_ms=ts.to_int64(),
          ),
        ),
      )
      (self.on_wake)()
    },
    fn(err) {
      cb(Err(err))
      (self.on_wake)()
    },
  )
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn start_watch(
  self,
  req,
  cb,
) {
  let high = req.precision == @caps_location.LocationPrecision::Precise
  js_web_geo_watch(high, fn(lat, lon, alt, acc, spd, hdg, ts) {
    cb(
      @caps_location.Coordinates::new(
        lat,
        lon,
        altitude=alt,
        accuracy_m=acc,
        speed_mps=spd,
        heading_deg=hdg,
        timestamp_ms=ts.to_int64(),
      ),
    )
    (self.on_wake)()
  })
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn stop_watch(
  _self,
  wid,
) {
  if wid >= 0 {
    js_web_geo_clear_watch(wid)
  }
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn add_geofence(
  _self,
  _region,
) {
  false
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn remove_geofence(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn on_geofence(
  _self,
  _cb,
) {
  ()
}

///|
pub impl @caps_location.LocationDriver for WebLocationDriver with fn reverse_geocode(
  _self,
  _lat,
  _lon,
  cb,
) {
  cb(Err("caps-web: reverse geocoding requires a server/provider API"))
}

// ---- 2. WebShareDriver (navigator.share + mailto:/sms: + window.open) ----

///|
extern "js" fn js_web_has_share() -> Bool =
  #| () => typeof navigator !== "undefined" && typeof navigator.share === "function"

///|
extern "js" fn js_web_invoke_share(
  title : String,
  text : String,
  url : String,
) -> Bool =
  #| (title, text, url) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || typeof navigator.share !== "function") return false;
  #|     const data = {};
  #|     if (title) data.title = String(title);
  #|     if (text) data.text = String(text);
  #|     if (url) data.url = String(url);
  #|     Promise.resolve(navigator.share(data)).catch(() => {});
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
pub struct WebShareDriver(Unit)

///|
pub fn WebShareDriver::new() -> WebShareDriver {
  WebShareDriver(())
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn is_supported(_self) {
  js_web_has_share()
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn share(
  _self,
  content,
) {
  if !js_web_has_share() {
    return Failed("caps-web: navigator.share is unavailable in this browser")
  }
  if js_web_invoke_share(
      content.title.unwrap_or(""),
      content.text.unwrap_or(""),
      content.url.unwrap_or(""),
    ) {
    Completed(Some("web-share"))
  } else {
    Failed("caps-web: navigator.share invocation failed")
  }
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn can_compose_mail(
  _self,
) {
  js_has_window_open()
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn compose_mail(
  _self,
  spec,
) {
  if !js_has_window_open() {
    return Unavailable("caps-web: window.open unavailable")
  }
  let uri = @caps_share.build_mailto_uri(spec)
  if js_web_open_url_blank(uri) {
    Sent
  } else {
    Failed("caps-web: browser blocked opening mailto URI")
  }
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn can_compose_message(
  _self,
) {
  js_has_window_open()
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn compose_message(
  _self,
  spec,
) {
  if !js_has_window_open() {
    return Unavailable("caps-web: window.open unavailable")
  }
  let uri = @caps_share.build_sms_uri(spec)
  if js_web_open_url_blank(uri) {
    Sent
  } else {
    Failed("caps-web: browser blocked opening sms URI")
  }
}

///|
pub impl @caps_share.ShareDriver for WebShareDriver with fn open_in_app_browser(
  _self,
  spec,
) {
  if !js_has_window_open() {
    return Err("caps-web: window.open unavailable")
  }
  if js_web_open_url_blank(spec.url) {
    Ok(())
  } else {
    Err("caps-web: browser blocked opening URL")
  }
}

// ---- 3. WebHapticsDriver (navigator.vibrate) ----

///|
extern "js" fn js_web_has_vibrate() -> Bool =
  #| () => typeof navigator !== "undefined" && typeof navigator.vibrate === "function"

///|
extern "js" fn js_web_vibrate_ms(ms : Int32) -> Bool =
  #| (ms) => { try { return typeof navigator !== "undefined" && typeof navigator.vibrate === "function" && Boolean(navigator.vibrate(ms | 0)); } catch { return false; } }

///|
pub struct WebHapticsDriver(Unit)

///|
pub fn WebHapticsDriver::new() -> WebHapticsDriver {
  WebHapticsDriver(())
}

///|
pub impl @caps_haptics.HapticsDriver for WebHapticsDriver with fn is_supported(
  _self,
) {
  js_web_has_vibrate()
}

///|
pub impl @caps_haptics.HapticsDriver for WebHapticsDriver with fn trigger(
  _self,
  style,
) {
  if !js_web_has_vibrate() {
    return false
  }
  let ms : Int32 = match style {
    Selection => 5
    Light => 10
    Medium => 20
    Heavy => 40
    Success => 15
    Warning => 30
    Error => 50
  }
  js_web_vibrate_ms(ms)
}

// ---- 4. WebNowPlayingDriver (navigator.mediaSession) ----

///|
extern "js" fn js_web_has_media_session() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.mediaSession

///|
extern "js" fn js_web_media_session_set(
  title : String,
  artist : String,
  album : String,
  duration : Double,
  position : Double,
  rate : Double,
  is_playing : Bool,
) -> Bool =
  #| (title, artist, album, duration, position, rate, isPlaying) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.mediaSession) return false;
  #|     if (typeof MediaMetadata === "function") {
  #|       navigator.mediaSession.metadata = new MediaMetadata({ title: String(title), artist: String(artist), album: String(album) });
  #|     }
  #|     navigator.mediaSession.playbackState = isPlaying ? "playing" : "paused";
  #|     if (typeof navigator.mediaSession.setPositionState === "function" && duration > 0) {
  #|       const pos = Math.max(0, Math.min(duration, position));
  #|       navigator.mediaSession.setPositionState({ duration, position: pos, playbackRate: rate > 0 ? rate : 1.0 });
  #|     }
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_media_session_clear() -> Unit =
  #| () => {
  #|   try {
  #|     if (typeof navigator !== "undefined" && navigator.mediaSession) {
  #|       navigator.mediaSession.metadata = null;
  #|       navigator.mediaSession.playbackState = "none";
  #|     }
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_media_session_bind_actions(
  on_cmd : (Int32, Double) -> Unit,
) -> Unit =
  #| (onCmd) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.mediaSession || typeof navigator.mediaSession.setActionHandler !== "function") return;
  #|     const bind = (name, code) => {
  #|       try { navigator.mediaSession.setActionHandler(name, (d) => onCmd(code | 0, (d && typeof d.seekTime === "number") ? d.seekTime : ((d && typeof d.seekOffset === "number") ? d.seekOffset : 0))); } catch {}
  #|     };
  #|     bind("play", 0);
  #|     bind("pause", 1);
  #|     bind("nexttrack", 2);
  #|     bind("previoustrack", 3);
  #|     bind("seekto", 4);
  #|     bind("seekforward", 5);
  #|     bind("seekbackward", 6);
  #|   } catch {}
  #| }

///|
pub struct WebNowPlayingDriver {
  priv listeners : Array[(@caps_now_playing.MediaRemoteCommand) -> Unit]
  priv mut bound : Bool
}

///|
pub fn WebNowPlayingDriver::new() -> WebNowPlayingDriver {
  { listeners: [], bound: false, }
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WebNowPlayingDriver with fn is_supported(
  _self,
) {
  js_web_has_media_session()
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WebNowPlayingDriver with fn set_info(
  _self,
  info,
) {
  js_web_media_session_set(
    info.title,
    info.artist,
    info.album,
    info.duration_sec,
    info.position_sec,
    info.playback_rate,
    info.is_playing,
  )
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WebNowPlayingDriver with fn clear(
  _self,
) {
  js_web_media_session_clear()
}

///|
pub impl @caps_now_playing.NowPlayingDriver for WebNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  self.listeners.push(cb)
  if !self.bound && js_web_has_media_session() {
    self.bound = true
    js_web_media_session_bind_actions(fn(code, val) {
      let cmd : @caps_now_playing.MediaRemoteCommand = match code {
        0 => Play
        1 => Pause
        2 => NextTrack
        3 => PreviousTrack
        4 => SeekTo(val)
        5 => SkipForward(val)
        _ => SkipBackward(val)
      }
      for l in self.listeners {
        l(cmd)
      }
    })
  }
}

// ---- 5. WebGamepadDriver (navigator.getGamepads) ----

///|
extern "js" fn js_web_has_gamepads() -> Bool =
  #| () => typeof navigator !== "undefined" && typeof navigator.getGamepads === "function"

///|
extern "js" fn js_web_poll_gamepads_json() -> String =
  #| () => {
  #|   try {
  #|     if (typeof navigator === "undefined" || typeof navigator.getGamepads !== "function") return "[]";
  #|     const pads = navigator.getGamepads() || [];
  #|     const out = [];
  #|     for (let i = 0; i < pads.length; i++) {
  #|       const p = pads[i];
  #|       if (!p || !p.connected) continue;
  #|       out.push({
  #|         index: p.index | 0,
  #|         id: String(p.id || ""),
  #|         connected: Boolean(p.connected),
  #|         buttons: Array.from(p.buttons || [], (b) => (b && typeof b.value === "number") ? b.value : 0),
  #|         axes: Array.from(p.axes || [], (a) => typeof a === "number" ? a : 0),
  #|       });
  #|     }
  #|     return JSON.stringify(out);
  #|   } catch {
  #|     return "[]";
  #|   }
  #| }

///|
extern "js" fn js_web_gamepad_rumble(
  index : Int32,
  low : Double,
  high : Double,
  dur_ms : Int32,
) -> Bool =
  #| (idx, low, high, dur) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || typeof navigator.getGamepads !== "function") return false;
  #|     const p = (navigator.getGamepads() || [])[idx | 0];
  #|     if (!p || !p.vibrationActuator || typeof p.vibrationActuator.playEffect !== "function") return false;
  #|     Promise.resolve(p.vibrationActuator.playEffect("dual-rumble", {
  #|       duration: Math.max(0, dur | 0),
  #|       strongMagnitude: Math.max(0, Math.min(1, low)),
  #|       weakMagnitude: Math.max(0, Math.min(1, high)),
  #|     })).catch(() => {});
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
pub struct WebGamepadDriver(Unit)

///|
pub fn WebGamepadDriver::new() -> WebGamepadDriver {
  WebGamepadDriver(())
}

///|
pub impl @caps_gamepad.GamepadDriver for WebGamepadDriver with fn is_supported(
  _self,
) {
  js_web_has_gamepads()
}

///|
pub impl @caps_gamepad.GamepadDriver for WebGamepadDriver with fn poll_pads(
  _self,
) {
  let out : Array[@caps_gamepad.GamepadSnapshot] = []
  let parsed = @json.parse(js_web_poll_gamepads_json()) catch {
    _ => return out
  }
  match parsed {
    Array(items) =>
      for item in items {
        match item {
          Object(o) => {
            let index = match o.get("index") {
              Some(Number(n, ..)) => n.to_int()
              _ => 0
            }
            let id = match o.get("id") {
              Some(String(s)) => s
              _ => ""
            }
            let connected = match o.get("connected") {
              Some(True) => true
              _ => false
            }
            let buttons : Array[Double] = []
            match o.get("buttons") {
              Some(Array(bs)) =>
                for b in bs {
                  match b {
                    Number(n, ..) => buttons.push(n)
                    _ => buttons.push(0.0)
                  }
                }
              _ => ()
            }
            let axes : Array[Double] = []
            match o.get("axes") {
              Some(Array(xs)) =>
                for a in xs {
                  match a {
                    Number(n, ..) => axes.push(n)
                    _ => axes.push(0.0)
                  }
                }
              _ => ()
            }
            out.push({
              index,
              id,
              name: id,
              family: @caps_gamepad.detect_gamepad_family(id),
              connected,
              buttons,
              axes,
            })
          }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
pub impl @caps_gamepad.GamepadDriver for WebGamepadDriver with fn rumble(
  _self,
  index,
  spec,
) {
  let clamped = spec.clamped()
  js_web_gamepad_rumble(
    index,
    clamped.low_freq,
    clamped.high_freq,
    clamped.duration_ms,
  )
}

///|
pub impl @caps_gamepad.GamepadDriver for WebGamepadDriver with fn stop_rumble(
  _self,
  index,
) {
  js_web_gamepad_rumble(index, 0.0, 0.0, 0)
}

// ---- 6. WebSpeechDriver (speechSynthesis + SpeechRecognition) ----

///|
extern "js" fn js_web_has_tts() -> Bool =
  #| () => typeof window !== "undefined" && !!window.speechSynthesis && typeof SpeechSynthesisUtterance === "function"

///|
extern "js" fn js_web_has_stt() -> Bool =
  #| () => typeof window !== "undefined" && (typeof window.SpeechRecognition === "function" || typeof window.webkitSpeechRecognition === "function")

///|
extern "js" fn js_web_tts_voices_json() -> String =
  #| () => {
  #|   try {
  #|     if (typeof window === "undefined" || !window.speechSynthesis || typeof window.speechSynthesis.getVoices !== "function") return "[]";
  #|     return JSON.stringify(window.speechSynthesis.getVoices().map((v) => ({
  #|       id: String(v.voiceURI || v.name || ""),
  #|       name: String(v.name || ""),
  #|       locale: String(v.lang || "en-US"),
  #|     })));
  #|   } catch {
  #|     return "[]";
  #|   }
  #| }

///|
extern "js" fn js_web_tts_speak(
  text : String,
  locale : String,
  voice_id : String,
  rate : Double,
  pitch : Double,
  volume : Double,
) -> Bool =
  #| (text, locale, voiceId, rate, pitch, volume) => {
  #|   try {
  #|     if (typeof window === "undefined" || !window.speechSynthesis || typeof SpeechSynthesisUtterance !== "function") return false;
  #|     const u = new SpeechSynthesisUtterance(String(text));
  #|     if (locale) u.lang = String(locale);
  #|     u.rate = rate;
  #|     u.pitch = pitch;
  #|     u.volume = volume;
  #|     if (voiceId && typeof window.speechSynthesis.getVoices === "function") {
  #|       const v = window.speechSynthesis.getVoices().find((x) => x.voiceURI === voiceId || x.name === voiceId);
  #|       if (v) u.voice = v;
  #|     }
  #|     window.speechSynthesis.speak(u);
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_tts_cancel() -> Unit =
  #| () => { try { if (typeof window !== "undefined" && window.speechSynthesis) window.speechSynthesis.cancel(); } catch {} }

///|
extern "js" fn js_web_stt_start(
  locale : String,
  interim : Bool,
  on_result : (String, Bool, Double) -> Unit,
) -> @JsRuntime.Any =
  #| (locale, interim, onRes) => {
  #|   try {
  #|     if (typeof window === "undefined") return null;
  #|     const Ctor = window.SpeechRecognition || window.webkitSpeechRecognition;
  #|     if (typeof Ctor !== "function") return null;
  #|     const rec = new Ctor();
  #|     if (locale) rec.lang = String(locale);
  #|     rec.interimResults = Boolean(interim);
  #|     rec.continuous = true;
  #|     rec.onresult = (ev) => {
  #|       try {
  #|         for (let i = ev.resultIndex; i < ev.results.length; i++) {
  #|           const r = ev.results[i];
  #|           const alt = r && r[0];
  #|           if (alt && typeof alt.transcript === "string") {
  #|             onRes(alt.transcript, Boolean(r.isFinal), typeof alt.confidence === "number" ? alt.confidence : 0);
  #|           }
  #|         }
  #|       } catch {}
  #|     };
  #|     rec.start();
  #|     return rec;
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
extern "js" fn js_web_stt_stop(rec : @JsRuntime.Any) -> Unit =
  #| (rec) => { try { if (rec && typeof rec.stop === "function") rec.stop(); } catch {} }

///|
pub struct WebSpeechDriver {
  priv mut active_stt : @JsRuntime.Any?
  priv on_wake : () -> Unit
}

///|
pub fn WebSpeechDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebSpeechDriver {
  { active_stt: None, on_wake, }
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn is_stt_available(
  _self,
) {
  js_web_has_stt()
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn start_stt(
  self,
  opts,
  cb,
) {
  if !js_web_has_stt() {
    return Err("caps-web: SpeechRecognition API is unavailable in this browser")
  }
  let rec = js_web_stt_start(opts.locale, opts.interim_results, fn(
    text,
    is_final,
    confidence,
  ) {
    cb({ text, is_final, confidence, })
    (self.on_wake)()
  })
  if @JsRuntime.is_object(rec) {
    self.active_stt = Some(rec)
    Ok(())
  } else {
    Err("caps-web: failed to start SpeechRecognition")
  }
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn stop_stt(self) {
  match self.active_stt {
    Some(r) => js_web_stt_stop(r)
    None => ()
  }
  self.active_stt = None
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn is_tts_available(
  _self,
) {
  js_web_has_tts()
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn voices(_self) {
  if !js_web_has_tts() {
    return []
  }
  let out : Array[@caps_speech.TtsVoice] = []
  let parsed = @json.parse(js_web_tts_voices_json()) catch { _ => return out }
  match parsed {
    Array(items) =>
      for item in items {
        match item {
          Object(o) => {
            let id = match o.get("id") {
              Some(String(s)) => s
              _ => ""
            }
            let name = match o.get("name") {
              Some(String(s)) => s
              _ => id
            }
            let locale = match o.get("locale") {
              Some(String(s)) => s
              _ => "en-US"
            }
            if id != "" {
              out.push({ id, name, locale, })
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn speak(
  _self,
  spec,
) {
  if !js_web_has_tts() {
    return Err("caps-web: speechSynthesis is unavailable in this browser")
  }
  if js_web_tts_speak(
      spec.text,
      spec.locale,
      spec.voice_id.unwrap_or(""),
      spec.rate,
      spec.pitch,
      spec.volume,
    ) {
    Ok(())
  } else {
    Err("caps-web: speechSynthesis.speak failed")
  }
}

///|
pub impl @caps_speech.SpeechDriver for WebSpeechDriver with fn stop_speaking(
  _self,
) {
  js_web_tts_cancel()
}

// ---- 7. WebPrintDriver (window.print / hidden iframe) ----

///|
extern "js" fn js_web_has_print() -> Bool =
  #| () => typeof window !== "undefined" && typeof window.print === "function"

///|
extern "js" fn js_web_print_html(html : String) -> Bool =
  #| (html) => {
  #|   try {
  #|     if (typeof document === "undefined" || !document.body) {
  #|       if (typeof window !== "undefined" && typeof window.print === "function") { window.print(); return true; }
  #|       return false;
  #|     }
  #|     const iframe = document.createElement("iframe");
  #|     iframe.style.position = "fixed";
  #|     iframe.style.width = "0";
  #|     iframe.style.height = "0";
  #|     iframe.style.border = "0";
  #|     iframe.srcdoc = String(html);
  #|     iframe.onload = () => {
  #|       try { if (iframe.contentWindow) iframe.contentWindow.print(); } catch {}
  #|       setTimeout(() => { try { iframe.remove(); } catch {} }, 1000);
  #|     };
  #|     document.body.appendChild(iframe);
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
pub struct WebPrintDriver(Unit)

///|
pub fn WebPrintDriver::new() -> WebPrintDriver {
  WebPrintDriver(())
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for WebPrintDriver with fn is_available(
  _self,
) {
  js_web_has_print()
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for WebPrintDriver with fn print_content(
  _self,
  _spec,
  content,
) {
  if !js_web_has_print() {
    return Unavailable("caps-web: window.print is unavailable")
  }
  let ok = match content {
    Html(h) => js_web_print_html(h)
    PlainText(t) =>
      js_web_print_html(
        "<!doctype html><pre>" +
        t.replace_all(old="&", new="&amp;").replace_all(old="<", new="&lt;") +
        "</pre>",
      )
    PdfBytes(_) | ImagePng(_) =>
      return Unavailable(
        "caps-web: direct binary PDF/PNG printing requires browser download/object URL",
      )
  }
  if ok {
    Completed
  } else {
    Failed("caps-web: browser print failed")
  }
}

///|
pub impl @caps_print_pdf.PrintPdfDriver for WebPrintDriver with fn export_pdf(
  _self,
  _spec,
  _content,
) {
  Err("caps-web: browsers do not expose print-to-PDF bytes to JavaScript")
}
