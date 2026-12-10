// ============================================================================
// 2. TvOsCapBridge (`NSUserDefaults`, `Security` Keychain, `NSURLSession` HTTP/WS)
// ============================================================================

///|
fn tvos_extract_http_resp(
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
pub struct TvOsCapBridge {
  app_id : String
  wake : () -> Unit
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
}

///|
pub fn TvOsCapBridge::new(
  app_id~ : String = "dev.holt.tvos-host",
  wake~ : () -> Unit = fn() { () },
) -> TvOsCapBridge {
  {
    app_id,
    wake,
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
  }
}

///|
pub fn TvOsCapBridge::sys_hostname(_self : TvOsCapBridge) -> String {
  match @Darwin.host_name() {
    Some(h) if h != "" => h
    _ => "apple-tv"
  }
}

///|
pub fn TvOsCapBridge::sys_locale(_self : TvOsCapBridge) -> String {
  let loc = @Foundation.current_locale_identifier()
  if loc != "" {
    loc
  } else {
    "en-US"
  }
}

///|
pub fn TvOsCapBridge::sys_os_version(_self : TvOsCapBridge) -> String {
  @Foundation.NSProcessInfo::process_info().operating_system_version_string()
}

///|
pub fn TvOsCapBridge::sys_cpu_count(_self : TvOsCapBridge) -> Int32 {
  @Foundation.NSProcessInfo::process_info().processor_count().to_int().max(1)
}

///|
fn TvOsCapBridge::kv_prefix(self : TvOsCapBridge) -> String {
  "holt.tvos.kv.\{self.app_id}."
}

///|
fn TvOsCapBridge::kv_index_key(self : TvOsCapBridge) -> String {
  "holt.tvos.kv.\{self.app_id}.__keys__"
}

///|
fn TvOsCapBridge::save_kv_keys(
  self : TvOsCapBridge,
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
fn TvOsCapBridge::kc_service(self : TvOsCapBridge) -> String {
  "holt.tvos.\{self.app_id}"
}

///|
fn TvOsCapBridge::pump_ws_recv(
  self : TvOsCapBridge,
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
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn kv_get(self, k) {
  @Foundation.NSUserDefaults::standard().get_string(self.kv_prefix() + k)
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  let ud = @Foundation.NSUserDefaults::standard()
  ud.set_string_for_key(key=self.kv_prefix() + k, value=v)
  let keys = @caps_bundle.CoreCapTransport::kv_keys(self)
  if !keys.contains(k) {
    keys.push(k)
    self.save_kv_keys(keys)
  } else {
    ignore(ud.synchronize())
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn kv_remove(
  self,
  k,
) {
  let ud = @Foundation.NSUserDefaults::standard()
  ud.remove_key(key=self.kv_prefix() + k)
  let keys = @caps_bundle.CoreCapTransport::kv_keys(self).filter(fn(x) {
    x != k
  })
  self.save_kv_keys(keys)
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn kv_clear(self) {
  let ud = @Foundation.NSUserDefaults::standard()
  let prefix = self.kv_prefix()
  for k in @caps_bundle.CoreCapTransport::kv_keys(self) {
    ud.remove_key(key=prefix + k)
  }
  self.save_kv_keys([])
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn kv_keys(self) {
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
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn secret_get(
  self,
  k,
) {
  try {
    match @Security.keychain_get(self.kc_service(), k) {
      Some(b) => Ok(Some(@utf8.decode_lossy(b[:])))
      None => Ok(None)
    }
  } catch {
    err => Err("tvOS Keychain read failed: \{err}")
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  try {
    @Security.keychain_set(self.kc_service(), k, @utf8.encode(v))
    Ok(())
  } catch {
    err => Err("tvOS Keychain write failed: \{err}")
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn secret_delete(
  self,
  k,
) {
  Ok(@Security.keychain_delete(self.kc_service(), k)) catch {
    err => Err("tvOS Keychain delete failed: \{err}")
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn net_start(
  self,
  meta_json,
  body,
) {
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
          let (status, resp_url, hdrs_json) = tvos_extract_http_resp(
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
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn net_poll(self) {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn net_take_buffer(
  self,
  h,
) {
  match self.net_buffers.get(h) {
    Some(b) => {
      ignore(self.net_buffers.remove(h))
      Some(b)
    }
    None => None
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn net_cancel(
  self,
  h,
) {
  match self.net_tasks.get(h) {
    Some(task) => {
      task.as_nsurlsessiontask().cancel()
      ignore(self.net_tasks.remove(h))
    }
    None => ()
  }
  ignore(self.net_buffers.remove(h))
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn net_last_error(
  self,
) {
  self.net_last_err.val
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn has_pending_io(
  self,
) {
  self.net_tasks.length() > 0 ||
  self.net_completed.length() > 0 ||
  self.io_events.length() > 0
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_open(
  self,
  kind,
  url,
  _meta,
) {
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
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  match self.io_ws.get(h) {
    Some(task) =>
      task.send_message(
        @Foundation.NSURLSessionWebSocketMessage::new_with_string(t),
        fn(_) { () },
      )
    None => ()
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  match self.io_ws.get(h) {
    Some(task) =>
      task.send_message(
        @Foundation.NSURLSessionWebSocketMessage::new_with_data(
          @Foundation.NSData::from_bytes(b),
        ),
        fn(_) { () },
      )
    None => ()
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  match self.io_ws.get(h) {
    Some(task) => {
      ignore(self.io_ws.remove(h))
      @Foundation.ws_close(task, code=c, reason=@utf8.encode(r))
      self.io_events.push(
        "{\"t\":\"close\",\"h\":\{h},\"code\":\{c},\"reason\":" +
        @caps_bundle.encode_json_string(r) +
        ",\"clean\":true}",
      )
      (self.wake)()
    }
    None => ()
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_poll(self) {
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
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_consume(
  self,
  r,
) {
  ignore(self.io_receipts.remove(r))
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn io_bytes(
  self,
  x,
) {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn file_panel_open(
  _self,
  _m,
) {
  "unsupported"
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn file_panel_save(
  _self,
  _m,
) {
  "unsupported"
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn file_panel_info(
  _self,
) {
  "{\"status\":\"unsupported\",\"items\":[]}"
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn file_panel_read_bytes(
  _self,
  _i,
  _o,
  _l,
) {
  b""
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn file_panel_write(
  _self,
  _i,
  _o,
  _s,
) {
  -1
}

///|
pub impl @caps_bundle.CoreCapTransport for TvOsCapBridge with fn file_panel_poll_done(
  _self,
) {
  None
}

// ============================================================================
// 3. TvOsAudioOutputDriver, TvOsCryptoDriver, TvOsWindowManager
// ============================================================================

///|
pub struct TvOsAudioOutputDriver {
  priv inner : @WebAudioApple.AppleAudioDriver
}

///|
pub fn TvOsAudioOutputDriver::new(
  headless~ : Bool = false,
) -> TvOsAudioOutputDriver {
  {
    inner: @WebAudioApple.AppleAudioDriver::new(
      offline=headless,
      allow_offline_fallback=headless,
    ),
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for TvOsAudioOutputDriver with fn is_supported(
  self,
) {
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for TvOsAudioOutputDriver with fn backend_name(
  _self,
) {
  "audiotoolbox-tvos"
}

///|
pub impl @caps_audio.AudioOutputDriver for TvOsAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let fpb = if frames_per_buffer > 0 { frames_per_buffer } else { 256 }
  @WebAudio.AudioOutputDriver::open_stream(
    self.inner,
    sample_rate,
    channels,
    fpb,
  )
}

///|
pub struct TvOsCryptoDriver {
  _pad : Unit
}

///|
pub fn TvOsCryptoDriver::new() -> TvOsCryptoDriver {
  { _pad: (), }
}

///|
pub impl @caps_crypto.CryptoDriver for TvOsCryptoDriver with fn fill_random(
  _self,
  len,
) {
  match @Security.sec_random_bytes(len) {
    Ok(b) => b
    Err(code) =>
      raise @caps_crypto.CryptoError::OperationError(
        "SecRandomCopyBytes failed with OSStatus \{code}",
      )
  }
}

///|
pub struct TvOsWindowManager {
  _pad : Unit
}

///|
pub fn TvOsWindowManager::new() -> TvOsWindowManager {
  { _pad: (), }
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn list_displays(
  _self,
) {
  let (bw, bh, scale) = (1920.0, 1080.0, 1.0)
  [
    {
      id: "tvos-screen-0",
      name: "Apple TV Display",
      bounds: { x: 0.0, y: 0.0, width: bw, height: bh, },
      work_area: {
        x: 90.0,
        y: 60.0,
        width: (bw - 180.0).max(0.0),
        height: (bh - 120.0).max(0.0),
      },
      scale_factor: scale,
      primary: true,
      rotation_deg: 0,
    },
  ]
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn open_window(
  _self,
  _spec,
) {
  Err("tvOS does not support secondary windows")
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn close_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn set_window_bounds(
  _self,
  _id,
  _x,
  _y,
  _w,
  _h,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn set_window_title(
  _self,
  _id,
  _title,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn show_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn hide_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn focus_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn list_windows(
  _self,
) {
  []
}

///|
pub impl @caps_window.WindowManagerDriver for TvOsWindowManager with fn close_all_secondary(
  _self,
) {
  ()
}
