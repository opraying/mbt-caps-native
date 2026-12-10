///|
/// Windows WebSocket IO & File Open/Save panel methods for `Win32CapBridge`.

///|
fn win_parse_ws_meta(
  meta_json : String,
) -> (Array[String], Array[(String, String)]) {
  if meta_json == "" {
    return ([], [])
  }
  let parsed : Result[Json, _] = Ok(@json.parse(meta_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) => {
      let protos : Array[String] = []
      match m.get("protocols") {
        Some(Array(arr)) =>
          for item in arr {
            match item {
              String(p) if p != "" => protos.push(p)
              _ => ()
            }
          }
        Some(String(p)) if p != "" => protos.push(p)
        _ => ()
      }
      let hdrs : Array[(String, String)] = []
      match m.get("headers") {
        Some(Object(hm)) =>
          hm.each(fn(k, v) {
            match v {
              String(sv) => hdrs.push((k, sv))
              _ => ()
            }
          })
        _ => ()
      }
      (protos, hdrs)
    }
    _ => ([], [])
  }
}

///|
pub fn Win32CapBridge::io_open(
  self : Win32CapBridge,
  kind : String,
  url : String,
  meta : String,
) -> Int32 {
  if kind != "ws" || url == "" {
    return -1
  }
  let (protocols, headers) = win_parse_ws_meta(meta)
  let h = self.io_next.val
  self.io_next.val = h + 1
  self.io_connecting.val += 1
  let do_spawn : Result[@Win32Runtime.OwnedHandle, @Win32Runtime.Win32Failure] = Ok(
    @Win32Runtime.spawn_thread(fn() {
      let ws_res : Result[@Winhttp.WinHttpWebSocket, @Win32Runtime.Win32Failure] = Ok(
        @Winhttp.connect_websocket(url, protocols~, headers~),
      ) catch {
        e => Err(e)
      }
      match ws_res {
        Err(err) => {
          let msg = err.to_string()
          @Win32Runtime.dispatch_main(fn() {
            self.io_connecting.val = (self.io_connecting.val - 1).max(0)
            self.io_events.push(
              "{\"t\":\"error\",\"h\":\{h},\"message\":" +
              @caps_bundle.encode_json_string(msg) +
              "}",
            )
            (self.wake)()
          })
        }
        Ok(ws) => {
          @Win32Runtime.dispatch_main(fn() {
            self.io_connecting.val = (self.io_connecting.val - 1).max(0)
            self.io_ws.set(h, ws)
            self.io_events.push("{\"t\":\"open\",\"h\":\{h}}")
            (self.wake)()
          })
          while ws.is_open() {
            let msg_res : Result[
              @Winhttp.WsMessage?,
              @Win32Runtime.Win32Failure,
            ] = Ok(ws.receive()) catch { e => Err(e) }
            match msg_res {
              Ok(Some(@Winhttp.WsMessage::Text(txt))) =>
                @Win32Runtime.dispatch_main(fn() {
                  self.io_events.push(
                    "{\"t\":\"message\",\"h\":\{h},\"data\":" +
                    @caps_bundle.encode_json_string(txt) +
                    "}",
                  )
                  (self.wake)()
                })
              Ok(Some(@Winhttp.WsMessage::Binary(b))) =>
                @Win32Runtime.dispatch_main(fn() {
                  let bid = self.io_next_blob.val
                  self.io_next_blob.val = bid + 1
                  self.io_blobs.set(bid, b)
                  self.io_events.push(
                    "{\"t\":\"message\",\"h\":\{h},\"x\":\{bid}}",
                  )
                  (self.wake)()
                })
              Ok(None) => {
                let code = ws.close_status().unwrap_or(1000)
                @Win32Runtime.dispatch_main(fn() {
                  ignore(self.io_ws.remove(h))
                  self.io_events.push(
                    "{\"t\":\"close\",\"h\":\{h},\"code\":\{code},\"reason\":\"\",\"clean\":true}",
                  )
                  (self.wake)()
                })
                break
              }
              Err(err) => {
                if ws.is_open() {
                  let msg = err.to_string()
                  @Win32Runtime.dispatch_main(fn() {
                    ignore(self.io_ws.remove(h))
                    self.io_events.push(
                      "{\"t\":\"close\",\"h\":\{h},\"code\":1006,\"reason\":" +
                      @caps_bundle.encode_json_string(msg) +
                      ",\"clean\":false}",
                    )
                    (self.wake)()
                  })
                }
                break
              }
            }
          }
        }
      }
      0U
    }),
  ) catch {
    e => Err(e)
  }
  match do_spawn {
    Ok(handle) => ignore(handle.close())
    Err(err) => {
      self.io_connecting.val = (self.io_connecting.val - 1).max(0)
      self.io_events.push(
        "{\"t\":\"error\",\"h\":\{h},\"message\":" +
        @caps_bundle.encode_json_string(err.to_string()) +
        "}",
      )
      (self.wake)()
    }
  }
  h
}

