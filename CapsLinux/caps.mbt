///|
/// Real Linux OS capability bridge (`Gdk.Clipboard`, `LinuxAppPrefs`,
/// `libsecret`, `GLib` sys/locale, `Soup` HTTP/WS, `Gtk.FileDialog`)
/// isolated inside `CapsLinux` so headless shells
/// retains zero `libgtk-4`/`libsoup`/`libsecret` `DT_NEEDED`.

///|
fn lin_file_name(path : String) -> String {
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
pub struct LinuxCapBridge {
  app_id : String
  headless : Bool
  prefs : LinuxAppPrefs
  mut wake : () -> Unit
  scope_ref : Ref[@LinuxRuntime.AsyncScope?]
  mut window_fn : () -> @Gtk.Window?
  fallback_clip : Ref[String]
  fallback_rgba : Ref[(Int32, Int32, Bytes)?]
  clip_sub : Ref[@LinuxRuntime.Subscription?]
  soup_session : @Soup.Session
  net_next : Ref[Int32]
  net_in_flight : Ref[Int32]
  net_completed : Array[String]
  net_buffers : Map[Int32, Bytes]
  net_cancellables : Map[Int32, @LinuxRuntime.GObjectHandle]
  net_last_err : Ref[String]
  io_next : Ref[Int32]
  io_events : Array[String]
  io_blobs : Map[Int32, Bytes]
  io_next_blob : Ref[Int32]
  io_ws : Map[Int32, @Soup.WebsocketConnection]
  io_receipts : Map[Int32, String]
  io_next_receipt : Ref[Int32]
  files_paths : Array[String]
  files_status : Ref[String]
  files_done_queue : Array[String]
  files_save_mode : Ref[Bool]
}

///|
pub fn LinuxCapBridge::new(
  app_id~ : String = "org.opraying.app.linux",
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
  window_fn~ : () -> @Gtk.Window? = fn() { None },
) -> LinuxCapBridge {
  {
    app_id,
    headless,
    prefs: LinuxAppPrefs::open(app_id),
    wake,
    scope_ref: Ref(None),
    window_fn,
    fallback_clip: Ref(""),
    fallback_rgba: Ref(None),
    clip_sub: Ref(None),
    soup_session: @Soup.Session::new(),
    net_next: Ref(1),
    net_in_flight: Ref(0),
    net_completed: [],
    net_buffers: Map([]),
    net_cancellables: Map([]),
    net_last_err: Ref(""),
    io_next: Ref(1),
    io_events: [],
    io_blobs: Map([]),
    io_next_blob: Ref(1),
    io_ws: Map([]),
    io_receipts: Map([]),
    io_next_receipt: Ref(1),
    files_paths: [],
    files_status: Ref("empty"),
    files_done_queue: [],
    files_save_mode: Ref(false),
  }
}

///|
pub fn LinuxCapBridge::set_async_scope(
  self : LinuxCapBridge,
  scope : @LinuxRuntime.AsyncScope?,
) -> Unit {
  self.scope_ref.val = scope
  if !self.headless {
    match (scope, @Gdk.Display::get_default()) {
      (Some(_), Some(disp)) if self.clip_sub.val is None => {
        let cb = disp.clipboard()
        self.clip_sub.val = Some(
          cb.on_changed(fn(_c) { self.fallback_rgba.val = None }),
        )
      }
      _ => ()
    }
  }
}

///|
pub fn LinuxCapBridge::set_wake(
  self : LinuxCapBridge,
  wake : () -> Unit,
) -> Unit {
  self.wake = wake
}

///|
pub fn LinuxCapBridge::set_window_provider(
  self : LinuxCapBridge,
  window_fn : () -> @Gtk.Window?,
) -> Unit {
  self.window_fn = window_fn
}

///|
pub fn LinuxCapBridge::sys_hostname(_self : LinuxCapBridge) -> String {
  let h = @GLib.get_host_name()
  if h != "" {
    h
  } else {
    "localhost"
  }
}

///|
pub fn LinuxCapBridge::sys_locale(_self : LinuxCapBridge) -> String {
  let names = @GLib.get_language_names()
  for n in names {
    if n != "" && n != "C" && n != "POSIX" {
      return n.replace_all(old="_", new="-")
    }
  }
  "en-US"
}

///|
pub fn LinuxCapBridge::sys_cpu_count(_self : LinuxCapBridge) -> Int32 {
  @GLib.get_num_processors().reinterpret_as_int().max(1)
}

///|
pub fn LinuxCapBridge::sys_device_id(_self : LinuxCapBridge) -> String {
  device_identity_id()
}

///|
pub fn LinuxCapBridge::clipboard_read_text(self : LinuxCapBridge) -> String {
  if !self.headless {
    match (self.scope_ref.val, @Gdk.Display::get_default()) {
      (Some(scope), Some(disp)) => {
        let cb = disp.clipboard()
        if cb.has_text() {
          scope.spawn_bg(async fn() {
            try {
              let (stream, _) = cb.read_async_with_mime([
                "text/plain;charset=utf-8", "text/plain",
              ])
              let buf = FixedArray::make(65536, b'\x00')
              let out : Array[Byte] = []
              let mut done = false
              while !done {
                let n = stream.read_into(buf)
                if n <= 0 {
                  done = true
                } else {
                  for i = 0; i < n; i = i + 1 {
                    out.push(buf[i])
                  }
                }
              }
              self.fallback_clip.val = @utf8.decode_lossy(
                Bytes::from_array(out[:])[:],
              )
            } catch {
              _ => ()
            }
          })
        }
      }
      _ => ()
    }
  }
  self.fallback_clip.val
}

///|
pub fn LinuxCapBridge::clipboard_write_text(
  self : LinuxCapBridge,
  text : String,
) -> Unit {
  self.fallback_clip.val = text
  if !self.headless {
    match @Gdk.Display::get_default() {
      Some(disp) => disp.clipboard().set_text(text)
      None => ()
    }
  }
}

///|

///|
/// Pack stride-padded RGBA8 pixel bytes into tight `w * h * 4` RGBA8 bytes.
pub fn linux_tight_rgba_from_stride(
  w : Int32,
  h : Int32,
  raw : Bytes,
  stride : Int32,
) -> Bytes? {
  if w <= 0 || h <= 0 {
    return None
  }
  let row_bytes = w * 4
  if stride < row_bytes {
    return None
  }
  let need = stride.to_int64() * (h - 1).to_int64() + row_bytes.to_int64()
  if raw.length().to_int64() < need {
    return None
  }
  if stride == row_bytes && raw.length() == row_bytes * h {
    return Some(raw)
  }
  let out = FixedArray::make(row_bytes * h, b'\x00')
  for y = 0; y < h; y = y + 1 {
    let src_off = y * stride
    let dst_off = y * row_bytes
    for x = 0; x < row_bytes; x = x + 1 {
      out[dst_off + x] = raw[src_off + x]
    }
  }
  Some(Bytes::from_array(out[:]))
}

///|
pub fn LinuxCapBridge::clipboard_has_image(self : LinuxCapBridge) -> Bool {
  if self.headless {
    return false
  }
  match @Gdk.Display::get_default() {
    Some(disp) => {
      let fmts = disp.clipboard().formats()
      fmts.contain_gtype(@Gdk.Texture::static_gtype()) ||
      fmts.contain_mime_type("image/png") ||
      fmts.contain_mime_type("image/jpeg") ||
      fmts.contain_mime_type("image/bmp") ||
      fmts.contain_mime_type("image/tiff") ||
      self.fallback_rgba.val is Some(_)
    }
    None => self.fallback_rgba.val is Some(_)
  }
}

///|
pub fn LinuxCapBridge::clipboard_read_rgba(
  self : LinuxCapBridge,
) -> (Int32, Int32, Bytes)? {
  if self.headless {
    return None
  }
  match self.fallback_rgba.val {
    Some(img) => return Some(img)
    None => ()
  }
  match (self.scope_ref.val, @Gdk.Display::get_default()) {
    (Some(scope), Some(disp)) => {
      let cb = disp.clipboard()
      if self.clipboard_has_image() {
        scope.spawn_bg(async fn() {
          try {
            let tex = cb.read_texture_async()
            let w = @Gdk.IsTexture::width(tex)
            let h = @Gdk.IsTexture::height(tex)
            let dl = @Gdk.TextureDownloader::new(tex)
            dl.set_format(@Gdk.MemoryFormat::R8g8b8a8)
            let (raw, stride) = dl.download_bytes()
            match linux_tight_rgba_from_stride(w, h, raw, stride.to_int()) {
              Some(rgba) => {
                self.fallback_rgba.val = Some((w, h, rgba))
                (self.wake)()
              }
              None => ()
            }
          } catch {
            _ => ()
          }
        })
      }
    }
    _ => ()
  }
  self.fallback_rgba.val
}

///|
pub fn LinuxCapBridge::clipboard_write_rgba(
  self : LinuxCapBridge,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool {
  if self.headless || w <= 0 || h <= 0 {
    return false
  }
  let expected = w.to_int64() * h.to_int64() * 4L
  if expected <= 0L || rgba.length().to_int64() < expected {
    return false
  }
  let trimmed = if rgba.length() == expected.to_int() {
    rgba
  } else {
    rgba[:expected.to_int()].to_owned()
  }
  match @Gdk.Display::get_default() {
    Some(disp) =>
      try {
        disp.clipboard().set_rgba_bytes(trimmed, w, h)
        self.fallback_rgba.val = Some((w, h, trimmed))
        true
      } catch {
        _ => false
      }
    None => false
  }
}

///|
pub fn LinuxCapBridge::kv_keys(self : LinuxCapBridge) -> Array[String] {
  match self.prefs.get_string("__keys__", group="kv") {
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
fn LinuxCapBridge::save_kv_keys(
  self : LinuxCapBridge,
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
  self.prefs.set_string("__keys__", sb.to_string(), group="kv")
  ignore(self.prefs.save())
}

///|
pub fn LinuxCapBridge::kv_get(self : LinuxCapBridge, key : String) -> String? {
  self.prefs.get_string(key, group="kv")
}

///|
pub fn LinuxCapBridge::kv_set(
  self : LinuxCapBridge,
  key : String,
  value : String,
) -> Unit {
  self.prefs.set_string(key, value, group="kv")
  let keys = self.kv_keys()
  if !keys.contains(key) {
    keys.push(key)
    self.save_kv_keys(keys)
  } else {
    ignore(self.prefs.save())
  }
}

///|
pub fn LinuxCapBridge::kv_remove(self : LinuxCapBridge, key : String) -> Unit {
  self.prefs.remove(key, group="kv")
  let keys = self.kv_keys().filter(fn(k) { k != key })
  self.save_kv_keys(keys)
}

///|
pub fn LinuxCapBridge::kv_clear(self : LinuxCapBridge) -> Unit {
  for k in self.kv_keys() {
    self.prefs.remove(k, group="kv")
  }
  self.save_kv_keys([])
}

///|
pub fn LinuxCapBridge::secret_get(
  self : LinuxCapBridge,
  key : String,
) -> Result[String?, String] {
  if @Secret.is_service_available() {
    try {
      match @Secret.try_password_lookup([("app", self.app_id), ("key", key)]) {
        Some(s) => return Ok(Some(s))
        None => ()
      }
    } catch {
      _ => ()
    }
  }
  Ok(self.prefs.get_string(key, group="secrets_fallback"))
}

///|
pub fn LinuxCapBridge::secret_set(
  self : LinuxCapBridge,
  key : String,
  value : String,
) -> Result[Unit, String] {
  if @Secret.is_service_available() {
    try {
      let ok = @Secret.try_password_store(
        [("app", self.app_id), ("key", key)],
        "\{self.app_id}:\{key}",
        value,
      )
      if ok {
        return Ok(())
      }
    } catch {
      _ => ()
    }
  }
  self.prefs.set_string(key, value, group="secrets_fallback")
  self.prefs.save()
}

///|
pub fn LinuxCapBridge::secret_delete(
  self : LinuxCapBridge,
  key : String,
) -> Result[Bool, String] {
  let mut cleared = false
  if @Secret.is_service_available() {
    try {
      cleared = @Secret.try_password_clear([("app", self.app_id), ("key", key)])
    } catch {
      _ => ()
    }
  }
  if self.prefs.get_string(key, group="secrets_fallback") is Some(_) {
    self.prefs.remove(key, group="secrets_fallback")
    ignore(self.prefs.save())
    cleared = true
  }
  Ok(cleared)
}

///|
pub fn LinuxCapBridge::net_start(
  self : LinuxCapBridge,
  meta_json : String,
  body : Bytes,
) -> Int32 {
  let (url, meth, headers, _timeout_ms) = @caps_bundle.parse_net_meta_json(
    meta_json,
  )
  if url == "" {
    self.net_last_err.val = "invalid_request: empty url"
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
  let run_fetch = async fn() {
    try {
      let (status, resp_hdrs, resp_bytes) = @Soup.fetch_bytes_async(
        url,
        method_=meth,
        headers~,
        body=req_body,
        session=self.soup_session,
      )
      self.net_buffers.set(h, resp_bytes)
      self.net_completed.push(
        "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"url\":" +
        @caps_bundle.encode_json_string(url) +
        ",\"headers\":" +
        @caps_bundle.encode_headers_json(resp_hdrs) +
        ",\"bytes\":\{resp_bytes.length()}}",
      )
    } catch {
      e => {
        let msg = e.to_string()
        self.net_last_err.val = "network: \{msg}"
        self.net_completed.push(
          "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":" +
          @caps_bundle.encode_json_string(msg) +
          "}",
        )
      }
    }
    ignore(self.net_cancellables.remove(h))
    self.net_in_flight.val = (self.net_in_flight.val - 1).max(0)
    (self.wake)()
  }
  match self.scope_ref.val {
    Some(scope) => scope.spawn_bg(run_fetch)
    None => @LinuxRuntime.run_async_with_glib(run_fetch)
  }
  h
}

///|
pub fn LinuxCapBridge::net_poll(self : LinuxCapBridge) -> String? {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub fn LinuxCapBridge::net_take_buffer(
  self : LinuxCapBridge,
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
pub fn LinuxCapBridge::net_cancel(
  self : LinuxCapBridge,
  handle : Int32,
) -> Unit {
  ignore(self.net_cancellables.remove(handle))
  ignore(self.net_buffers.remove(handle))
}

///|
pub fn LinuxCapBridge::net_last_error(self : LinuxCapBridge) -> String {
  self.net_last_err.val
}

///|
pub fn LinuxCapBridge::has_pending_io(self : LinuxCapBridge) -> Bool {
  self.net_in_flight.val > 0 ||
  self.net_completed.length() > 0 ||
  self.io_events.length() > 0 ||
  self.files_done_queue.length() > 0
}

///|
pub fn LinuxCapBridge::io_open(
  self : LinuxCapBridge,
  kind : String,
  url : String,
  _meta : String,
) -> Int32 {
  if kind != "ws" {
    return -1
  }
  let h = self.io_next.val
  self.io_next.val = h + 1
  match self.scope_ref.val {
    Some(scope) =>
      scope.spawn_bg(async fn() {
        try {
          let conn = @Soup.connect_websocket_async(
            url,
            session=self.soup_session,
          )
          self.io_ws.set(h, conn)
          let _s1 = conn.on_text_message(fn(txt) {
            self.io_events.push(
              "{\"t\":\"message\",\"h\":\{h},\"data\":" +
              @caps_bundle.encode_json_string(txt) +
              "}",
            )
            (self.wake)()
          })
          let _s2 = conn.on_bytes_message(fn(b) {
            let bid = self.io_next_blob.val
            self.io_next_blob.val = bid + 1
            self.io_blobs.set(bid, b)
            self.io_events.push("{\"t\":\"message\",\"h\":\{h},\"x\":\{bid}}")
            (self.wake)()
          })
          let _s3 = conn.on_closed(fn() {
            ignore(self.io_ws.remove(h))
            self.io_events.push(
              "{\"t\":\"close\",\"h\":\{h},\"code\":1000,\"reason\":\"\",\"clean\":true}",
            )
            (self.wake)()
          })
          self.io_events.push("{\"t\":\"open\",\"h\":\{h}}")
        } catch {
          e =>
            self.io_events.push(
              "{\"t\":\"error\",\"h\":\{h},\"message\":" +
              @caps_bundle.encode_json_string(e.to_string()) +
              "}",
            )
        }
        (self.wake)()
      })
    None => return -1
  }
  h
}

///|
pub fn LinuxCapBridge::io_send_text(
  self : LinuxCapBridge,
  handle : Int32,
  text : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(conn) => conn.send_text(text)
    None => ()
  }
}

///|
pub fn LinuxCapBridge::io_send_bytes(
  self : LinuxCapBridge,
  handle : Int32,
  data : Bytes,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(conn) => conn.send_bytes(data)
    None => ()
  }
}

///|
pub fn LinuxCapBridge::io_close(
  self : LinuxCapBridge,
  handle : Int32,
  code : Int32,
  reason : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(conn) => {
      ignore(self.io_ws.remove(handle))
      conn.close_checked(code~, reason~)
    }
    None => ()
  }
}

///|
pub fn LinuxCapBridge::io_poll(self : LinuxCapBridge) -> String? {
  if self.io_events.length() == 0 {
    return None
  }
  let rid = self.io_next_receipt.val
  self.io_next_receipt.val = rid + 1
  let out = "[" + self.io_events.join(",") + "]"
  self.io_receipts.set(rid, out)
  self.io_events.clear()
  Some(out)
}

///|
pub fn LinuxCapBridge::io_consume(
  self : LinuxCapBridge,
  receipt : Int32,
) -> Unit {
  ignore(self.io_receipts.remove(receipt))
}

///|
pub fn LinuxCapBridge::io_bytes(self : LinuxCapBridge, x : Int32) -> Bytes? {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}

///|
pub fn LinuxCapBridge::file_panel_open(
  self : LinuxCapBridge,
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
  match self.scope_ref.val {
    Some(scope) => {
      self.files_status.val = "pending"
      let win = (self.window_fn)()
      let mut title_opt : String? = None
      let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
        e => Err(e)
      }
      match parsed {
        Ok(Object(m)) =>
          if m.get("title") is Some(String(t)) {
            if t != "" {
              title_opt = Some(t)
            }
          }
        _ => ()
      }
      scope.spawn_bg(async fn() {
        let dlg = @Gtk.FileDialog::new()
        match title_opt {
          Some(t) => dlg.set_title(t)
          None => ()
        }
        try {
          let gfile = match win {
            Some(w) => dlg.open_async(Some(w))
            None => dlg.open_async(None)
          }
          match gfile.path() {
            Some(p) if p != "" => {
              self.files_paths.push(p)
              self.files_status.val = "ready"
              self.files_done_queue.push("ready")
            }
            _ => {
              self.files_status.val = "cancelled"
              self.files_done_queue.push("cancelled")
            }
          }
        } catch {
          _ => {
            self.files_status.val = "cancelled"
            self.files_done_queue.push("cancelled")
          }
        }
        (self.wake)()
      })
      "{\"opened\":true}"
    }
    None => "{\"opened\":false}"
  }
}
