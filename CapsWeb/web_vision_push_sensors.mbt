///|
/// Wave D browser drivers for `opraying/caps/Vision` (`WebVisionDriver`),
/// `opraying/caps/Push` (`WebPushDriver`), and `opraying/caps/Sensors`
/// (`WebSensorDriver`).
///
/// Every capability probes real W3C APIs (`BarcodeDetector`/`TextDetector`,
/// `Notification`/`PushManager`/`ServiceWorker`, `DeviceMotionEvent`/
/// `DeviceOrientationEvent`/`AmbientLightSensor`) and fails honestly when the
/// running browser or Node/SSR host lacks support.

// ============================================================================
// 1. WebVisionDriver (W3C Shape Detection: `BarcodeDetector` & `TextDetector`)
// ============================================================================

///|
extern "js" fn js_wvis_is_supported() -> Bool =
  #| () => typeof BarcodeDetector === "function" || typeof TextDetector === "function"

///|
extern "js" fn js_wvis_detect_async(
  bytes : Bytes,
  mime : String,
  want_text : Bool,
  on_done : (FixedArray[String], FixedArray[String]) -> Unit,
) -> Bool =
  #| (bytes, mime, wantText, onDone) => {
  #|   if ((typeof BarcodeDetector !== "function" && typeof TextDetector !== "function") || typeof createImageBitmap !== "function" || typeof Blob !== "function") {
  #|     return false;
  #|   }
  #|   (async () => {
  #|     try {
  #|       const blob = new Blob([bytes], { type: String(mime || "image/png") });
  #|       const bmp = await createImageBitmap(blob);
  #|       const barcodes = [];
  #|       const texts = [];
  #|       if (typeof BarcodeDetector === "function") {
  #|         const bd = new BarcodeDetector();
  #|         const items = await bd.detect(bmp);
  #|         for (const it of items || []) {
  #|           const bb = it.boundingBox || { x: 0, y: 0, width: 0, height: 0 };
  #|           barcodes.push(String(it.format || "unknown"), String(it.rawValue || ""), `${bb.x || 0},${bb.y || 0},${bb.width || 0},${bb.height || 0}`);
  #|         }
  #|       }
  #|       if (wantText && typeof TextDetector === "function") {
  #|         const td = new TextDetector();
  #|         const blocks = await td.detect(bmp);
  #|         for (const b of blocks || []) {
  #|           const bb = b.boundingBox || { x: 0, y: 0, width: 0, height: 0 };
  #|           texts.push(String(b.rawValue || ""), `${bb.x || 0},${bb.y || 0},${bb.width || 0},${bb.height || 0}`);
  #|         }
  #|       }
  #|       if (typeof bmp.close === "function") bmp.close();
  #|       onDone(barcodes, texts);
  #|     } catch {}
  #|   })();
  #|   return true;
  #| }

///|
fn wvis_fingerprint(bytes : Bytes) -> String {
  let mut h : UInt64 = 14695981039346656037UL
  let n = bytes.length()
  let step = if n > 4096 { n / 4096 } else { 1 }
  let mut i = 0
  while i < n {
    h = (h ^ bytes[i].to_uint64()) * 1099511628211UL
    i += step
  }
  "\{n}:\{h}"
}

///|
extern "js" fn js_wvis_parse_num(s : String) -> Double =
  #| (s) => { const n = Number(s); return Number.isFinite(n) ? n : 0; }

///|
fn wvis_parse_rect(csv : String) -> @caps_vision.VisionRect {
  let vals : Array[Double] = []
  for part in csv.split(",") {
    vals.push(js_wvis_parse_num(part.to_owned().trim().to_owned()))
  }
  if vals.length() >= 4 {
    @caps_vision.VisionRect::new(vals[0], vals[1], vals[2], vals[3])
  } else {
    @caps_vision.VisionRect::zero()
  }
}

///|
pub struct WebVisionDriver {
  on_wake : () -> Unit
  cache : Map[String, @caps_vision.VisionAnalysis]
}

///|
pub fn WebVisionDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebVisionDriver {
  { on_wake, cache: Map([]), }
}

///|
pub impl @caps_vision.VisionDriver for WebVisionDriver with fn is_supported(
  _self,
) {
  js_wvis_is_supported()
}

