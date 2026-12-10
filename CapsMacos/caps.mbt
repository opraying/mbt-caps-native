///|
/// Real macOS OS capability bridge (`NSUserDefaults`, `Security` Keychain,
/// `NSPasteboard`, `NSProcessInfo`/`NSLocale`, `NSURLSession` HTTP/WS,
/// `NSOpenPanel`/`NSSavePanel`) in pure MoonBit over `opraying/objc2`.

///|
fn mac_extract_http_resp(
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
fn mac_split_file_name(path : String) -> String {
  let mut last = -1
  for i = 0; i < path.length(); i = i + 1 {
    if path[i] == '/' {
      last = i
    }
  }
  if last < 0 {
    path
  } else {
    path[last + 1:].to_owned()
  }
}

///|
pub struct MacosCapBridge {
  app_id : String
  headless : Bool
  mut wake : () -> Unit
  mut window_fn : () -> @AppKit.NSWindow?
  fallback_clip : Ref[String]
  fallback_secrets : Map[String, String]
  net_next : Ref[Int32]
  net_completed : Array[String]
  net_buffers : Map[Int32, Bytes]
  net_tasks : Map[Int32, @Foundation.NSURLSessionDataTask]
  net_last_err : Ref[String]
  io_next : Ref[Int32]
  io_events : Array[String]
  io_receipts : Map[Int32, String]
  io_next_receipt : Ref[Int32]
  io_blobs : Map[Int32, Bytes]
  io_next_blob : Ref[Int32]
  io_ws : Map[Int32, @Foundation.NSURLSessionWebSocketTask]
  files_paths : Array[String]
  files_status : Ref[String]
  files_done_queue : Array[String]
  files_save_mode : Ref[Bool]
}

///|
pub fn MacosCapBridge::new(
  app_id~ : String = "dev.example.macos-shell",
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
  window_fn~ : () -> @AppKit.NSWindow? = fn() { None },
) -> MacosCapBridge {
  {
    app_id,
    headless,
    wake,
    window_fn,
    fallback_clip: Ref(""),
    fallback_secrets: Map([]),
    net_next: Ref(1),
    net_completed: [],
    net_buffers: Map([]),
    net_tasks: Map([]),
    net_last_err: Ref(""),
    io_next: Ref(1),
    io_events: [],
    io_receipts: Map([]),
    io_next_receipt: Ref(1),
    io_blobs: Map([]),
    io_next_blob: Ref(1),
    io_ws: Map([]),
    files_paths: [],
    files_status: Ref("empty"),
    files_done_queue: [],
    files_save_mode: Ref(false),
  }
}

///|
pub fn MacosCapBridge::set_wake(
  self : MacosCapBridge,
  wake : () -> Unit,
) -> Unit {
  self.wake = wake
}

///|
pub fn MacosCapBridge::set_window_provider(
  self : MacosCapBridge,
  window_fn : () -> @AppKit.NSWindow?,
) -> Unit {
  self.window_fn = window_fn
}

///|
pub fn MacosCapBridge::sys_hostname(_self : MacosCapBridge) -> String {
  match @Darwin.host_name() {
    Some(h) if h != "" => h
    _ => "localhost"
  }
}

///|
pub fn MacosCapBridge::sys_locale(_self : MacosCapBridge) -> String {
  let loc = @Foundation.current_locale_identifier()
  if loc != "" {
    loc
  } else {
    "en-US"
  }
}

///|
pub fn MacosCapBridge::sys_os_version(_self : MacosCapBridge) -> String {
  @Foundation.NSProcessInfo::process_info().operating_system_version_string()
}

///|
pub fn MacosCapBridge::sys_cpu_count(_self : MacosCapBridge) -> Int32 {
  @Foundation.NSProcessInfo::process_info().processor_count().to_int().max(1)
}

///|
pub fn MacosCapBridge::sys_arch(_self : MacosCapBridge) -> String {
  @Darwin.sysctl_string("hw.machine").unwrap_or("arm64")
}

///|
pub fn MacosCapBridge::sys_model_id(_self : MacosCapBridge) -> String {
  @Darwin.sysctl_string("hw.model").unwrap_or("Mac")
}

///|
pub fn MacosCapBridge::clipboard_read_text(self : MacosCapBridge) -> String {
  if self.headless {
    return self.fallback_clip.val
  }
  @AppKit.clipboard_text().unwrap_or(self.fallback_clip.val)
}

///|
pub fn MacosCapBridge::clipboard_write_text(
  self : MacosCapBridge,
  text : String,
) -> Unit {
  self.fallback_clip.val = text
  if !self.headless {
    ignore(@AppKit.set_clipboard_text(text))
  }
}

///|
pub fn MacosCapBridge::clipboard_has_image(self : MacosCapBridge) -> Bool {
  if self.headless {
    return false
  }
  @AppKit.NSPasteboard::general_pasteboard().get_rgba() is Some(_)
}

///|
pub fn MacosCapBridge::clipboard_read_rgba(
  self : MacosCapBridge,
) -> (Int32, Int32, Bytes)? {
  if self.headless {
    return None
  }
  @AppKit.NSPasteboard::general_pasteboard().get_rgba()
}

///|
pub fn MacosCapBridge::clipboard_write_rgba(
  self : MacosCapBridge,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool {
  if self.headless {
    return false
  }
  @AppKit.NSPasteboard::general_pasteboard().set_rgba(w, h, rgba)
}

///|
fn MacosCapBridge::kv_prefix(self : MacosCapBridge) -> String {
  "kv.\{self.app_id}."
}

///|
fn MacosCapBridge::kv_index_key(self : MacosCapBridge) -> String {
  "kv.\{self.app_id}.__keys__"
}

///|
pub fn MacosCapBridge::kv_keys(self : MacosCapBridge) -> Array[String] {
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
fn MacosCapBridge::save_kv_keys(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::kv_get(self : MacosCapBridge, key : String) -> String? {
  @Foundation.NSUserDefaults::standard().get_string(self.kv_prefix() + key)
}

///|
pub fn MacosCapBridge::kv_set(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::kv_remove(self : MacosCapBridge, key : String) -> Unit {
  let ud = @Foundation.NSUserDefaults::standard()
  ud.remove_key(key=self.kv_prefix() + key)
  let keys = self.kv_keys().filter(fn(k) { k != key })
  self.save_kv_keys(keys)
}

///|
pub fn MacosCapBridge::kv_clear(self : MacosCapBridge) -> Unit {
  let ud = @Foundation.NSUserDefaults::standard()
  let prefix = self.kv_prefix()
  for k in self.kv_keys() {
    ud.remove_key(key=prefix + k)
  }
  self.save_kv_keys([])
}

///|
fn MacosCapBridge::kc_service(self : MacosCapBridge) -> String {
  "app.\{self.app_id}"
}

///|
pub fn MacosCapBridge::secret_get(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::secret_set(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::secret_delete(
  self : MacosCapBridge,
  key : String,
) -> Result[Bool, String] {
  let mut had_fallback = false
  if self.fallback_secrets.contains(key) {
    self.fallback_secrets.remove(key)
    had_fallback = true
  }
  try {
    let del = @Security.keychain_delete(self.kc_service(), key)
    Ok(del || had_fallback)
  } catch {
    _ => Ok(had_fallback)
  }
}

///|
pub fn MacosCapBridge::net_start(
  self : MacosCapBridge,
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
    let (k, v) = pair
    req.set_value(Some(@Foundation.NSString::of(v)), for_http_header_field=k)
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
          let code = if err.is_timeout() { "timeout" } else { "network" }
          self.net_last_err.val = "\{code}: \{msg}"
          self.net_completed.push(
            "{\"h\":\{h},\"t\":\"error\",\"code\":" +
            @caps_bundle.encode_json_string(code) +
            ",\"message\":" +
            @caps_bundle.encode_json_string(msg) +
            "}",
          )
        }
        None => {
          let out_bytes = match data_opt {
            Some(d) => d.to_bytes()
            None => b""
          }
          let (status, resp_url, hdrs_json) = mac_extract_http_resp(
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
pub fn MacosCapBridge::net_poll(self : MacosCapBridge) -> String? {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub fn MacosCapBridge::net_take_buffer(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::net_cancel(
  self : MacosCapBridge,
  handle : Int32,
) -> Unit {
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
pub fn MacosCapBridge::net_last_error(self : MacosCapBridge) -> String {
  self.net_last_err.val
}

///|
pub fn MacosCapBridge::has_pending_io(self : MacosCapBridge) -> Bool {
  self.net_tasks.length() > 0 ||
  self.net_completed.length() > 0 ||
  self.io_events.length() > 0 ||
  self.files_done_queue.length() > 0
}

///|
fn MacosCapBridge::pump_ws_recv(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::io_open(
  self : MacosCapBridge,
  kind : String,
  url : String,
  _meta : String,
) -> Int32 {
  if kind != "ws" {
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
pub fn MacosCapBridge::io_send_text(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::io_send_bytes(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::io_close(
  self : MacosCapBridge,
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
pub fn MacosCapBridge::io_poll(self : MacosCapBridge) -> String? {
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
pub fn MacosCapBridge::io_consume(
  self : MacosCapBridge,
  receipt : Int32,
) -> Unit {
  ignore(self.io_receipts.remove(receipt))
}

///|
pub fn MacosCapBridge::io_bytes(self : MacosCapBridge, x : Int32) -> Bytes? {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}

///|
pub fn MacosCapBridge::file_panel_open(
  self : MacosCapBridge,
  mode_json : String,
) -> String {
  self.files_paths.clear()
  self.files_save_mode.val = false
  match @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH") {
    Some(p) if p != "" => {
      self.files_paths.push(p)
      self.files_status.val = "ready"
      self.files_done_queue.push("ready")
      (self.wake)()
      return "{\"opened\":true}"
    }
    _ => ()
  }
  if self.headless {
    return "{\"opened\":false}"
  }
  let mut can_files = true
  let mut can_dirs = false
  let mut multi = false
  let mut title_opt : String? = None
  let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) => {
      if m.get("files") is Some(False) {
        can_files = false
      }
      if m.get("directories") is Some(True) {
        can_dirs = true
      }
      if m.get("multiple") is Some(True) {
        multi = true
      }
      if m.get("title") is Some(String(t)) {
        if t != "" {
          title_opt = Some(t)
        }
      }
    }
    _ => ()
  }
  match
    @AppKit.NSOpenPanel::new_configured(
      title?=title_opt,
      can_choose_files=can_files,
      can_choose_directories=can_dirs,
      allows_multiple_selection=multi,
    ) {
    Some(panel) => {
      self.files_status.val = "pending"
      let win = (self.window_fn)()
      panel.present(window?=win, fn(urls) {
        self.files_paths.clear()
        for u in urls {
          match u.path() {
            Some(p) if p != "" => self.files_paths.push(p)
            _ => ()
          }
        }
        if self.files_paths.length() > 0 {
          self.files_status.val = "ready"
          self.files_done_queue.push("ready")
        } else {
          self.files_status.val = "cancelled"
          self.files_done_queue.push("cancelled")
        }
        (self.wake)()
      })
      "{\"opened\":true}"
    }
    None => "{\"opened\":false}"
  }
}

///|
pub fn MacosCapBridge::file_panel_save(
  self : MacosCapBridge,
  mode_json : String,
) -> String {
  self.files_paths.clear()
  self.files_save_mode.val = true
  match @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH") {
    Some(p) if p != "" => {
      self.files_paths.push(p)
      self.files_status.val = "ready"
      self.files_done_queue.push("ready")
      (self.wake)()
      return "{\"opened\":true}"
    }
    _ => ()
  }
  if self.headless {
    return "{\"opened\":false}"
  }
  let mut title_opt : String? = None
  let mut name_opt : String? = None
  let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) => {
      if m.get("title") is Some(String(t)) {
        if t != "" {
          title_opt = Some(t)
        }
      }
      if m.get("defaultName") is Some(String(n)) {
        if n != "" {
          name_opt = Some(n)
        }
      }
    }
    _ => ()
  }
  match
    @AppKit.NSSavePanel::new_configured(
      title?=title_opt,
      default_name?=name_opt,
    ) {
    Some(panel) => {
      self.files_status.val = "pending"
      let win = (self.window_fn)()
      panel.present(window?=win, fn(url_opt) {
        self.files_paths.clear()
        match url_opt {
          Some(u) =>
            match u.path() {
              Some(p) if p != "" => self.files_paths.push(p)
              _ => ()
            }
          None => ()
        }
        if self.files_paths.length() > 0 {
          self.files_status.val = "ready"
          self.files_done_queue.push("ready")
        } else {
          self.files_status.val = "cancelled"
          self.files_done_queue.push("cancelled")
        }
        (self.wake)()
      })
      "{\"opened\":true}"
    }
    None => "{\"opened\":false}"
  }
}

///|
pub fn MacosCapBridge::file_panel_info(self : MacosCapBridge) -> String {
  if self.files_status.val != "ready" {
    return self.files_status.val
  }
  let sb = StringBuilder()
  sb.write_string("{\"items\":[")
  for i = 0; i < self.files_paths.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let p = self.files_paths[i]
    let url = @Foundation.NSURL::file_url_with_path(p)
    let sz = if !self.files_save_mode.val {
      match @Foundation.NSData::data_with_contents_of_url(url) {
        Some(d) => d.len()
        None => 0L
      }
    } else {
      0L
    }
    sb.write_string("{\"name\":")
    sb.write_string(@caps_bundle.encode_json_string(mac_split_file_name(p)))
    sb.write_string(",\"path\":")
    sb.write_string(@caps_bundle.encode_json_string(p))
    sb.write_string(
      ",\"size\":\{sz},\"directory\":false,\"downloading\":false}",
    )
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
pub fn MacosCapBridge::file_panel_read_bytes(
  self : MacosCapBridge,
  index : Int32,
  offset : Int32,
  length : Int32,
) -> Bytes {
  if index < 0 ||
    index >= self.files_paths.length() ||
    offset < 0 ||
    length <= 0 {
    return b""
  }
  let url = @Foundation.NSURL::file_url_with_path(self.files_paths[index])
  match @Foundation.NSData::data_with_contents_of_url(url) {
    Some(d) => {
      let b = d.to_bytes()
      if offset >= b.length() {
        b""
      } else {
        let end = (offset + length).min(b.length())
        b[offset:end].to_owned()
      }
    }
    None => b""
  }
}

///|
pub fn MacosCapBridge::file_panel_write(
  self : MacosCapBridge,
  index : Int32,
  offset : Int32,
  src : Bytes,
) -> Int32 {
  if index < 0 || index >= self.files_paths.length() || offset < 0 {
    return -1
  }
  let path = self.files_paths[index]
  let url = @Foundation.NSURL::file_url_with_path(path)
  let out_bytes = if offset == 0 {
    src
  } else {
    let existing = match @Foundation.NSData::data_with_contents_of_url(url) {
      Some(d) => d.to_bytes()
      None => b""
    }
    let total = existing.length().max(offset + src.length())
    Bytes::makei(total, fn(i) {
      if i >= offset && i < offset + src.length() {
        src[i - offset]
      } else if i < existing.length() {
        existing[i]
      } else {
        b'\x00'
      }
    })
  }
  if @Foundation.NSData::from_bytes(out_bytes).write_to_file(path) {
    src.length()
  } else {
    -1
  }
}

///|
pub fn MacosCapBridge::file_panel_poll_done(self : MacosCapBridge) -> String? {
  if self.files_done_queue.length() == 0 {
    None
  } else {
    Some(self.files_done_queue.remove(0))
  }
}

///|
pub fn MacosCapBridge::file_panel_first_path(self : MacosCapBridge) -> String? {
  if self.files_paths.length() > 0 {
    Some(self.files_paths[0])
  } else {
    None
  }
}
