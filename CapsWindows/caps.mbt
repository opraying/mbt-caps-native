///|
/// Real Windows OS capability bridge (`Winuser` clipboard text/RGBA, Registry +
/// `Dpapi` secrets, `Sysinfoapi`/`Winnls` sys & locale, background `Winhttp` HTTP,
/// `Shobjidl_core` FileOpen/FileSave dialogs) over `opraying/win32`.

///|
const WIN_HKEY_CURRENT_USER : UInt64 = 0xFFFFFFFF80000001UL

///|
fn win_bytes_to_hex(b : Bytes) -> String {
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
fn win_hex_nibble(ch : Int32) -> Int32? {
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
fn win_hex_to_bytes(s : String) -> Bytes? {
  if s.length() % 2 != 0 {
    return None
  }
  let n = s.length() / 2
  let arr : Array[Byte] = Array::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = win_hex_nibble(s[i * 2].to_int())
    let lo = win_hex_nibble(s[i * 2 + 1].to_int())
    match (hi, lo) {
      (Some(a), Some(b)) => arr[i] = ((a << 4) | b).to_byte()
      _ => return None
    }
  }
  Some(Bytes::from_array(arr[:]))
}

///|
fn win_file_name(path : String) -> String {
  let mut last = -1
  for i = 0; i < path.length(); i = i + 1 {
    if path[i] == '\\' || path[i] == '/' {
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
pub struct Win32CapBridge {
  app_id : String
  headless : Bool
  mut wake : () -> Unit
  mut hwnd_fn : () -> UInt64
  fallback_clip : Ref[String]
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
  io_ws : Map[Int32, @Winhttp.WinHttpWebSocket]
  io_receipts : Map[Int32, String]
  io_next_receipt : Ref[Int32]
  files_paths : Array[String]
  files_status : Ref[String]
  files_done_queue : Array[String]
}

///|
pub fn Win32CapBridge::new(
  app_id~ : String = "dev.example.windows",
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
  hwnd_fn~ : () -> UInt64 = fn() { 0UL },
) -> Win32CapBridge {
  {
    app_id,
    headless,
    wake,
    hwnd_fn,
    fallback_clip: Ref(""),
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
    files_paths: [],
    files_status: Ref("empty"),
    files_done_queue: [],
  }
}

///|
pub fn Win32CapBridge::set_wake(
  self : Win32CapBridge,
  wake : () -> Unit,
) -> Unit {
  self.wake = wake
}

///|
pub fn Win32CapBridge::set_hwnd_provider(
  self : Win32CapBridge,
  hwnd_fn : () -> UInt64,
) -> Unit {
  self.hwnd_fn = hwnd_fn
}

///|
pub fn Win32CapBridge::sys_hostname(_self : Win32CapBridge) -> String {
  @Sysinfoapi.computer_name() catch {
    _ => "localhost"
  }
}

///|
pub fn Win32CapBridge::sys_locale(_self : Win32CapBridge) -> String {
  let loc = @Winnls.user_default_locale_name() catch { _ => "en-US" }
  if loc != "" {
    loc
  } else {
    "en-US"
  }
}

///|
pub fn Win32CapBridge::sys_os_version(_self : Win32CapBridge) -> String {
  try {
    let v = @Sysinfoapi.os_version()
    "\{v.product_name} \{v.major}.\{v.minor}.\{v.build}"
  } catch {
    _ => "Windows"
  }
}

///|
pub fn Win32CapBridge::sys_cpu_count(_self : Win32CapBridge) -> Int32 {
  @Sysinfoapi.number_of_processors().reinterpret_as_int().max(1)
}

///|
pub fn Win32CapBridge::sys_arch(_self : Win32CapBridge) -> String {
  @Sysinfoapi.processor_architecture_name()
}

///|
pub fn Win32CapBridge::clipboard_read_text(self : Win32CapBridge) -> String {
  if self.headless {
    return self.fallback_clip.val
  }
  try {
    match @Winuser.clipboard_get_text() {
      Some(s) => s
      None => self.fallback_clip.val
    }
  } catch {
    _ => self.fallback_clip.val
  }
}

///|
pub fn Win32CapBridge::clipboard_write_text(
  self : Win32CapBridge,
  text : String,
) -> Unit {
  self.fallback_clip.val = text
  if !self.headless {
    @Winuser.clipboard_set_text(text) catch {
      _ => ()
    }
  }
}

///|
pub fn Win32CapBridge::clipboard_has_image(self : Win32CapBridge) -> Bool {
  if self.headless {
    return false
  }
  @Winuser.clipboard_has_rgba()
}

///|
pub fn Win32CapBridge::clipboard_read_rgba(
  self : Win32CapBridge,
) -> (Int32, Int32, Bytes)? {
  if self.headless {
    return None
  }
  @Winuser.clipboard_get_rgba() catch {
    _ => None
  }
}

///|
pub fn Win32CapBridge::clipboard_write_rgba(
  self : Win32CapBridge,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool {
  if self.headless {
    return false
  }
  try {
    @Winuser.clipboard_set_rgba(rgba, w, h)
    true
  } catch {
    _ => false
  }
}

///|
fn Win32CapBridge::reg_kv_subkey(self : Win32CapBridge) -> String {
  let clean = self.app_id
    .replace_all(old="/", new="_")
    .replace_all(old="\\", new="_")
  "Software\\\{clean}\\kv"
}

///|
fn Win32CapBridge::reg_sec_subkey(self : Win32CapBridge) -> String {
  let clean = self.app_id
    .replace_all(old="/", new="_")
    .replace_all(old="\\", new="_")
  "Software\\\{clean}\\sec"
}

///|
pub fn Win32CapBridge::kv_keys(self : Win32CapBridge) -> Array[String] {
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, self.reg_kv_subkey())
    defer (rk.close() catch { _ => () })
    let raw = @Winreg.reg_get_string(rk, "__keys__")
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
  } catch {
    _ => {
      let out : Array[String] = []
      self.fallback_kv.each(fn(k, _) { out.push(k) })
      out
    }
  }
}

///|
fn Win32CapBridge::save_kv_keys(
  _self : Win32CapBridge,
  rk : @Winreg.RegKey,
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
  @Winreg.reg_set_string(rk, "__keys__", sb.to_string()) catch {
    _ => ()
  }
}

///|
pub fn Win32CapBridge::kv_get(self : Win32CapBridge, key : String) -> String? {
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, self.reg_kv_subkey())
    defer (rk.close() catch { _ => () })
    Some(@Winreg.reg_get_string(rk, key))
  } catch {
    _ => self.fallback_kv.get(key)
  }
}

///|
pub fn Win32CapBridge::kv_set(
  self : Win32CapBridge,
  key : String,
  value : String,
) -> Unit {
  self.fallback_kv.set(key, value)
  try {
    let rk = @Winreg.reg_create_key(WIN_HKEY_CURRENT_USER, self.reg_kv_subkey())
    defer (rk.close() catch { _ => () })
    let keys = self.kv_keys()
    @Winreg.reg_set_string(rk, key, value)
    if !keys.contains(key) {
      keys.push(key)
      self.save_kv_keys(rk, keys)
    }
  } catch {
    _ => ()
  }
}

///|
pub fn Win32CapBridge::kv_remove(self : Win32CapBridge, key : String) -> Unit {
  ignore(self.fallback_kv.remove(key))
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, self.reg_kv_subkey())
    defer (rk.close() catch { _ => () })
    let keys = self.kv_keys().filter(fn(k) { k != key })
    @Winreg.reg_delete_value(rk, key)
    self.save_kv_keys(rk, keys)
  } catch {
    _ => ()
  }
}

