///|
/// Real Android OS capability bridge (`ClipboardManager`, `SharedPreferences`,
/// `AndroidSecurityKeystore` AES-256-GCM secrets, `Locale`, background
/// `JavaNet::http_request_bytes`) in pure MoonBit over `opraying/jni`.

///|
fn and_bytes_to_hex(b : Bytes) -> String {
  let hex = b"0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < b.length(); i = i + 1 {
    let v = b[i].to_int()
    sb.write_char(hex[(v >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[v & 0xF].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn and_hex_nibble(ch : Int32) -> Int32? {
  if ch >= 0x30 && ch <= 0x39 {
    Some(ch - 0x30)
  } else if ch >= 0x61 && ch <= 0x66 {
    Some(10 + ch - 0x61)
  } else if ch >= 0x41 && ch <= 0x46 {
    Some(10 + ch - 0x41)
  } else {
    None
  }
}

///|
fn and_hex_to_bytes(s : String) -> Bytes? {
  if s.length() % 2 != 0 {
    return None
  }
  let n = s.length() / 2
  let arr : Array[Byte] = Array::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    match
      (and_hex_nibble(s[i * 2].to_int()), and_hex_nibble(s[i * 2 + 1].to_int())) {
      (Some(a), Some(b)) => arr[i] = ((a << 4) | b).to_byte()
      _ => return None
    }
  }
  Some(Bytes::from_array(arr[:]))
}

///|
priv struct AndroidWsConn {
  client : @JavaNet.WebSocketClient
  mut closed : Bool
}

///|
pub struct AndroidCapBridge {
  app_id : String
  activity : @AndroidApp.Activity?
  mut wake : () -> Unit
  fallback_clip : Ref[String]
  fallback_rgba : Ref[(Int32, Int32, Bytes)?]
  fallback_kv : Map[String, String]
  fallback_secrets : Map[String, String]
  net_next : Ref[Int32]
  net_in_flight : Ref[Int32]
  net_completed : Array[String]
  net_buffers : Map[Int32, Bytes]
  net_last_err : Ref[String]
  io_next : Ref[Int32]
  io_connecting : Ref[Int32]
  io_events : Array[String]
  io_blobs : Map[Int32, Bytes]
  io_next_blob : Ref[Int32]
  priv io_ws : Map[Int32, AndroidWsConn]
  io_receipts : Map[Int32, String]
  io_next_receipt : Ref[Int32]
  priv file_panel_items : Array[(String, String, Bytes)]
  priv mut file_panel_status : String
  priv mut file_panel_done : String?
  priv mut file_panel_sub : @JniRuntime.Subscription?
  priv mut file_panel_simulated : Bool
}

///|
pub fn AndroidCapBridge::new(
  app_id~ : String = "app.example.android",
  activity~ : @AndroidApp.Activity? = None,
  wake~ : () -> Unit = fn() { () },
) -> AndroidCapBridge {
  {
    app_id,
    activity,
    wake,
    fallback_clip: Ref(""),
    fallback_rgba: Ref(None),
    fallback_kv: Map([]),
    fallback_secrets: Map([]),
    net_next: Ref(1),
    net_in_flight: Ref(0),
    net_completed: [],
    net_buffers: Map([]),
    net_last_err: Ref(""),
    io_next: Ref(1),
    io_connecting: Ref(0),
    io_events: [],
    io_blobs: Map([]),
    io_next_blob: Ref(1),
    io_ws: Map([]),
    io_receipts: Map([]),
    io_next_receipt: Ref(1),
    file_panel_items: [],
    file_panel_status: "idle",
    file_panel_done: None,
    file_panel_sub: None,
    file_panel_simulated: false,
  }
}

///|
pub fn AndroidCapBridge::set_wake(
  self : AndroidCapBridge,
  wake : () -> Unit,
) -> Unit {
  self.wake = wake
}

///|
pub fn AndroidCapBridge::sys_locale(_self : AndroidCapBridge) -> String {
  if !@JniRuntime.is_android() {
    return "en-US"
  }
  let tag = @JavaUtil.Locale::get_default().to_language_tag()
  if tag != "" {
    tag
  } else {
    "en-US"
  }
}

///|
pub fn AndroidCapBridge::sys_os_version(_self : AndroidCapBridge) -> String {
  if !@JniRuntime.is_android() {
    return "Android"
  }
  let rel = @AndroidOs.Build_VERSION::get_release().unwrap_or("14")
  let sdk = @AndroidOs.Build_VERSION::get_sdk_int()
  "Android \{rel} (API \{sdk})"
}

///|
pub fn AndroidCapBridge::sys_model_id(_self : AndroidCapBridge) -> String {
  if !@JniRuntime.is_android() {
    return "Android"
  }
  @AndroidOs.Build::get_model().unwrap_or("Android")
}

///|
fn AndroidCapBridge::clipboard_mgr(
  self : AndroidCapBridge,
) -> @AndroidContent.ClipboardManager? {
  if !@JniRuntime.is_android() {
    return None
  }
  match self.activity {
    Some(act) =>
      match act.as_context().get_system_service("clipboard") {
        Some(obj) => @AndroidContent.ClipboardManager::cast(obj)
        None => None
      }
    None => None
  }
}

///|
pub fn AndroidCapBridge::clipboard_read_text(self : AndroidCapBridge) -> String {
  match self.clipboard_mgr() {
    Some(cm) =>
      match cm.primary_clip() {
        Some(clip) =>
          if clip.item_count() > 0 {
            match clip.get_item_at(0) {
              Some(item) =>
                match self.activity {
                  Some(act) =>
                    match item.coerce_to_text(act.as_context()) {
                      Some(cs) => cs.to_string_()
                      None => self.fallback_clip.val
                    }
                  None => self.fallback_clip.val
                }
              None => self.fallback_clip.val
            }
          } else {
            self.fallback_clip.val
          }
        None => self.fallback_clip.val
      }
    None => self.fallback_clip.val
  }
}

///|
pub fn AndroidCapBridge::clipboard_write_text(
  self : AndroidCapBridge,
  text : String,
) -> Unit {
  self.fallback_clip.val = text
  match self.clipboard_mgr() {
    Some(cm) =>
      match @AndroidContent.ClipData::new_plain_text("app", text) {
        Some(cd) => cm.set_primary_clip(cd)
        None => ()
      }
    None => ()
  }
}

///|
/// Convert straight-alpha 8-bpc RGBA (`[R, G, B, A]`) pixel bytes into Android
/// `Bitmap` `ARGB_8888` (`0xAARRGGBB`) 32-bit `Int` pixels.
pub fn and_rgba_to_argb_ints(
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> FixedArray[Int32]? {
  if w <= 0 || h <= 0 {
    return None
  }
  let count64 = w.to_int64() * h.to_int64()
  let expected64 = count64 * 4L
  if count64 <= 0L ||
    count64 > 67_108_864L ||
    rgba.length().to_int64() < expected64 {
    return None
  }
  let n = count64.to_int()
  let out = FixedArray::make(n, 0)
  for i = 0; i < n; i = i + 1 {
    let base = i * 4
    let r = rgba[base].to_int() & 0xFF
    let g = rgba[base + 1].to_int() & 0xFF
    let b = rgba[base + 2].to_int() & 0xFF
    let a = rgba[base + 3].to_int() & 0xFF
    out[i] = (a << 24) | (r << 16) | (g << 8) | b
  }
  Some(out)
}

///|
/// Convert Android `Bitmap` `ARGB_8888` (`0xAARRGGBB`) 32-bit `Int` pixels into
/// tight-row 8-bpc RGBA (`[R, G, B, A]`) `Bytes`.
pub fn and_argb_ints_to_rgba(
  w : Int32,
  h : Int32,
  pixels : FixedArray[Int32],
) -> Bytes? {
  if w <= 0 || h <= 0 {
    return None
  }
  let count64 = w.to_int64() * h.to_int64()
  if count64 <= 0L ||
    count64 > 67_108_864L ||
    pixels.length().to_int64() < count64 {
    return None
  }
  let n = count64.to_int()
  let out = FixedArray::make(n * 4, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let px = pixels[i]
    let base = i * 4
    out[base] = ((px >> 16) & 0xFF).to_byte()
    out[base + 1] = ((px >> 8) & 0xFF).to_byte()
    out[base + 2] = (px & 0xFF).to_byte()
    out[base + 3] = ((px >> 24) & 0xFF).to_byte()
  }
  Some(Bytes::from_array(out[:]))
}

///|
pub fn AndroidCapBridge::clipboard_has_image(self : AndroidCapBridge) -> Bool {
  if !@JniRuntime.is_android() {
    return self.fallback_rgba.val is Some(_)
  }
  match self.clipboard_mgr() {
    Some(cm) =>
      match cm.primary_clip_description() {
        Some(desc) =>
          desc.has_mime_type("image/*") ||
          desc.has_mime_type("image/png") ||
          desc.has_mime_type("image/jpeg") ||
          desc.has_mime_type("image/webp")
        None => false
      }
    None => false
  }
}

///|
pub fn AndroidCapBridge::clipboard_read_rgba(
  self : AndroidCapBridge,
) -> (Int32, Int32, Bytes)? {
  if !@JniRuntime.is_android() {
    return self.fallback_rgba.val
  }
  let act = match self.activity {
    Some(a) => a
    None => return None
  }
  let cm = match self.clipboard_mgr() {
    Some(m) => m
    None => return None
  }
  let clip = match cm.primary_clip() {
    Some(c) if c.item_count() > 0 => c
    _ => return None
  }
  let item = match clip.get_item_at(0) {
    Some(it) => it
    None => return None
  }
  let uri = match item.uri() {
    Some(u) => u
    None => return None
  }
  try {
    let cr = act.as_context().content_resolver()
    match @AndroidProvider.MediaStore_Images_Media::get_bitmap(cr, uri) {
      Some(bmp) => {
        let w = bmp.width()
        let h = bmp.height()
        if w <= 0 || h <= 0 {
          return None
        }
        Some((w, h, bmp.to_rgba_bytes()))
      }
      None => None
    }
  } catch {
    _ => None
  }
}

///|
pub fn AndroidCapBridge::clipboard_write_rgba(
  self : AndroidCapBridge,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool {
  if w <= 0 || h <= 0 {
    return false
  }
  let expected = w * h * 4
  if expected <= 0 || rgba.length() < expected {
    return false
  }
  let trimmed = if rgba.length() == expected {
    rgba
  } else {
    rgba[:expected].to_owned()
  }
  if !@JniRuntime.is_android() {
    self.fallback_rgba.val = Some((w, h, trimmed))
    return true
  }
  let act = match self.activity {
    Some(a) => a
    None => return false
  }
  let cm = match self.clipboard_mgr() {
    Some(m) => m
    None => return false
  }
  try {
    let bmp = @AndroidGraphics.Bitmap::from_rgba_bytes(trimmed, w, h)
    defer bmp.recycle()
    let cr = act.as_context().content_resolver()
    match
      @AndroidProvider.MediaStore_Images_Media::insert_image(
        cr, bmp, "caps_clipboard", "",
      ) {
      Some(uri_str) if uri_str != "" => {
        let uri = @AndroidNet.Uri::parse(uri_str)
        match @AndroidContent.ClipData::new_uri(cr, "image", uri) {
          Some(cd) => {
            cm.set_primary_clip(cd)
            true
          }
          None => false
        }
      }
      _ => false
    }
  } catch {
    _ => false
  }
}

///|
fn AndroidCapBridge::prefs(
  self : AndroidCapBridge,
  suffix : String,
) -> @AndroidContent.SharedPreferences? {
  if !@JniRuntime.is_android() {
    return None
  }
  let clean = self.app_id.replace_all(old="/", new="_")
  match self.activity {
    Some(act) =>
      Some(act.as_context().get_shared_preferences("app_\{suffix}_\{clean}", 0))
    None => None
  }
}

///|
pub fn AndroidCapBridge::kv_keys(self : AndroidCapBridge) -> Array[String] {
  match self.prefs("kv") {
    Some(sp) =>
      match sp.get_string("__keys__", None) {
        Some(raw) => {
          let parsed : Result[Json, _] = Ok(@json.parse(raw)) catch {
            e => Err(e)
          }
          match parsed {
            Ok(Array(arr)) => {
              let out : Array[String] = []
              for item in arr {
                match item {
                  String(s) => out.push(s)
                  _ => ()
                }
              }
              out
            }
            _ => []
          }
        }
        None => []
      }
    None => {
      let out : Array[String] = []
      self.fallback_kv.each(fn(k, _) { out.push(k) })
      out
    }
  }
}

///|
fn AndroidCapBridge::save_kv_keys(
  _self : AndroidCapBridge,
  sp : @AndroidContent.SharedPreferences,
  keys : Array[String],
) -> Unit {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < keys.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(@caps_bundle.encode_json_string(keys[i]))
  }
  sb.write_char(']')
  let ed = sp.edit()
  ignore(ed.put_string("__keys__", Some(sb.to_string())))
  ignore(ed.commit())
}

///|
pub fn AndroidCapBridge::kv_get(
  self : AndroidCapBridge,
  key : String,
) -> String? {
  match self.prefs("kv") {
    Some(sp) => sp.get_string(key, None)
    None => self.fallback_kv.get(key)
  }
}

///|
pub fn AndroidCapBridge::kv_set(
  self : AndroidCapBridge,
  key : String,
  value : String,
) -> Unit {
  self.fallback_kv.set(key, value)
  match self.prefs("kv") {
    Some(sp) => {
      let keys = self.kv_keys()
      let ed = sp.edit()
      ignore(ed.put_string(key, Some(value)))
      ignore(ed.commit())
      if !keys.contains(key) {
        keys.push(key)
        self.save_kv_keys(sp, keys)
      }
    }
    None => ()
  }
}

///|
pub fn AndroidCapBridge::kv_remove(
  self : AndroidCapBridge,
  key : String,
) -> Unit {
  ignore(self.fallback_kv.remove(key))
  match self.prefs("kv") {
    Some(sp) => {
      let keys = self.kv_keys().filter(fn(k) { k != key })
      let ed = sp.edit()
      ignore(ed.remove(key))
      ignore(ed.commit())
      self.save_kv_keys(sp, keys)
    }
    None => ()
  }
}

///|
pub fn AndroidCapBridge::kv_clear(self : AndroidCapBridge) -> Unit {
  self.fallback_kv.clear()
  match self.prefs("kv") {
    Some(sp) => {
      let ed = sp.edit()
      for k in self.kv_keys() {
        ignore(ed.remove(k))
      }
      ignore(ed.commit())
      self.save_kv_keys(sp, [])
    }
    None => ()
  }
}

///|
fn AndroidCapBridge::keystore_alias(self : AndroidCapBridge) -> String {
  "caps_secret_\{self.app_id}"
}

///|
pub fn AndroidCapBridge::secret_get(
  self : AndroidCapBridge,
  key : String,
) -> Result[String?, String] {
  match self.prefs("sec") {
    Some(sp) =>
      match sp.get_string(key, None) {
        Some(hex_blob) =>
          match and_hex_to_bytes(hex_blob) {
            Some(cipher) =>
              try {
                let plain = @AndroidSecurityKeystore.aes256_gcm_decrypt(
                  self.keystore_alias(),
                  cipher,
                )
                Ok(Some(@utf8.decode_lossy(plain[:])))
              } catch {
                _ => Ok(self.fallback_secrets.get(key))
              }
            None => Ok(None)
          }
        None => Ok(None)
      }
    None => Ok(self.fallback_secrets.get(key))
  }
}

///|
pub fn AndroidCapBridge::secret_set(
  self : AndroidCapBridge,
  key : String,
  value : String,
) -> Result[Unit, String] {
  self.fallback_secrets.set(key, value)
  match self.prefs("sec") {
    Some(sp) =>
      try {
        let cipher = @AndroidSecurityKeystore.aes256_gcm_encrypt(
          self.keystore_alias(),
          @utf8.encode(value),
        )
        let ed = sp.edit()
        ignore(ed.put_string(key, Some(and_bytes_to_hex(cipher))))
        ignore(ed.commit())
        Ok(())
      } catch {
        _ => Ok(())
      }
    None => Ok(())
  }
}

///|
pub fn AndroidCapBridge::secret_delete(
  self : AndroidCapBridge,
  key : String,
) -> Result[Bool, String] {
  let mut had = self.fallback_secrets.contains(key)
  ignore(self.fallback_secrets.remove(key))
  match self.prefs("sec") {
    Some(sp) =>
      if sp.contains(key) {
        let ed = sp.edit()
        ignore(ed.remove(key))
        ignore(ed.commit())
        had = true
      }
    None => ()
  }
  Ok(had)
}

///|
pub fn AndroidCapBridge::net_start(
  self : AndroidCapBridge,
  meta_json : String,
  body : Bytes,
) -> Int32 {
  let (url, meth, headers, timeout_ms) = @caps_bundle.parse_net_meta_json(
    meta_json,
  )
  if url == "" || !@JniRuntime.is_android() {
    self.net_last_err.val = if url == "" {
      "invalid_request: empty url"
    } else {
      "unavailable: non-android host"
    }
    return -1
  }
  let h = self.net_next.val
  self.net_next.val = h + 1
  self.net_last_err.val = ""
  self.net_in_flight.val += 1
  let req_body : Bytes? = if body.length() > 0 &&
    meth != "GET" &&
    meth != "HEAD" {
    Some(body)
  } else {
    None
  }
  let _ = timeout_ms
  let act_opt = self.activity
  try {
    let r = @JavaLang.Runnable::implement(fn() {
      let post_ui = fn(work : () -> Unit) {
        match act_opt {
          Some(act) =>
            try {
              let ui_r = @JavaLang.Runnable::implement(work)
              act.run_on_ui_thread(ui_r)
            } catch {
              _ => work()
            }
          None => work()
        }
      }
      try {
        let (status, resp_hdrs, resp_bytes) = @JavaNet.http_request_bytes(
          url,
          method_=meth,
          headers~,
          body=req_body,
        )
        post_ui(fn() {
          self.net_buffers.set(h, resp_bytes)
          self.net_completed.push(
            "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"url\":" +
            @caps_bundle.encode_json_string(url) +
            ",\"headers\":" +
            @caps_bundle.encode_headers_json(resp_hdrs) +
            ",\"bytes\":\{resp_bytes.length()}}",
          )
          self.net_in_flight.val = (self.net_in_flight.val - 1).max(0)
          (self.wake)()
        })
      } catch {
        e => {
          let msg = e.to_string()
          post_ui(fn() {
            self.net_last_err.val = "network: \{msg}"
            self.net_completed.push(
              "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":" +
              @caps_bundle.encode_json_string(msg) +
              "}",
            )
            self.net_in_flight.val = (self.net_in_flight.val - 1).max(0)
            (self.wake)()
          })
        }
      }
    })
    @JavaLang.Thread::new_runnable(Some(r)).start()
  } catch {
    e => {
      self.net_in_flight.val = (self.net_in_flight.val - 1).max(0)
      self.net_last_err.val = "unavailable: \{e}"
      return -1
    }
  }
  h
}

///|
pub fn AndroidCapBridge::net_poll(self : AndroidCapBridge) -> String? {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub fn AndroidCapBridge::net_take_buffer(
  self : AndroidCapBridge,
  handle : Int32,
) -> Bytes? {
  match self.net_buffers.get(handle) {
    Some(b) => {
      ignore(self.net_buffers.remove(handle))
      Some(b)
    }
    None => None
  }
}

///|
pub fn AndroidCapBridge::net_last_error(self : AndroidCapBridge) -> String {
  self.net_last_err.val
}

///|
pub fn AndroidCapBridge::has_pending_io(self : AndroidCapBridge) -> Bool {
  self.net_in_flight.val > 0 ||
  self.net_completed.length() > 0 ||
  self.io_connecting.val > 0 ||
  self.io_events.length() > 0
}