///|
pub impl @caps_vision.VisionDriver for WebVisionDriver with fn analyze_image(
  self,
  bytes,
  mime,
) {
  if !js_wvis_is_supported() {
    return Err(
      "caps-web: W3C Shape Detection API (BarcodeDetector/TextDetector) is unavailable in this browser",
    )
  }
  let key = wvis_fingerprint(bytes)
  match self.cache.get(key) {
    Some(hit) => return Ok(hit)
    None => ()
  }
  let dispatched = js_wvis_detect_async(bytes, mime, true, fn(
    bc_flat,
    txt_flat,
  ) {
    let barcodes : Array[@caps_vision.VisionBarcode] = []
    let mut i = 0
    while i + 2 < bc_flat.length() {
      barcodes.push({
        symbology: @caps_vision.BarcodeSymbology::from_wire_name(bc_flat[i]),
        payload: bc_flat[i + 1],
        bounds: wvis_parse_rect(bc_flat[i + 2]),
      })
      i += 3
    }
    let text_blocks : Array[@caps_vision.OcrTextBlock] = []
    let mut j = 0
    while j + 1 < txt_flat.length() {
      text_blocks.push({
        text: txt_flat[j],
        confidence: 1.0,
        bounds: wvis_parse_rect(txt_flat[j + 1]),
      })
      j += 2
    }
    self.cache.set(key, { barcodes, text_blocks, faces: [], })
    (self.on_wake)()
  })
  if dispatched {
    Err("caps-web: Shape Detection analysis dispatched asynchronously")
  } else {
    Err("caps-web: createImageBitmap / Shape Detection is unavailable")
  }
}

///|
pub impl @caps_vision.VisionDriver for WebVisionDriver with fn scan_barcodes(
  self,
  bytes,
  symbologies,
) {
  match @caps_vision.VisionDriver::analyze_image(self, bytes, "image/png") {
    Err(e) => Err(e)
    Ok(analysis) => {
      if symbologies.is_empty() {
        return Ok(analysis.barcodes)
      }
      let out : Array[@caps_vision.VisionBarcode] = []
      for bc in analysis.barcodes {
        if symbologies.contains(bc.symbology) {
          out.push(bc)
        }
      }
      Ok(out)
    }
  }
}

// ============================================================================
// 2. WebPushDriver (`ServiceWorker` + `PushManager` + `Notification`)
// ============================================================================

///|
extern "js" fn js_wpush_is_supported() -> Bool =
  #| () => typeof Notification === "function" || (typeof navigator !== "undefined" && "serviceWorker" in navigator && typeof PushManager !== "undefined")

///|
extern "js" fn js_wpush_has_notification() -> Bool =
  #| () => typeof Notification === "function"