///|
pub fn Win32CapBridge::kv_clear(self : Win32CapBridge) -> Unit {
  self.fallback_kv.clear()
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, self.reg_kv_subkey())
    defer (rk.close() catch { _ => () })
    for k in self.kv_keys() {
      @Winreg.reg_delete_value(rk, k) catch {
        _ => ()
      }
    }
    self.save_kv_keys(rk, [])
  } catch {
    _ => ()
  }
}

///|
pub fn Win32CapBridge::secret_get(
  self : Win32CapBridge,
  key : String,
) -> Result[String?, String] {
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, self.reg_sec_subkey())
    defer (rk.close() catch { _ => () })
    let hex_blob = @Winreg.reg_get_string(rk, key)
    match win_hex_to_bytes(hex_blob) {
      Some(cipher) => {
        let plain = @Dpapi.unprotect(cipher)
        Ok(Some(@utf8.decode_lossy(plain[:])))
      }
      None => Ok(None)
    }
  } catch {
    _ => Ok(self.fallback_secrets.get(key))
  }
}

///|
pub fn Win32CapBridge::secret_set(
  self : Win32CapBridge,
  key : String,
  value : String,
) -> Result[Unit, String] {
  self.fallback_secrets.set(key, value)
  try {
    let cipher = @Dpapi.protect(@utf8.encode(value))
    let rk = @Winreg.reg_create_key(
      WIN_HKEY_CURRENT_USER,
      self.reg_sec_subkey(),
    )
    defer (rk.close() catch { _ => () })
    @Winreg.reg_set_string(rk, key, win_bytes_to_hex(cipher))
    Ok(())
  } catch {
    _ => Ok(())
  }
}

