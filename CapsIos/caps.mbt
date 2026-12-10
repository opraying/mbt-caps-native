///|
/// Real iOS OS capability bridge (`NSUserDefaults`, `Security` Keychain,
/// `UIPasteboard`, `NSProcessInfo`/`NSLocale`, `NSURLSession` HTTP/WS)
/// in pure MoonBit over `opraying/objc2`.

///|
fn ios_extract_http_resp(
  resp_opt : @Objc2Runtime.Object?,
  fallback_url : String,
) -> (Int32, String, String) {
  match resp_opt {
    Some(resp_obj) => {
      let mut out_url = fallback_url
      match @Foundation.NSURLResponse::cast(resp_obj) {
        Some(r) =>
          match r.url() {
            Some(u) =>
              match u.absolute_string() {
                Some(s) if s != "" => out_url = s
                _ => ()
              }
            None => ()
          }
        None => ()
      }
      match @Foundation.NSHTTPURLResponse::cast(resp_obj) {
        Some(http) => {
          let pairs : Array[(String, String)] = []
          for k, v in http.all_header_fields().iter2() {
            let ks = match @Foundation.NSString::cast(k) {
              Some(s) => s.to_string()
              None => k.description().unwrap_or("")
            }
            let vs = match @Foundation.NSString::cast(v) {
              Some(s) => s.to_string()
              None => v.description().unwrap_or("")
            }
            if ks != "" {
              pairs.push((ks, vs))
            }
          }
          (
            http.status_code().to_int(),
            out_url,
            @caps_bundle.encode_headers_json(pairs),
          )
        }
        None => (200, out_url, "{}")
      }
    }
    None => (200, fallback_url, "{}")
  }
}

///|
pub struct IosCapBridge {
  app_id : String
  mut wake : () -> Unit
  fallback_clip : Ref[String]
  fallback_secrets : Map[String, String]
  net_next : Ref[Int32]
  net_completed : Array[String]
  net_buffers : Map[Int32, Bytes]
  net_tasks : Map[Int32, @Foundation.NSURLSessionDataTask]
  net_last_err : Ref[String]
  io_next : Ref[Int32]
  io_events : Array[String]
  io_blobs : Map[Int32, Bytes]
  io_next_blob : Ref[Int32]
  io_ws : Map[Int32, @Foundation.NSURLSessionWebSocketTask]
  io_receipts : Map[Int32, String]
  io_next_receipt : Ref[Int32]
  fallback_rgba : Ref[(Int32, Int32, Bytes)?]
}

///|
pub fn IosCapBridge::new(
  app_id~ : String = "dev.example.ios-host",
  wake~ : () -> Unit = fn() { () },
) -> IosCapBridge {
  {
    app_id,
    wake,
    fallback_clip: Ref(""),
    fallback_secrets: Map([]),
    net_next: Ref(1),
    net_completed: [],
    net_buffers: Map([]),
    net_tasks: Map([]),
    net_last_err: Ref(""),
    io_next: Ref(1),
    io_events: [],
    io_blobs: Map([]),
    io_next_blob: Ref(1),
    io_ws: Map([]),
    io_receipts: Map([]),
    io_next_receipt: Ref(1),
    fallback_rgba: Ref(None),
  }
}

///|
pub fn IosCapBridge::set_wake(self : IosCapBridge, wake : () -> Unit) -> Unit {
  self.wake = wake
}

///|
pub fn IosCapBridge::sys_hostname(_self : IosCapBridge) -> String {
  match @Darwin.host_name() {
    Some(h) if h != "" => h
    _ => "iphone-sim"
  }
}

///|
pub fn IosCapBridge::sys_locale(_self : IosCapBridge) -> String {
  let loc = @Foundation.current_locale_identifier()
  if loc != "" {
    loc
  } else {
    "en-US"
  }
}

///|
pub fn IosCapBridge::sys_os_version(_self : IosCapBridge) -> String {
  @Foundation.NSProcessInfo::process_info().operating_system_version_string()
}

///|
pub fn IosCapBridge::sys_cpu_count(_self : IosCapBridge) -> Int32 {
  @Foundation.NSProcessInfo::process_info().processor_count().to_int().max(1)
}

///|
pub fn IosCapBridge::clipboard_read_text(self : IosCapBridge) -> String {
  if @UIKit.is_uikit_available() {
    match @UIKit.UIPasteboard::general_pasteboard().string() {
      Some(s) => s
      None => self.fallback_clip.val
    }
  } else {
    self.fallback_clip.val
  }
}