///|
extern "js" fn js_wpush_deliver_local(
  title : String,
  body : String,
  tag : String,
) -> Bool =
  #| (title, body, tag) => {
  #|   try {
  #|     if (typeof Notification !== "function" || Notification.permission !== "granted") return false;
  #|     new Notification(String(title || ""), { body: String(body || ""), tag: String(tag || "") });
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_wpush_request_token(
  vapid_b64 : String,
  on_ok : (String) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (vapidB64, onOk, onErr) => {
  #|   (async () => {
  #|     try {
  #|       if (typeof navigator === "undefined" || !("serviceWorker" in navigator) || typeof PushManager === "undefined") {
  #|         onErr("caps-web: PushManager / ServiceWorker is unavailable in this browser");
  #|         return;
  #|       }
  #|       if (typeof Notification === "function" && Notification.permission === "default" && typeof Notification.requestPermission === "function") {
  #|         const perm = await Notification.requestPermission();
  #|         if (perm !== "granted") { onErr("caps-web: notification permission denied"); return; }
  #|       }
  #|       const reg = await navigator.serviceWorker.ready;
  #|       if (!reg || !reg.pushManager) { onErr("caps-web: ServiceWorker PushManager unavailable"); return; }
  #|       let sub = await reg.pushManager.getSubscription();
  #|       if (!sub) {
  #|         const opts = { userVisibleOnly: true };
  #|         if (vapidB64 && vapidB64.length > 0) {
  #|           const pad = vapidB64.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((vapidB64.length + 3) % 4);
  #|           const bin = atob(pad);
  #|           const key = new Uint8Array(bin.length);
  #|           for (let i = 0; i < bin.length; i++) key[i] = bin.charCodeAt(i);
  #|           opts.applicationServerKey = key;
  #|         }
  #|         sub = await reg.pushManager.subscribe(opts);
  #|       }
  #|       onOk(JSON.stringify(sub.toJSON ? sub.toJSON() : { endpoint: sub.endpoint || "" }));
  #|     } catch (e) {
  #|       onErr(String(e && e.message ? e.message : e));
  #|     }
  #|   })();
  #| }

///|
extern "js" fn js_wpush_set_timeout(delay_ms : Int32, cb : () -> Unit) -> Int32 =
  #| (delayMs, cb) => {
  #|   if (typeof setTimeout !== "function") return 0;
  #|   return Number(setTimeout(() => { try { cb(); } catch {} }, Math.max(0, delayMs | 0))) | 0;
  #| }

///|
extern "js" fn js_wpush_clear_timeout(timer_id : Int32) -> Unit =
  #| (tid) => { try { if (tid && typeof clearTimeout === "function") clearTimeout(tid); } catch {} }

///|
pub struct WebPushDriver {
  on_wake : () -> Unit
  channels : Map[String, @caps_push.PushChannelSpec]
  listeners : Array[(@caps_push.PushMessage) -> Unit]
  scheduled : Map[String, (@caps_push.ScheduledNotificationSpec, Int32)]
}

///|
pub fn WebPushDriver::new(on_wake~ : () -> Unit = fn() { () }) -> WebPushDriver {
  { on_wake, channels: Map([]), listeners: [], scheduled: Map([]), }
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn is_supported(_self) {
  js_wpush_is_supported()
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn register_channel(
  self,
  spec,
) {
  if !js_wpush_is_supported() || spec.id.trim().to_owned() == "" {
    return false
  }
  self.channels.set(spec.id, spec)
  true
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn request_token(self, cb) {
  let vapid = @Storage.safe_storage_get("caps_env_VAPID_PUBLIC_KEY").unwrap_or(
    "",
  )
  js_wpush_request_token(
    vapid,
    fn(tok) {
      cb(Ok(tok))
      (self.on_wake)()
    },
    fn(err) {
      cb(Err(err))
      (self.on_wake)()
    },
  )
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn on_message(self, cb) {
  self.listeners.push(cb)
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn deliver_local(
  self,
  msg,
) {
  if !js_wpush_deliver_local(msg.title, msg.body, msg.id) {
    return false
  }
  for cb in self.listeners {
    cb(msg)
  }
  true
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn schedule_local(
  self,
  spec,
) {
  match spec.trigger.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !js_wpush_has_notification() {
    return Err("caps-web: browser Notification API is unavailable")
  }
  if self.scheduled.get(spec.id) is Some((_, old_tid)) {
    js_wpush_clear_timeout(old_tid)
  }
  let delay_ms = match spec.trigger {
    AfterSeconds(secs, _) => {
      let ms = secs * 1000L
      if ms > 2147483647L {
        2147483647
      } else {
        ms.to_int()
      }
    }
    CalendarMatch(_, _, _, _, _, _, _) =>
      return Err(
        "caps-web: CalendarMatch scheduled notifications require a native OS scheduler or ServiceWorker push",
      )
  }
  let tid = js_wpush_set_timeout(delay_ms, fn() {
    self.scheduled.remove(spec.id)
    ignore(
      @caps_push.PushDriver::deliver_local(self, {
        id: spec.id,
        channel_id: "default",
        title: spec.title,
        body: spec.body,
        payload_json: spec.payload_json,
      }),
    )
    (self.on_wake)()
  })
  self.scheduled.set(spec.id, (spec, tid))
  Ok(())
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn cancel_scheduled(
  self,
  id,
) {
  match self.scheduled.get(id) {
    Some((_, tid)) => {
      js_wpush_clear_timeout(tid)
      self.scheduled.remove(id)
      true
    }
    None => false
  }
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn cancel_all_scheduled(
  self,
) {
  let mut count = 0
  self.scheduled.each(fn(_k, pair) {
    js_wpush_clear_timeout(pair.1)
    count += 1
  })
  self.scheduled.clear()
  count
}

///|
pub impl @caps_push.PushDriver for WebPushDriver with fn list_pending_scheduled(
  self,
) {
  let out : Array[@caps_push.ScheduledNotificationSpec] = []
  self.scheduled.each(fn(_k, pair) { out.push(pair.0) })
  out
}

// ============================================================================
// 3. WebSensorDriver (`DeviceMotionEvent`, `DeviceOrientationEvent`, `AmbientLightSensor`)
// ============================================================================

///|
extern "js" fn js_wsens_has_motion() -> Bool =
  #| () => typeof window !== "undefined" && "DeviceMotionEvent" in window

///|
extern "js" fn js_wsens_has_orientation() -> Bool =
  #| () => typeof window !== "undefined" && "DeviceOrientationEvent" in window

///|
extern "js" fn js_wsens_has_ambient_light() -> Bool =
  #| () => typeof AmbientLightSensor === "function"

///|
extern "js" fn js_wsens_has_ios_motion_perm() -> Bool =
  #| () => typeof DeviceMotionEvent !== "undefined" && typeof DeviceMotionEvent.requestPermission === "function"

///|
extern "js" fn js_wsens_request_ios_perm(
  is_orientation : Bool,
  on_res : (String) -> Unit,
) -> Unit =
  #| (isOrient, onRes) => {
  #|   try {
  #|     const ctor = isOrient ? (typeof DeviceOrientationEvent !== "undefined" ? DeviceOrientationEvent : null)
  #|                           : (typeof DeviceMotionEvent !== "undefined" ? DeviceMotionEvent : null);
  #|     if (!ctor || typeof ctor.requestPermission !== "function") { onRes("granted"); return; }
  #|     Promise.resolve(ctor.requestPermission()).then((st) => onRes(String(st || "denied"))).catch(() => onRes("denied"));
  #|   } catch {
  #|     onRes("denied");
  #|   }
  #| }

///|
extern "js" fn js_wsens_attach_motion(
  want_gyro : Bool,
  on_vec3 : (Double, Double, Double, Int64) -> Unit,
) -> () -> Unit =
  #| (wantGyro, onVec3) => {
  #|   if (typeof window === "undefined" || typeof window.addEventListener !== "function") return () => {};
  #|   const handler = (ev) => {
  #|     try {
  #|       const ts = BigInt(Date.now());
  #|       if (wantGyro) {
  #|         const r = ev.rotationRate;
  #|         if (!r) return;
  #|         onVec3(Number(r.alpha) || 0, Number(r.beta) || 0, Number(r.gamma) || 0, ts);
  #|       } else {
  #|         const a = ev.accelerationIncludingGravity || ev.acceleration;
  #|         if (!a) return;
  #|         onVec3(Number(a.x) || 0, Number(a.y) || 0, Number(a.z) || 0, ts);
  #|       }
  #|     } catch {}
  #|   };
  #|   window.addEventListener("devicemotion", handler);
  #|   return () => { try { window.removeEventListener("devicemotion", handler); } catch {} };
  #| }

///|
extern "js" fn js_wsens_attach_orientation(
  on_orient : (Double, Double, Double, Int64) -> Unit,
) -> () -> Unit =
  #| (onOrient) => {
  #|   if (typeof window === "undefined" || typeof window.addEventListener !== "function") return () => {};
  #|   const handler = (ev) => {
  #|     try {
  #|       onOrient(Number(ev.alpha) || 0, Number(ev.beta) || 0, Number(ev.gamma) || 0, BigInt(Date.now()));
  #|     } catch {}
  #|   };
  #|   window.addEventListener("deviceorientation", handler);
  #|   return () => { try { window.removeEventListener("deviceorientation", handler); } catch {} };
  #| }

///|
extern "js" fn js_wsens_attach_ambient_light(
  rate_hz : Double,
  on_lux : (Double, Int64) -> Unit,
) -> () -> Unit =
  #| (rateHz, onLux) => {
  #|   if (typeof AmbientLightSensor !== "function") return () => {};
  #|   try {
  #|     const s = new AmbientLightSensor({ frequency: Math.max(1, Number(rateHz) || 5) });
  #|     s.addEventListener("reading", () => { try { onLux(Number(s.illuminance) || 0, BigInt(Date.now())); } catch {} });
  #|     s.start();
  #|     return () => { try { s.stop(); } catch {} };
  #|   } catch {
  #|     return () => {};
  #|   }
  #| }

///|
pub struct WebSensorDriver {
  on_wake : () -> Unit
  mut motion_perm : @caps_sensors.SensorPermissionStatus
  mut orient_perm : @caps_sensors.SensorPermissionStatus
  active : Map[String, (() -> Unit, Int32)]
  buffers : Map[String, Array[@caps_sensors.SensorSample]]
}

///|
pub fn WebSensorDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebSensorDriver {
  let init_perm : @caps_sensors.SensorPermissionStatus = if js_wsens_has_ios_motion_perm() {
    NotDetermined
  } else {
    Granted
  }
  {
    on_wake,
    motion_perm: init_perm,
    orient_perm: init_perm,
    active: Map([]),
    buffers: Map([]),
  }
}

///|
fn wsens_is_kind_supported(kind : @caps_sensors.SensorKind) -> Bool {
  match kind {
    Accelerometer | Gyroscope => js_wsens_has_motion()
    Orientation | Magnetometer => js_wsens_has_orientation()
    AmbientLight => js_wsens_has_ambient_light()
    Barometer | Proximity | Pedometer => false
  }
}

///|
fn WebSensorDriver::push_sample(
  self : WebSensorDriver,
  key : String,
  cap : Int32,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  let buf = match self.buffers.get(key) {
    Some(b) => b
    None => {
      let b : Array[@caps_sensors.SensorSample] = []
      self.buffers.set(key, b)
      b
    }
  }
  let limit = if cap > 0 { cap } else { 32 }
  while buf.length() >= limit {
    ignore(buf.remove(0))
  }
  buf.push(sample)
  (self.on_wake)()
}

///|
pub impl @caps_sensors.SensorDriver for WebSensorDriver with fn availability(
  self,
  kind,
) {
  if !wsens_is_kind_supported(kind) {
    return @caps_sensors.SensorAvailability::unsupported(kind)
  }
  let permission = match kind {
    Accelerometer | Gyroscope => self.motion_perm
    Orientation | Magnetometer => self.orient_perm
    AmbientLight => Granted
    Barometer | Proximity | Pedometer => Unavailable
  }
  {
    kind,
    supported: true,
    permission,
    min_delay_ms: 16,
    max_rate_hz: 60.0,
    vendor: "W3C Browser Sensor API",
  }
}

///|
pub impl @caps_sensors.SensorDriver for WebSensorDriver with fn request_permission(
  self,
  kind,
) {
  if !wsens_is_kind_supported(kind) {
    return Unavailable
  }
  match kind {
    Accelerometer | Gyroscope => {
      if js_wsens_has_ios_motion_perm() {
        js_wsens_request_ios_perm(false, fn(st) {
          self.motion_perm = if st == "granted" { Granted } else { Denied }
          (self.on_wake)()
        })
      }
      self.motion_perm
    }
    Orientation | Magnetometer => {
      if js_wsens_has_ios_motion_perm() {
        js_wsens_request_ios_perm(true, fn(st) {
          self.orient_perm = if st == "granted" { Granted } else { Denied }
          (self.on_wake)()
        })
      }
      self.orient_perm
    }
    AmbientLight => Granted
    Barometer | Proximity | Pedometer => Unavailable
  }
}

///|
pub impl @caps_sensors.SensorDriver for WebSensorDriver with fn start(
  self,
  kind,
  cfg,
) {
  @caps_sensors.validate_sampling_config(cfg)
  if !wsens_is_kind_supported(kind) {
    raise @caps_sensors.SensorError::Unsupported(kind)
  }
  let key = kind.wire_name()
  if self.active.contains(key) {
    raise @caps_sensors.SensorError::AlreadyActive(kind)
  }
  let cap = cfg.batch_size
  let cleanup = match kind {
    Accelerometer =>
      js_wsens_attach_motion(false, fn(x, y, z, ts) {
        self.push_sample(key, cap, {
          kind,
          reading: Vec3Sample(x~, y~, z~, timestamp_ms=ts),
          accuracy: 2,
        })
      })
    Gyroscope =>
      js_wsens_attach_motion(true, fn(x, y, z, ts) {
        self.push_sample(key, cap, {
          kind,
          reading: Vec3Sample(x~, y~, z~, timestamp_ms=ts),
          accuracy: 2,
        })
      })
    Orientation | Magnetometer =>
      js_wsens_attach_orientation(fn(alpha, beta, gamma, ts) {
        self.push_sample(key, cap, {
          kind,
          reading: OrientationSample(
            heading_deg=alpha,
            pitch_deg=beta,
            roll_deg=gamma,
            accuracy_deg=5.0,
            timestamp_ms=ts,
          ),
          accuracy: 2,
        })
      })
    AmbientLight =>
      js_wsens_attach_ambient_light(cfg.rate_hz, fn(lux, ts) {
        self.push_sample(key, cap, {
          kind,
          reading: ScalarSample(value=lux, unit="lux", timestamp_ms=ts),
          accuracy: 2,
        })
      })
    Barometer | Proximity | Pedometer =>
      raise @caps_sensors.SensorError::Unsupported(kind)
  }
  self.active.set(key, (cleanup, cap))
}

///|
pub impl @caps_sensors.SensorDriver for WebSensorDriver with fn stop(self, kind) {
  let key = kind.wire_name()
  match self.active.get(key) {
    Some((cleanup, _)) => {
      cleanup()
      self.active.remove(key)
    }
    None => ()
  }
}

///|
pub impl @caps_sensors.SensorDriver for WebSensorDriver with fn poll_batch(
  self,
  kind,
) {
  let key = kind.wire_name()
  match self.buffers.get(key) {
    Some(buf) => {
      let out = buf.copy()
      buf.clear()
      out
    }
    None => []
  }
}