///|
pub fn Win32CapBridge::secret_delete(
  self : Win32CapBridge,
  key : String,
) -> Result[Bool, String] {
  let mut had = self.fallback_secrets.contains(key)
  ignore(self.fallback_secrets.remove(key))
  try {
    let rk = @Winreg.reg_open_key(WIN_HKEY_CURRENT_USER, self.reg_sec_subkey())
    defer (rk.close() catch { _ => () })
    @Winreg.reg_delete_value(rk, key)
    had = true
  } catch {
    _ => ()
  }
  Ok(had)
}

///|
pub fn Win32CapBridge::net_start(
  self : Win32CapBridge,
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
  let do_spawn : Result[@Win32Runtime.OwnedHandle, @Win32Runtime.Win32Failure] = Ok(
    @Win32Runtime.spawn_thread(fn() {
      try {
        let (status, resp_hdrs, resp_bytes) = @Winhttp.http_request_bytes(
          url,
          method_=meth,
          headers~,
          body=req_body,
        )
        @Win32Runtime.dispatch_main(fn() {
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
          @Win32Runtime.dispatch_main(fn() {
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
      0U
    }),
  ) catch {
    e => Err(e)
  }
  match do_spawn {
    Ok(handle) => ignore(handle.close())
    Err(_) => {
      // Fallback synchronous if thread spawn failed
      try {
        let (status, resp_hdrs, resp_bytes) = @Winhttp.http_request_bytes(
          url,
          method_=meth,
          headers~,
          body=req_body,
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
      self.net_in_flight.val = (self.net_in_flight.val - 1).max(0)
    }
  }
  h
}

///|
pub fn Win32CapBridge::net_poll(self : Win32CapBridge) -> String? {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub fn Win32CapBridge::net_take_buffer(
  self : Win32CapBridge,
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
pub fn Win32CapBridge::net_cancel(
  self : Win32CapBridge,
  handle : Int32,
) -> Unit {
  ignore(self.net_buffers.remove(handle))
}

///|
pub fn Win32CapBridge::net_last_error(self : Win32CapBridge) -> String {
  self.net_last_err.val
}

///|
pub fn Win32CapBridge::has_pending_io(self : Win32CapBridge) -> Bool {
  self.net_in_flight.val > 0 ||
  self.net_completed.length() > 0 ||
  self.io_connecting.val > 0 ||
  self.io_events.length() > 0 ||
  self.files_done_queue.length() > 0
}