///|
pub fn IosCapBridge::clipboard_write_text(
  self : IosCapBridge,
  text : String,
) -> Unit {
  self.fallback_clip.val = text
  if @UIKit.is_uikit_available() {
    @UIKit.UIPasteboard::general_pasteboard().set_string(
      Some(@Foundation.NSString::of(text)),
    )
  }
}

///|
fn ios_validate_rgba(w : Int32, h : Int32, rgba : Bytes) -> Bool {
  if w <= 0 || h <= 0 {
    return false
  }
  let expected = w.to_int64() * h.to_int64() * 4L
  expected > 0L && rgba.length().to_int64() >= expected
}

///|
pub fn IosCapBridge::clipboard_has_image(self : IosCapBridge) -> Bool {
  if @UIKit.is_uikit_available() {
    return @UIKit.UIPasteboard::general_pasteboard().has_images()
  }
  self.fallback_rgba.val is Some(_)
}

///|
pub fn IosCapBridge::clipboard_read_rgba(
  self : IosCapBridge,
) -> (Int32, Int32, Bytes)? {
  if @UIKit.is_uikit_available() {
    return match @UIKit.UIPasteboard::general_pasteboard().image() {
      Some(img) => img.to_rgba_bytes()
      None => None
    }
  }
  self.fallback_rgba.val
}

