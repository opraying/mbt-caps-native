///|
/// Capability alignment for the web platform: mount implemented `*Driver`s
/// onto `NativeCapBundle`.
///
/// When `headless == false` (the default for live browser execution), EVERY
/// slot uses either a real W3C Browser API driver or an explicit honest
/// unsupported / unavailable driver — NEVER a stateful `Memory*Driver` stand-in
/// (`MemoryPermissionDriver`, `MemoryPowerDriver`, `MemoryDeviceDriver`,
/// `MemoryLoginItemDriver`, `MemorySingleInstanceDriver`) that reports fake
/// success!

///|
pub struct WebKvStorageDriver {
  priv app_id : String
  priv mem : Map[String, String]
}

///|
pub fn WebKvStorageDriver::new(app_id : String) -> WebKvStorageDriver {
  { app_id, mem: Map([]), }
}

///|
fn WebKvStorageDriver::prefix(self : WebKvStorageDriver) -> String {
  "app:origin:\{self.app_id}:"
}

///|
fn WebKvStorageDriver::index_key(self : WebKvStorageDriver) -> String {
  "app:origin:\{self.app_id}:__keys__"
}

///|
fn WebKvStorageDriver::save_keys(
  self : WebKvStorageDriver,
  keys : Array[String],
) -> Unit {
  let encoded = Json::array(keys.map(fn(k) { Json::string(k) })).stringify()
  let idx_k = self.index_key()
  self.mem[idx_k] = encoded
  @Storage.safe_storage_set(idx_k, encoded)
}

///|
pub impl @cap_session.KvStorageDriver for WebKvStorageDriver with fn kv_get(
  self,
  k,
) {
  let sk = self.prefix() + k
  match self.mem.get(sk) {
    Some(v) => Some(v)
    None =>
      match @Storage.safe_storage_get(sk) {
        Some(v) => {
          self.mem[sk] = v
          Some(v)
        }
        None => None
      }
  }
}

///|
pub impl @cap_session.KvStorageDriver for WebKvStorageDriver with fn kv_set(
  self,
  k,
  v,
) {
  let sk = self.prefix() + k
  self.mem[sk] = v
  @Storage.safe_storage_set(sk, v)
  let keys = @cap_session.KvStorageDriver::kv_keys(self)
  if !keys.contains(k) {
    keys.push(k)
    self.save_keys(keys)
  }
}

///|
pub impl @cap_session.KvStorageDriver for WebKvStorageDriver with fn kv_remove(
  self,
  k,
) {
  let sk = self.prefix() + k
  self.mem.remove(sk)
  @Storage.safe_storage_remove(sk)
  let keys = @cap_session.KvStorageDriver::kv_keys(self).filter(fn(x) { x != k })
  self.save_keys(keys)
}

///|
pub impl @cap_session.KvStorageDriver for WebKvStorageDriver with fn kv_clear(
  self,
) {
  let pref = self.prefix()
  for k in @cap_session.KvStorageDriver::kv_keys(self) {
    let sk = pref + k
    self.mem.remove(sk)
    @Storage.safe_storage_remove(sk)
  }
  self.save_keys([])
}