///|
pub fn Win32CapBridge::io_send_text(
  self : Win32CapBridge,
  handle : Int32,
  text : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(ws) => ws.send_text(text) catch { _ => () }
    None => ()
  }
}

///|
pub fn Win32CapBridge::io_send_bytes(
  self : Win32CapBridge,
  handle : Int32,
  data : Bytes,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(ws) => ws.send_bytes(data) catch { _ => () }
    None => ()
  }
}

///|
pub fn Win32CapBridge::io_close(
  self : Win32CapBridge,
  handle : Int32,
  code : Int32,
  reason : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(ws) => {
      ignore(self.io_ws.remove(handle))
      ws.close(code~, reason~) catch {
        _ => ()
      }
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
pub fn Win32CapBridge::io_poll(self : Win32CapBridge) -> String? {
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
pub fn Win32CapBridge::io_consume(
  self : Win32CapBridge,
  receipt : Int32,
) -> Unit {
  ignore(self.io_receipts.remove(receipt))
}

///|
pub fn Win32CapBridge::io_bytes(self : Win32CapBridge, x : Int32) -> Bytes? {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}

///|
pub fn Win32CapBridge::file_panel_open(
  self : Win32CapBridge,
  mode_json : String,
) -> String {
  self.files_paths.clear()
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
  let hwnd = (self.hwnd_fn)()
  @Win32Runtime.dispatch_main(fn() {
    try {
      @Combaseapi.co_init_sta() catch {
        _ => ()
      }
      let dlg = @Shobjidl_core.file_open_dialog_new()
      defer ignore(dlg.release())
      match title_opt {
        Some(t) => dlg.put_title(t)
        None => ()
      }
      match dlg.result_path(hwnd_owner=hwnd) {
        Some(p) => {
          self.files_paths.push(p)
          self.files_status.val = "ready"
          self.files_done_queue.push("ready")
        }
        None => {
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
  self.files_status.val = "pending"
  "{\"opened\":true}"
}

///|
pub fn Win32CapBridge::file_panel_save(
  self : Win32CapBridge,
  mode_json : String,
) -> String {
  self.files_paths.clear()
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
  let hwnd = (self.hwnd_fn)()
  @Win32Runtime.dispatch_main(fn() {
    try {
      @Combaseapi.co_init_sta() catch {
        _ => ()
      }
      let dlg = @Shobjidl_core.file_save_dialog_new()
      defer ignore(dlg.release())
      match title_opt {
        Some(t) => dlg.put_title(t)
        None => ()
      }
      match name_opt {
        Some(n) => dlg.put_file_name(n)
        None => ()
      }
      match dlg.result_path(hwnd_owner=hwnd) {
        Some(p) => {
          self.files_paths.push(p)
          self.files_status.val = "ready"
          self.files_done_queue.push("ready")
        }
        None => {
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
  self.files_status.val = "pending"
  "{\"opened\":true}"
}

///|
pub fn Win32CapBridge::file_panel_info(self : Win32CapBridge) -> String {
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
    let (is_dir, size_bytes) = match win_fs_stat(p) {
      Some((d, sz, _)) => (d, sz)
      None => (false, 0L)
    }
    sb.write_string("{\"name\":")
    sb.write_string(@caps_bundle.encode_json_string(win_file_name(p)))
    sb.write_string(",\"path\":")
    sb.write_string(@caps_bundle.encode_json_string(p))
    sb.write_string(
      ",\"size\":\{size_bytes},\"directory\":\{is_dir},\"downloading\":false}",
    )
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
pub fn Win32CapBridge::file_panel_read_bytes(
  self : Win32CapBridge,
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
  let bytes = match win_fs_read_all(self.files_paths[index]) {
    Ok(b) => b
    Err(_) => return b""
  }
  if offset >= bytes.length() {
    b""
  } else {
    let end = (offset + length).min(bytes.length())
    bytes[offset:end].to_owned()
  }
}

///|
pub fn Win32CapBridge::file_panel_write(
  self : Win32CapBridge,
  index : Int32,
  offset : Int32,
  src : Bytes,
) -> Int32 {
  if index < 0 || index >= self.files_paths.length() || offset < 0 {
    return -1
  }
  let p = self.files_paths[index]
  let out_bytes = if offset == 0 {
    src
  } else {
    let existing = match win_fs_read_all(p) {
      Ok(b) => b
      Err(_) => b""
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
  match win_fs_write_all(p, out_bytes) {
    Ok(_) => src.length()
    Err(_) => -1
  }
}

///|
pub fn Win32CapBridge::file_panel_poll_done(self : Win32CapBridge) -> String? {
  if self.files_done_queue.length() == 0 {
    None
  } else {
    Some(self.files_done_queue.remove(0))
  }
}