///|
pub fn IosCapBridge::clipboard_write_rgba(
  self : IosCapBridge,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool {
  if !ios_validate_rgba(w, h, rgba) {
    return false
  }
  if !@UIKit.is_uikit_available() {
    let expected = w * h * 4
    let trimmed = if rgba.length() == expected {
      rgba
    } else {
      rgba[:expected].to_owned()
    }
    self.fallback_rgba.val = Some((w, h, trimmed))
    return true
  }
  let cg_img = match
    @CoreGraphics.CGImage::create_rgba8(w, h, rgba, premultiplied=false) {
    Some(img) => img
    None => return false
  }
  let ui_img = cg_img.with_raw(fn(raw_cg) {
    @UIKit.UIImage::image_with_cg_image(raw_cg)
  })
  let png_opt : @Foundation.NSData? = @UIKit.ui_image_png_representation(ui_img) catch {
    _ => None
  }
  let final_img = match png_opt {
    Some(data) => @UIKit.UIImage::image_with_data(data).unwrap_or(ui_img)
    None => ui_img
  }
  @UIKit.UIPasteboard::general_pasteboard().set_image(Some(final_img))
  true
}

///|
fn IosCapBridge::kv_prefix(self : IosCapBridge) -> String {
  "kv.\{self.app_id}."
}

///|
fn IosCapBridge::kv_index_key(self : IosCapBridge) -> String {
  "kv.\{self.app_id}.__keys__"
}

///|
pub fn IosCapBridge::kv_keys(self : IosCapBridge) -> Array[String] {
  let ud = @Foundation.NSUserDefaults::standard()
  match ud.get_string(self.kv_index_key()) {
    Some(raw) => {
      let parsed : Result[Json, _] = Ok(@json.parse(raw)) catch { e => Err(e) }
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
}

///|
fn IosCapBridge::save_kv_keys(
  self : IosCapBridge,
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
  let ud = @Foundation.NSUserDefaults::standard()
  ud.set_string_for_key(key=self.kv_index_key(), value=sb.to_string())
  ignore(ud.synchronize())
}

///|
pub fn IosCapBridge::kv_get(self : IosCapBridge, key : String) -> String? {
  @Foundation.NSUserDefaults::standard().get_string(self.kv_prefix() + key)
}

///|
pub fn IosCapBridge::kv_set(
  self : IosCapBridge,
  key : String,
  value : String,
) -> Unit {
  let ud = @Foundation.NSUserDefaults::standard()
  ud.set_string_for_key(key=self.kv_prefix() + key, value~)
  let keys = self.kv_keys()
  if !keys.contains(key) {
    keys.push(key)
    self.save_kv_keys(keys)
  } else {
    ignore(ud.synchronize())
  }
}

///|
pub fn IosCapBridge::kv_remove(self : IosCapBridge, key : String) -> Unit {
  let ud = @Foundation.NSUserDefaults::standard()
  ud.remove_key(key=self.kv_prefix() + key)
  let keys = self.kv_keys().filter(fn(k) { k != key })
  self.save_kv_keys(keys)
}

///|
pub fn IosCapBridge::kv_clear(self : IosCapBridge) -> Unit {
  let ud = @Foundation.NSUserDefaults::standard()
  let prefix = self.kv_prefix()
  for k in self.kv_keys() {
    ud.remove_key(key=prefix + k)
  }
  self.save_kv_keys([])
}

///|
fn IosCapBridge::kc_service(self : IosCapBridge) -> String {
  "app.\{self.app_id}"
}

///|
pub fn IosCapBridge::secret_get(
  self : IosCapBridge,
  key : String,
) -> Result[String?, String] {
  try {
    match @Security.keychain_get(self.kc_service(), key) {
      Some(b) => Ok(Some(@utf8.decode_lossy(b[:])))
      None => Ok(self.fallback_secrets.get(key))
    }
  } catch {
    _ => Ok(self.fallback_secrets.get(key))
  }
}

///|
pub fn IosCapBridge::secret_set(
  self : IosCapBridge,
  key : String,
  value : String,
) -> Result[Unit, String] {
  try {
    @Security.keychain_set(self.kc_service(), key, @utf8.encode(value))
    Ok(())
  } catch {
    _ => {
      self.fallback_secrets.set(key, value)
      Ok(())
    }
  }
}

///|
pub fn IosCapBridge::secret_delete(
  self : IosCapBridge,
  key : String,
) -> Result[Bool, String] {
  let mut had = false
  if self.fallback_secrets.contains(key) {
    self.fallback_secrets.remove(key)
    had = true
  }
  Ok(@Security.keychain_delete(self.kc_service(), key) || had) catch {
    _ => Ok(had)
  }
}

///|
pub fn IosCapBridge::net_start(
  self : IosCapBridge,
  meta_json : String,
  body : Bytes,
) -> Int32 {
  let (url, meth, headers, timeout_ms) = @caps_bundle.parse_net_meta_json(
    meta_json,
  )
  if url == "" {
    self.net_last_err.val = "invalid_request: empty url"
    return -1
  }
  let ns_url = match @Foundation.NSURL::parse(url) {
    Some(u) => u
    None => {
      self.net_last_err.val = "invalid_request: invalid url \{url}"
      return -1
    }
  }
  let req = @Foundation.NSMutableURLRequest::request_with_url(ns_url)
  req.set_http_method(meth)
  req.set_timeout_interval(timeout_ms.to_double() / 1000.0)
  for pair in headers {
    req.set_value(
      Some(@Foundation.NSString::of(pair.1)),
      for_http_header_field=pair.0,
    )
  }
  if body.length() > 0 && meth != "GET" && meth != "HEAD" {
    req.set_http_body(Some(@Foundation.NSData::from_bytes(body)))
  }
  let h = self.net_next.val
  self.net_next.val = h + 1
  self.net_last_err.val = ""
  let task = @apple_common.main_queue_url_session().data_task_with_request_completion_handler(
    req.as_nsurlrequest(),
    fn(data_opt, resp_opt, err_opt) {
      ignore(self.net_tasks.remove(h))
      match err_opt {
        Some(err) => {
          let msg = err.to_string()
          self.net_last_err.val = "network: \{msg}"
          self.net_completed.push(
            "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":" +
            @caps_bundle.encode_json_string(msg) +
            "}",
          )
        }
        None => {
          let out_bytes = match data_opt {
            Some(d) => d.to_bytes()
            None => b""
          }
          let (status, resp_url, hdrs_json) = ios_extract_http_resp(
            resp_opt.map(fn(r) { r.as_object() }),
            url,
          )
          self.net_buffers.set(h, out_bytes)
          self.net_completed.push(
            "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"url\":" +
            @caps_bundle.encode_json_string(resp_url) +
            ",\"headers\":" +
            hdrs_json +
            ",\"bytes\":\{out_bytes.length()}}",
          )
        }
      }
      (self.wake)()
    },
  )
  self.net_tasks.set(h, task)
  task.as_nsurlsessiontask().resume_()
  h
}

///|
pub fn IosCapBridge::net_poll(self : IosCapBridge) -> String? {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub fn IosCapBridge::net_take_buffer(
  self : IosCapBridge,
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
pub fn IosCapBridge::net_cancel(self : IosCapBridge, handle : Int32) -> Unit {
  match self.net_tasks.get(handle) {
    Some(task) => {
      task.as_nsurlsessiontask().cancel()
      ignore(self.net_tasks.remove(handle))
    }
    None => ()
  }
  ignore(self.net_buffers.remove(handle))
}

///|
pub fn IosCapBridge::net_last_error(self : IosCapBridge) -> String {
  self.net_last_err.val
}

///|
pub fn IosCapBridge::has_pending_io(self : IosCapBridge) -> Bool {
  self.net_tasks.length() > 0 ||
  self.net_completed.length() > 0 ||
  self.io_events.length() > 0
}

///|
fn IosCapBridge::pump_ws_recv(
  self : IosCapBridge,
  h : Int32,
  task : @Foundation.NSURLSessionWebSocketTask,
) -> Unit {
  task.receive_message(fn(msg_opt, err_opt) {
    if self.io_ws.get(h) is None {
      return
    }
    match err_opt {
      Some(err) => {
        ignore(self.io_ws.remove(h))
        self.io_events.push(
          "{\"t\":\"close\",\"h\":\{h},\"code\":1006,\"reason\":" +
          @caps_bundle.encode_json_string(err.to_string()) +
          ",\"clean\":false}",
        )
        (self.wake)()
      }
      None => {
        match msg_opt {
          Some(msg) =>
            if msg.type_() ==
              @Foundation.NSURLSessionWebSocketMessageType::string() {
              let txt = msg.string().unwrap_or("")
              self.io_events.push(
                "{\"t\":\"message\",\"h\":\{h},\"data\":" +
                @caps_bundle.encode_json_string(txt) +
                "}",
              )
            } else {
              let b = match msg.data() {
                Some(d) => d.to_bytes()
                None => b""
              }
              let bid = self.io_next_blob.val
              self.io_next_blob.val = bid + 1
              self.io_blobs.set(bid, b)
              self.io_events.push("{\"t\":\"message\",\"h\":\{h},\"x\":\{bid}}")
            }
          None => ()
        }
        (self.wake)()
        self.pump_ws_recv(h, task)
      }
    }
  })
}

///|
pub fn IosCapBridge::io_open(
  self : IosCapBridge,
  kind : String,
  url : String,
  _meta : String,
) -> Int32 {
  if kind != "ws" || url == "" {
    return -1
  }
  let task = match @apple_common.connect_websocket_main_queue(url) {
    Some(t) => t
    None => return -1
  }
  let h = self.io_next.val
  self.io_next.val = h + 1
  self.io_ws.set(h, task)
  self.io_events.push("{\"t\":\"open\",\"h\":\{h}}")
  self.pump_ws_recv(h, task)
  (self.wake)()
  h
}

///|
pub fn IosCapBridge::io_send_text(
  self : IosCapBridge,
  handle : Int32,
  text : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(task) =>
      task.send_message(
        @Foundation.NSURLSessionWebSocketMessage::new_with_string(text),
        fn(_) { () },
      )
    None => ()
  }
}

///|
pub fn IosCapBridge::io_send_bytes(
  self : IosCapBridge,
  handle : Int32,
  data : Bytes,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(task) =>
      task.send_message(
        @Foundation.NSURLSessionWebSocketMessage::new_with_data(
          @Foundation.NSData::from_bytes(data),
        ),
        fn(_) { () },
      )
    None => ()
  }
}

///|
pub fn IosCapBridge::io_close(
  self : IosCapBridge,
  handle : Int32,
  code : Int32,
  reason : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(task) => {
      ignore(self.io_ws.remove(handle))
      @Foundation.ws_close(task, code~, reason=@utf8.encode(reason))
      self.io_events.push(
        "{\"t\":\"close\",\"h\":\{handle},\"code\":\{code},\"reason\":" +
        @caps_bundle.encode_json_string(reason) +
        ",\"clean\":true}",
      )
      (self.wake)()
    }
    None => ()
  }
}

///|
pub fn IosCapBridge::io_poll(self : IosCapBridge) -> String? {
  if self.io_events.length() == 0 {
    return None
  }
  let rid = self.io_next_receipt.val
  self.io_next_receipt.val = rid + 1
  let batch = "[" + self.io_events.join(",") + "]"
  self.io_receipts.set(rid, batch)
  self.io_events.clear()
  Some(batch)
}

///|
pub fn IosCapBridge::io_consume(self : IosCapBridge, receipt : Int32) -> Unit {
  ignore(self.io_receipts.remove(receipt))
}

///|
pub fn IosCapBridge::io_bytes(self : IosCapBridge, x : Int32) -> Bytes? {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}