///|
pub impl @cap_session.KvStorageDriver for WebKvStorageDriver with fn kv_keys(
  self,
) {
  let idx_k = self.index_key()
  let raw_opt = match self.mem.get(idx_k) {
    Some(v) => Some(v)
    None => @Storage.safe_storage_get(idx_k)
  }
  match raw_opt {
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
pub struct WebSecretStoreDriver {
  priv secrets : WebEncryptedSecretStore
}

///|
pub fn WebSecretStoreDriver::new(
  secrets : WebEncryptedSecretStore,
) -> WebSecretStoreDriver {
  { secrets, }
}

///|
pub impl @cap_session.SecretStoreDriver for WebSecretStoreDriver with fn secret_get(
  self,
  k,
) {
  Ok(self.secrets.get(k))
}

///|
pub impl @cap_session.SecretStoreDriver for WebSecretStoreDriver with fn secret_set(
  self,
  k,
  v,
) {
  if self.secrets.set(k, v) {
    Ok(())
  } else {
    Err("caps-web: secret store unavailable or encryption failed")
  }
}

///|
pub impl @cap_session.SecretStoreDriver for WebSecretStoreDriver with fn secret_delete(
  self,
  k,
) {
  Ok(self.secrets.delete(k))
}

///|
pub struct WebNetIoDriver {
  priv bridge : WebCapBridge
  priv wake : () -> Unit
  priv net_buffers : Map[Int32, Bytes]
  priv net_completed : Array[String]
  priv mut net_next : Int32
  priv mut net_in_flight : Int32
  priv mut last_error : String
  priv ws_conns : Map[Int32, @WebSocket.WebSocket]
  priv ws_subs : Map[Int32, Array[@JsRuntime.Subscription]]
  priv ws_events : Array[String]
  priv ws_blobs : Map[Int32, Bytes]
  priv mut ws_next : Int32
  priv mut ws_next_blob : Int32
  priv ws_receipts : Map[Int32, String]
  priv mut ws_next_receipt : Int32
}

///|
pub fn WebNetIoDriver::new(
  bridge : WebCapBridge,
  wake~ : () -> Unit = fn() { () },
) -> WebNetIoDriver {
  {
    bridge,
    wake,
    net_buffers: Map([]),
    net_completed: [],
    net_next: 1,
    net_in_flight: 0,
    last_error: "",
    ws_conns: Map([]),
    ws_subs: Map([]),
    ws_events: [],
    ws_blobs: Map([]),
    ws_next: 1,
    ws_next_blob: 1,
    ws_receipts: Map([]),
    ws_next_receipt: 1,
  }
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn net_start(
  self,
  meta_json,
  body,
) {
  let (url, meth, hdrs, _timeout_ms) = @caps_bundle.parse_net_meta_json(
    meta_json,
  )
  if url == "" {
    self.last_error = "invalid_request: empty url"
    return -1
  }
  let h = self.net_next
  self.net_next = h + 1
  match self.bridge.net_stubs.get(url) {
    Some(resp) => {
      let bytes = @utf8.encode(resp.body)
      self.net_buffers[h] = bytes
      self.net_completed.push(
        "{\"h\":\{h},\"t\":\"done\",\"status\":\{resp.status},\"url\":" +
        @caps_bundle.encode_json_string(url) +
        ",\"headers\":{\"content-type\":" +
        @caps_bundle.encode_json_string(resp.content_type) +
        "},\"bytes\":\{bytes.length()}}",
      )
      self.last_error = ""
      (self.wake)()
    }
    None =>
      if WebCapBridge::fetch_available() {
        self.last_error = ""
        self.net_in_flight += 1
        let body_str : String? = if body.length() > 0 &&
          meth != "GET" &&
          meth != "HEAD" {
          Some(@utf8.decode_lossy(body[:]))
        } else {
          None
        }
        @JsRuntime.run_async(async fn() {
          match
            self.bridge.net_fetch_async(
              url,
              method_=meth,
              headers=hdrs,
              body?=body_str,
            ) {
            Ok((status, data, pairs)) => {
              self.net_in_flight = (self.net_in_flight - 1).max(0)
              self.net_buffers[h] = data
              self.net_completed.push(
                "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"url\":" +
                @caps_bundle.encode_json_string(url) +
                ",\"headers\":" +
                @caps_bundle.encode_headers_json(pairs) +
                ",\"bytes\":\{data.length()}}",
              )
            }
            Err(msg) => {
              self.net_in_flight = (self.net_in_flight - 1).max(0)
              self.last_error = msg
              self.net_completed.push(
                "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":" +
                @caps_bundle.encode_json_string(msg) +
                "}",
              )
            }
          }
          (self.wake)()
        })
      } else {
        let msg = "caps-web: fetch is unavailable for \{url}"
        self.last_error = msg
        self.net_completed.push(
          "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":" +
          @caps_bundle.encode_json_string(msg) +
          "}",
        )
        (self.wake)()
      }
  }
  h
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn net_poll(self) {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn net_take_buffer(
  self,
  h,
) {
  match self.net_buffers.get(h) {
    Some(b) => {
      self.net_buffers.remove(h)
      Some(b)
    }
    None => None
  }
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn net_cancel(self, h) {
  self.net_buffers.remove(h)
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn net_last_error(
  self,
) {
  self.last_error
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn has_pending_io(
  self,
) {
  self.net_in_flight > 0 ||
  self.net_completed.length() > 0 ||
  self.ws_events.length() > 0
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_open(
  self,
  kind,
  url,
  _meta,
) {
  if kind != "ws" || url == "" || !@WebSocket.is_available() {
    return -1
  }
  let ws = @WebSocket.WebSocket::new(url) catch { _ => return -1 }
  ws.set_binary_type("arraybuffer")
  let h = self.ws_next
  self.ws_next = h + 1
  self.ws_conns[h] = ws
  let subs : Array[@JsRuntime.Subscription] = []
  subs.push(
    ws.on_open(fn(_ev) {
      self.ws_events.push("{\"t\":\"open\",\"h\":\{h}}")
      (self.wake)()
    }),
  )
  subs.push(
    ws.on_message(fn(msg) {
      match msg {
        @WebSocket.WebSocketMessage::Text(txt) => {
          self.ws_events.push(
            "{\"t\":\"message\",\"h\":\{h},\"data\":" +
            @caps_bundle.encode_json_string(txt) +
            "}",
          )
          (self.wake)()
        }
        @WebSocket.WebSocketMessage::Binary(b) => {
          let bid = self.ws_next_blob
          self.ws_next_blob = bid + 1
          self.ws_blobs[bid] = b
          self.ws_events.push("{\"t\":\"message\",\"h\":\{h},\"x\":\{bid}}")
          (self.wake)()
        }
        @WebSocket.WebSocketMessage::Other(_) => ()
      }
    }),
  )
  subs.push(
    ws.on_error(fn(_ev) {
      self.ws_events.push(
        "{\"t\":\"error\",\"h\":\{h},\"message\":\"websocket error\"}",
      )
      (self.wake)()
    }),
  )
  subs.push(
    ws.on_close(fn(code, reason, was_clean) {
      self.ws_conns.remove(h)
      match self.ws_subs.get(h) {
        Some(arr) => {
          for s in arr {
            s.cancel()
          }
          self.ws_subs.remove(h)
        }
        None => ()
      }
      self.ws_events.push(
        "{\"t\":\"close\",\"h\":\{h},\"code\":\{code},\"reason\":" +
        @caps_bundle.encode_json_string(reason) +
        ",\"clean\":\{was_clean}}",
      )
      (self.wake)()
    }),
  )
  self.ws_subs[h] = subs
  h
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_send_text(
  self,
  h,
  t,
) {
  match self.ws_conns.get(h) {
    Some(ws) => ws.send(t) catch { _ => () }
    None => ()
  }
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_send_bytes(
  self,
  h,
  b,
) {
  match self.ws_conns.get(h) {
    Some(ws) => ws.send_bytes(b) catch { _ => () }
    None => ()
  }
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_close(
  self,
  h,
  code,
  reason,
) {
  match self.ws_conns.get(h) {
    Some(ws) => {
      ws.close(code~, reason~) catch {
        _ => ()
      }
      self.ws_conns.remove(h)
      match self.ws_subs.get(h) {
        Some(arr) => {
          for s in arr {
            s.cancel()
          }
          self.ws_subs.remove(h)
        }
        None => ()
      }
      self.ws_events.push(
        "{\"t\":\"close\",\"h\":\{h},\"code\":\{code},\"reason\":" +
        @caps_bundle.encode_json_string(reason) +
        ",\"clean\":true}",
      )
      (self.wake)()
    }
    None => ()
  }
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_poll(self) {
  if self.ws_events.length() == 0 {
    return None
  }
  let rid = self.ws_next_receipt
  self.ws_next_receipt = rid + 1
  let batch = "[" + self.ws_events.join(",") + "]"
  self.ws_receipts[rid] = batch
  self.ws_events.clear()
  Some(batch)
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_consume(self, r) {
  self.ws_receipts.remove(r)
}

///|
pub impl @cap_session.NetIoDriver for WebNetIoDriver with fn io_bytes(self, x) {
  match self.ws_blobs.get(x) {
    Some(b) => {
      self.ws_blobs.remove(x)
      Some(b)
    }
    None => None
  }
}

///|
pub struct WebFilePanelDriver {
  priv store : WebIndexedDbStore
  priv wake : () -> Unit
  priv mut status : String
  priv picked : Array[(String, String)]
  priv done_queue : Array[String]
}

///|
pub fn WebFilePanelDriver::new(
  store : WebIndexedDbStore,
  wake~ : () -> Unit = fn() { () },
) -> WebFilePanelDriver {
  { store, wake, status: "empty", picked: [], done_queue: [], }
}

///|
fn web_fp_name(path : String) -> String {
  match path.rev_find("/") {
    Some(i) if i + 1 < path.length() => path[i + 1:].to_owned()
    _ => path
  }
}

///|
fn web_fp_clean_rel(raw : String) -> String {
  let parts : Array[String] = []
  for seg in raw.split("/") {
    let s = seg.to_owned()
    if s != "" && s != "." && s != ".." {
      parts.push(s)
    }
  }
  parts.join("/")
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_open(
  self,
  _mode_json,
) {
  self.picked.clear()
  self.status = "pending"
  web_pick_open_file(
    self.store,
    fn(path_opt) {
      self.picked.clear()
      match path_opt {
        Some(p) if p != "" => {
          let rel = web_fp_clean_rel(p)
          self.picked.push((web_fp_name(p), rel))
          self.status = "ready"
          self.done_queue.push("ready")
        }
        _ => {
          self.status = "cancelled"
          self.done_queue.push("cancelled")
        }
      }
      (self.wake)()
    },
    on_wake=fn() { () },
  )
  "{\"opened\":true}"
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_save(
  self,
  mode_json,
) {
  self.picked.clear()
  self.status = "pending"
  let mut def_name = "export.txt"
  let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
    e => Err(e)
  }
  if parsed is Ok(Object(m)) {
    if m.get("defaultName") is Some(String(n)) && n != "" {
      def_name = n
    }
  }
  web_pick_save_file(
    def_name,
    fn(path_opt) {
      self.picked.clear()
      match path_opt {
        Some(p) if p != "" => {
          let rel = web_fp_clean_rel(p)
          self.picked.push((web_fp_name(p), rel))
          self.status = "ready"
          self.done_queue.push("ready")
        }
        _ => {
          self.status = "cancelled"
          self.done_queue.push("cancelled")
        }
      }
      (self.wake)()
    },
    on_wake=fn() { () },
  )
  "{\"opened\":true}"
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_info(
  self,
) {
  if self.status != "ready" {
    return self.status
  }
  let items : Array[Json] = []
  for item in self.picked {
    let (name, rel) = item
    let sz = match self.store.fs_files.get(rel) {
      Some(b) => b.length().to_double()
      None => 0.0
    }
    items.push(
      Json::object({
        "name": Json::string(name),
        "path": Json::string("/" + rel),
        "size": Json::number(sz),
        "directory": Json::boolean(false),
        "downloading": Json::boolean(false),
      }),
    )
  }
  Json::object({ "items": Json::array(items) }).stringify()
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_read_bytes(
  self,
  index,
  offset,
  length,
) {
  if index < 0 || index >= self.picked.length() || offset < 0L || length <= 0 {
    return b""
  }
  let (_, rel) = self.picked[index]
  match self.store.fs_files.get(rel) {
    Some(bytes) => {
      if offset >= bytes.length().to_int64() {
        return b""
      }
      let start = offset.to_int()
      let avail = bytes.length() - start
      let take = if length < avail { length } else { avail }
      bytes[start:start + take].to_owned()
    }
    None => b""
  }
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_write(
  self,
  index,
  offset,
  data,
) {
  if index < 0 || index >= self.picked.length() || offset < 0L {
    return -1
  }
  let (_, rel) = self.picked[index]
  let merged = if offset == 0L {
    data
  } else {
    let max_bytes = 64 * 1024 * 1024
    if offset > max_bytes.to_int64() {
      return -1
    }
    let start = offset.to_int()
    if data.length() > max_bytes - start {
      return -1
    }
    let prev = self.store.fs_files.get(rel).unwrap_or(b"")
    let needed = (start + data.length()).max(prev.length())
    let buf = FixedArray::make(needed, b'\x00')
    for i = 0; i < prev.length(); i = i + 1 {
      buf[i] = prev[i]
    }
    for i = 0; i < data.length(); i = i + 1 {
      buf[start + i] = data[i]
    }
    Bytes::from_array(buf[:])
  }
  if self.store.put_bytes(rel, merged) == "" {
    return -1
  }
  data.length()
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_poll_done(
  self,
) {
  if self.done_queue.is_empty() {
    None
  } else {
    Some(self.done_queue.remove(0))
  }
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_release(
  self,
) {
  self.picked.clear()
  self.status = "empty"
  self.done_queue.clear()
}

///|
pub impl @cap_session.FilePanelDriver for WebFilePanelDriver with fn file_panel_has_pending(
  self,
) {
  !self.done_queue.is_empty()
}

///|
pub fn web_cap_bundle(
  core~ : @caps_bundle.CoreCapHooks,
  app_id~ : String = "web",
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  scale~ : Double = 1.0,
  headless~ : Bool = false,
  store~ : WebIndexedDbStore? = None,
  secrets~ : WebEncryptedSecretStore? = None,
  initial_url~ : String? = None,
  on_wake~ : () -> Unit = fn() { () },
  clipboard_driver~ : WebClipboardDriver? = None,
  power_driver~ : WebPowerDriver? = None,
  launcher_driver~ : WebLauncherDriver? = None,
  single_instance_driver~ : WebSingleInstanceDriver? = None,
  lookup_el~ : (Int32) -> @JsRuntime.Any? = web_lookup_data_node_id,
  bridge~ : WebCapBridge? = None,
) -> @caps_bundle.NativeCapBundle {
  let clip_drv = match clipboard_driver {
    Some(c) => c
    None => WebClipboardDriver::new()
  }
  let clipboard : &@caps_clipboard.ClipboardDriver = clip_drv
  let core = {
    ..core,
    clipboard_read: fn() { clipboard.read_text() },
    clipboard_write: fn(s) { clipboard.write_text(s) },
  }
  let eff_store = match store {
    Some(s) => s
    None => WebIndexedDbStore::new(app_id)
  }
  let eff_secrets = match secrets {
    Some(s) => s
    None => WebEncryptedSecretStore::new(app_id~, headless~)
  }
  let eff_bridge = match bridge {
    Some(b) => b
    None => WebCapBridge::new(paths=WebProductPaths::web(app_id~))
  }
  let kv_drv = WebKvStorageDriver::new(app_id)
  let secret_drv = WebSecretStoreDriver::new(eff_secrets)
  let net_drv = WebNetIoDriver::new(eff_bridge, wake=on_wake)
  let make_file_panel = fn(wake : () -> Unit) -> &@cap_session.FilePanelDriver {
    (WebFilePanelDriver::new(eff_store, wake~) : &@cap_session.FilePanelDriver)
  }
  let sqlite : &@caps_db.SqliteDriver = eff_store.sqlite_driver(headless~)
  let init_url : String? = match initial_url {
    Some(u) => Some(u)
    None => if headless { None } else { web_current_location_href() }
  }
  let dialog : &@caps_desktop_io.DialogDriver = if headless {
    (@caps_desktop_io.NoopDialogDriver::new() : &@caps_desktop_io.DialogDriver)
  } else {
    WebDialogDriver::new()
  }
  let eyedropper : &@caps_desktop_io.EyedropperProvider = if headless {
    (
      @caps_desktop_io.NoopEyedropperProvider::new() :
      &@caps_desktop_io.EyedropperProvider)
  } else {
    WebEyedropperProvider::new()
  }
  let launcher : &@caps_desktop_io.LauncherDriver = if headless {
    (
      @caps_desktop_io.NoopLauncherDriver::new() :
      &@caps_desktop_io.LauncherDriver)
  } else {
    match launcher_driver {
      Some(l) => l
      None => WebLauncherDriver::new()
    }
  }
  let permissions : &@caps_permissions.PermissionDriver = if headless {
    (
      @caps_permissions.MemoryPermissionDriver::new() :
      &@caps_permissions.PermissionDriver)
  } else {
    WebPermissionDriver::new(on_wake~)
  }
  let power : &@caps_power.PowerDriver = if headless {
    (@caps_power.MemoryPowerDriver::new() : &@caps_power.PowerDriver)
  } else {
    match power_driver {
      Some(p) => p
      None => WebPowerDriver::new(on_wake~)
    }
  }
  let device : &@caps_device.DeviceDriver = if headless {
    (@caps_device.MemoryDeviceDriver::new() : &@caps_device.DeviceDriver)
  } else {
    WebDeviceDriver::new()
  }
  let single_instance : &@caps_app_links.SingleInstanceDriver = if headless {
    (
      @caps_app_links.MemorySingleInstanceDriver::new() :
      &@caps_app_links.SingleInstanceDriver)
  } else {
    match single_instance_driver {
      Some(s) => s
      None => WebSingleInstanceDriver::new()
    }
  }
  let login_item : &@caps_app_links.LoginItemDriver = if headless {
    (
      @caps_app_links.MemoryLoginItemDriver::new() :
      &@caps_app_links.LoginItemDriver)
  } else {
    WebUnsupportedLoginItemDriver::new()
  }
  let web_bio = WebAuthnBiometricDriver::new(secrets=eff_secrets)
  let biometrics : &@caps_biometrics.BiometricDriver = if headless {
    (
      @caps_biometrics.MemoryBiometricsDriver::new(
        status=@caps_biometrics.BiometricStatus::Unavailable("web headless"),
      ) : &@caps_biometrics.BiometricDriver)
  } else {
    web_bio
  }
  let auth : &@caps_auth.AuthDriver = if headless {
    (@caps_auth.MemoryAuthDriver::new(supported=false) : &@caps_auth.AuthDriver)
  } else {
    WebAuthDriver::new(app_id~, bio=web_bio, on_wake~)
  }
  let diagnostics : &@caps_diagnostics.DiagnosticsDriver = if headless {
    (
      @caps_diagnostics.MemoryDiagnosticsDriver::new() :
      &@caps_diagnostics.DiagnosticsDriver)
  } else {
    WebDiagnosticsDriver::new(app_id~)
  }
  let location : &@caps_location.LocationDriver = if headless {
    (
      @caps_location.MemoryLocationDriver::new(supported=false) :
      &@caps_location.LocationDriver)
  } else {
    WebLocationDriver::new(on_wake~)
  }
  let share : &@caps_share.ShareDriver = if headless {
    (
      @caps_share.MemoryShareDriver::new(supported=false) :
      &@caps_share.ShareDriver)
  } else {
    WebShareDriver::new()
  }
  let haptics : &@caps_haptics.HapticsDriver = if headless {
    (@caps_haptics.NoopHapticsDriver::new() : &@caps_haptics.HapticsDriver)
  } else {
    WebHapticsDriver::new()
  }
  let now_playing : &@caps_now_playing.NowPlayingDriver = if headless {
    (
      @caps_now_playing.MemoryNowPlayingDriver::new(supported=false) :
      &@caps_now_playing.NowPlayingDriver)
  } else {
    WebNowPlayingDriver::new()
  }
  let gamepad : &@caps_gamepad.GamepadDriver = if headless {
    (
      @caps_gamepad.MemoryGamepadDriver::new(supported=false) :
      &@caps_gamepad.GamepadDriver)
  } else {
    WebGamepadDriver::new()
  }
  let speech : &@caps_speech.SpeechDriver = if headless {
    (
      @caps_speech.MemorySpeechDriver::new(
        stt_available=false,
        tts_available=false,
      ) : &@caps_speech.SpeechDriver)
  } else {
    WebSpeechDriver::new(on_wake~)
  }
  let print_pdf : &@caps_print_pdf.PrintPdfDriver = if headless {
    let pdf = @caps_print_pdf.MemoryPrintPdfDriver::new()
    pdf.set_available(false)
    (pdf : &@caps_print_pdf.PrintPdfDriver)
  } else {
    WebPrintDriver::new()
  }
  let audio_codec : &@WebAudio.AudioCodecDriver? = if headless {
    None
  } else {
    Some(@WebAudioBrowser.BrowserAudioCodec::new())
  }
  let audio_input : &@WebAudio.AudioInputDriver? = if headless {
    None
  } else {
    Some(@WebAudioBrowser.BrowserAudioInputDriver::new())
  }
  let camera : &@caps_camera.CameraDriver = if headless {
    (
      @caps_camera.MemoryCameraDriver::new(supported=false) :
      &@caps_camera.CameraDriver)
  } else {
    WebCameraDriver::new(store=eff_store, lookup_el~, on_wake~)
  }
  let sensors : &@caps_sensors.SensorDriver = if headless {
    (@caps_sensors.NoopSensorDriver::new() : &@caps_sensors.SensorDriver)
  } else {
    WebSensorDriver::new(on_wake~)
  }
  let push : &@caps_push.PushDriver = if headless {
    (@caps_push.MemoryPushDriver::new(supported=false) : &@caps_push.PushDriver)
  } else {
    WebPushDriver::new(on_wake~)
  }
  let vision : &@caps_vision.VisionDriver = if headless {
    (
      @caps_vision.MemoryVisionDriver::new(supported=false) :
      &@caps_vision.VisionDriver)
  } else {
    WebVisionDriver::new(on_wake~)
  }
  let recorder : &@caps_recorder.RecorderDriver = if headless {
    (
      @caps_recorder.MemoryRecorderDriver::new(available=false) :
      &@caps_recorder.RecorderDriver)
  } else {
    WebRecorderDriver::new(store=eff_store, on_wake~)
  }
  let webrtc : &@caps_webrtc.WebRtcDriver = if headless {
    (
      @caps_webrtc.MemoryWebRtcDriver::new(available=false) :
      &@caps_webrtc.WebRtcDriver)
  } else {
    WebRtcBrowserDriver::new(on_wake~)
  }
  let imageedit : &@caps_imageedit.ImageEditDriver = if headless {
    (
      @caps_imageedit.UnsupportedImageEditDriver::new() :
      &@caps_imageedit.ImageEditDriver)
  } else {
    WebImageEditDriver::new(store=eff_store, headless=false)
  }
  let audio_out = WebAudioOutputDriver::new()
  let make_audio = fn() -> &@caps_audio.AudioGraphDriver {
    (
      @caps_audio_wa.WebAudioGraphDriver::new(
        output=audio_out,
        codec?=audio_codec,
        input_driver?=audio_input,
      ) : &@caps_audio.AudioGraphDriver)
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=WebWindowManager::new(
      fallback_width=width,
      fallback_height=height,
      fallback_scale=scale,
      headless~,
    ),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=WebCryptoDriver::new(headless~),
    dialog~,
    notification=WebNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite~,
    pty=WebUnsupportedPtyDriver::new(),
    clipboard~,
    app_links=@caps_app_links.DeepLinkHost::new(initial_url=init_url),
    single_instance~,
    login_item~,
    menu=@caps_menu.NoopMenuDriver::new(),
    camera~,
    biometrics~,
    haptics~,
    share~,
    process=WebUnsupportedProcessDriver::new(),
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=WebUnsupportedDiscoveryDriver::new(),
    permissions~,
    sensors~,
    eyedropper~,
    updater=@caps_updater.NoopUpdaterDriver::new(),
    iap=@caps_iap.MemoryIapDriver::new(available=false),
    push~,
    location~,
    auth~,
    bluetooth=@caps_bluetooth.MemoryBleDriver::new(powered_on=false),
    nfc=@caps_nfc.MemoryNfcDriver::new(available=false),
    power~,
    background=@caps_background.MemoryBackgroundDriver::new(supported=false),
    speech~,
    now_playing~,
    vision~,
    gamepad~,
    cloud_sync=@caps_cloud_sync.MemoryCloudSyncDriver::new(available=false),
    diagnostics~,
    compliance=@caps_compliance.MemoryComplianceDriver::new(
      available=false,
      tracking_status=@caps_compliance.TrackingAuthStatus::NotApplicable,
    ),
    extensions=@caps_extensions.MemoryExtensionsDriver::new(available=false),
    recorder~,
    launcher~,
    pim=@caps_pim.MemoryPimDriver::new(available=false),
    health=@caps_health.MemoryHealthDriver::new(available=false),
    device~,
    print_pdf~,
    gameservices=@caps_gameservices.MemoryGameServicesDriver::new(
      available=false,
    ),
    webrtc~,
    maps=@caps_maps.MemoryMapsDriver::new(available=false),
    photos=@caps_photos.UnsupportedPhotosDriver::new(),
    imageedit~,
    analytics=@caps_analytics.MemoryAnalyticsDriver::new(
      enabled=false,
      consent=@caps_analytics.AnalyticsConsent::all_denied(),
    ),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
    kv_storage=Some(kv_drv),
    secret_store=Some(secret_drv),
    net_io=Some(net_drv),
    file_panel_factory=Some(make_file_panel),
  )
}
