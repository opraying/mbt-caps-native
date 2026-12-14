///|
#derive(Eq, Debug)
pub(all) struct AndWsUrl {
  secure : Bool
  host : String
  port : Int32
  path : String
}

///|
/// Parse a `ws://` or `wss://` URL into `(secure, host, port, path)`.
pub fn and_parse_ws_url(url : String) -> AndWsUrl? {
  let (secure, rest) = if url.has_prefix("wss://") {
    (true, url[6:].to_owned())
  } else if url.has_prefix("ws://") {
    (false, url[5:].to_owned())
  } else {
    return None
  }
  if rest == "" {
    return None
  }
  let (host_port, path) = match rest.find("/") {
    Some(idx) => (rest[:idx].to_owned(), rest[idx:].to_owned())
    None =>
      match rest.find("?") {
        Some(q) => (rest[:q].to_owned(), "/" + rest[q:].to_owned())
        None => (rest, "/")
      }
  }
  if host_port == "" {
    return None
  }
  let def_port = if secure { 443 } else { 80 }
  let (host, port) = if host_port.has_prefix("[") {
    match host_port.find("]") {
      Some(rb) => {
        let h = host_port[1:rb].to_owned()
        let tail = host_port[rb + 1:].to_owned()
        let p = if tail.has_prefix(":") && tail.length() > 1 {
          let mut acc = 0
          for ch in tail[1:] {
            let cp = ch.to_int()
            if cp < 0x30 || cp > 0x39 {
              return None
            }
            acc = acc * 10 + (cp - 0x30)
          }
          acc
        } else {
          def_port
        }
        (h, p)
      }
      None => return None
    }
  } else {
    match host_port.find(":") {
      Some(idx) => {
        let h = host_port[:idx].to_owned()
        let port_str = host_port[idx + 1:].to_owned()
        if port_str == "" {
          return None
        }
        let mut acc = 0
        for ch in port_str {
          let cp = ch.to_int()
          if cp < 0x30 || cp > 0x39 {
            return None
          }
          acc = acc * 10 + (cp - 0x30)
        }
        (h, acc)
      }
      None => (host_port, def_port)
    }
  }
  if host == "" || port <= 0 || port > 65535 {
    return None
  }
  Some({ secure, host, port, path, })
}

///|
/// Encode a masked client->server RFC6455 WebSocket frame.
pub fn and_ws_encode_frame(
  opcode : Int32,
  payload : Bytes,
  mask_key : Bytes,
) -> Bytes {
  let plen = payload.length()
  let hdr_len = if plen < 126 { 2 } else if plen <= 65535 { 4 } else { 10 }
  let out = FixedArray::make(hdr_len + 4 + plen, b'\x00')
  out[0] = (0x80 | (opcode & 0x0F)).to_byte()
  if plen < 126 {
    out[1] = (0x80 | plen).to_byte()
  } else if plen <= 65535 {
    out[1] = (0x80 | 126).to_byte()
    out[2] = ((plen >> 8) & 0xFF).to_byte()
    out[3] = (plen & 0xFF).to_byte()
  } else {
    out[1] = (0x80 | 127).to_byte()
    let l64 = plen.to_int64()
    for i = 0; i < 8; i = i + 1 {
      let shift = (7 - i) * 8
      out[2 + i] = ((l64 >> shift) & 0xFFL).to_int().to_byte()
    }
  }
  let m0 = if mask_key.length() > 0 { mask_key[0] } else { b'\x12' }
  let m1 = if mask_key.length() > 1 { mask_key[1] } else { b'\x34' }
  let m2 = if mask_key.length() > 2 { mask_key[2] } else { b'\x56' }
  let m3 = if mask_key.length() > 3 { mask_key[3] } else { b'\x78' }
  out[hdr_len] = m0
  out[hdr_len + 1] = m1
  out[hdr_len + 2] = m2
  out[hdr_len + 3] = m3
  let masks = [m0, m1, m2, m3]
  let data_off = hdr_len + 4
  for i = 0; i < plen; i = i + 1 {
    out[data_off + i] = (payload[i].to_int() ^ masks[i % 4].to_int()).to_byte()
  }
  Bytes::from_array(out[:])
}

///|
/// Decode one RFC6455 frame from `buf`, returning `(fin, opcode, payload, consumed)`
/// or `None` if `buf` does not yet contain a complete frame.
pub fn and_ws_decode_frame(buf : Bytes) -> (Bool, Int32, Bytes, Int32)? {
  let n = buf.length()
  if n < 2 {
    return None
  }
  let b0 = buf[0].to_int() & 0xFF
  let b1 = buf[1].to_int() & 0xFF
  let fin = (b0 & 0x80) != 0
  let opcode = b0 & 0x0F
  let masked = (b1 & 0x80) != 0
  let len7 = b1 & 0x7F
  let mut off = 2
  let plen : Int32 = if len7 < 126 {
    len7
  } else if len7 == 126 {
    if n < 4 {
      return None
    }
    off = 4
    ((buf[2].to_int() & 0xFF) << 8) | (buf[3].to_int() & 0xFF)
  } else {
    if n < 10 {
      return None
    }
    off = 10
    let mut acc = 0L
    for i = 0; i < 8; i = i + 1 {
      acc = (acc << 8) | (buf[2 + i].to_int() & 0xFF).to_int64()
    }
    if acc < 0L || acc > 67_108_864L {
      return None
    }
    acc.to_int()
  }
  let mask_len = if masked { 4 } else { 0 }
  if n < off + mask_len + plen {
    return None
  }
  let data_off = off + mask_len
  let payload = if masked {
    let arr = FixedArray::make(plen, b'\x00')
    for i = 0; i < plen; i = i + 1 {
      let mk = buf[off + i % 4].to_int() & 0xFF
      arr[i] = ((buf[data_off + i].to_int() & 0xFF) ^ mk).to_byte()
    }
    Bytes::from_array(arr[:])
  } else {
    buf[data_off:data_off + plen].to_owned()
  }
  Some((fin, opcode, payload, data_off + plen))
}

///|
/// Build HTTP/1.1 WebSocket Upgrade request bytes.
pub fn and_ws_build_handshake(
  host : String,
  port : Int32,
  secure : Bool,
  path : String,
  key_b64 : String,
  protocols : Array[String],
  headers : Array[(String, String)],
) -> Bytes {
  let sb = StringBuilder()
  let default_port = if secure { 443 } else { 80 }
  let host_hdr = if port == default_port { host } else { "\{host}:\{port}" }
  sb.write_string("GET \{path} HTTP/1.1\r\n")
  sb.write_string("Host: \{host_hdr}\r\n")
  sb.write_string("Upgrade: websocket\r\n")
  sb.write_string("Connection: Upgrade\r\n")
  sb.write_string("Sec-WebSocket-Key: \{key_b64}\r\n")
  sb.write_string("Sec-WebSocket-Version: 13\r\n")
  if protocols.length() > 0 {
    sb.write_string("Sec-WebSocket-Protocol: ")
    sb.write_string(protocols.join(", "))
    sb.write_string("\r\n")
  }
  for pair in headers {
    sb.write_string("\{pair.0}: \{pair.1}\r\n")
  }
  sb.write_string("\r\n")
  @utf8.encode(sb.to_string())
}

///|
/// Locate end of HTTP headers (`\r\n\r\n`), returning the byte offset after the delimiter.
pub fn and_ws_http_header_end(buf : Bytes) -> Int32? {
  let n = buf.length()
  if n < 4 {
    return None
  }
  for i = 0; i <= n - 4; i = i + 1 {
    if buf[i] == b'\r' &&
      buf[i + 1] == b'\n' &&
      buf[i + 2] == b'\r' &&
      buf[i + 3] == b'\n' {
      return Some(i + 4)
    }
  }
  None
}

///|
fn and_parse_ws_meta(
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
pub fn AndroidCapBridge::io_open(
  self : AndroidCapBridge,
  kind : String,
  url : String,
  meta : String,
) -> Int32 {
  if kind != "ws" || !@JniRuntime.is_android() {
    return -1
  }
  match and_parse_ws_url(url) {
    Some(_) => ()
    None => return -1
  }
  let (protocols, headers) = and_parse_ws_meta(meta)
  let h = self.io_next.val
  self.io_next.val = h + 1
  self.io_connecting.val += 1
  let act_opt = self.activity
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
    let r = @JavaLang.Runnable::implement(fn() {
      try {
        let client = @JavaNet.connect_websocket(
          url,
          protocols=protocols[:],
          headers=headers[:],
        )
        let conn : AndroidWsConn = { client, closed: false, }
        post_ui(fn() {
          self.io_connecting.val = (self.io_connecting.val - 1).max(0)
          self.io_ws.set(h, conn)
          self.io_events.push("{\"t\":\"open\",\"h\":\{h}}")
          (self.wake)()
        })
        while !conn.closed {
          let frame = client.receive()
          match frame {
            @JavaNet.WsFrame::Text(txt) =>
              post_ui(fn() {
                self.io_events.push(
                  "{\"t\":\"message\",\"h\":\{h},\"data\":" +
                  @caps_bundle.encode_json_string(txt) +
                  "}",
                )
                (self.wake)()
              })
            @JavaNet.WsFrame::Binary(full) =>
              post_ui(fn() {
                let bid = self.io_next_blob.val
                self.io_next_blob.val = bid + 1
                self.io_blobs.set(bid, full)
                self.io_events.push(
                  "{\"t\":\"message\",\"h\":\{h},\"x\":\{bid}}",
                )
                (self.wake)()
              })
            @JavaNet.WsFrame::Close(code, reason) => {
              if !conn.closed {
                conn.closed = true
                post_ui(fn() {
                  ignore(self.io_ws.remove(h))
                  self.io_events.push(
                    "{\"t\":\"close\",\"h\":\{h},\"code\":\{code},\"reason\":" +
                    @caps_bundle.encode_json_string(reason) +
                    ",\"clean\":true}",
                  )
                  (self.wake)()
                })
              }
              break
            }
          }
        }
      } catch {
        e => {
          let msg = e.to_string()
          post_ui(fn() {
            self.io_connecting.val = (self.io_connecting.val - 1).max(0)
            match self.io_ws.get(h) {
              Some(c) if !c.closed => {
                c.closed = true
                ignore(self.io_ws.remove(h))
                self.io_events.push(
                  "{\"t\":\"close\",\"h\":\{h},\"code\":1006,\"reason\":" +
                  @caps_bundle.encode_json_string(msg) +
                  ",\"clean\":false}",
                )
              }
              Some(_) => ignore(self.io_ws.remove(h))
              None =>
                self.io_events.push(
                  "{\"t\":\"error\",\"h\":\{h},\"message\":" +
                  @caps_bundle.encode_json_string(msg) +
                  "}",
                )
            }
            (self.wake)()
          })
        }
      }
    })
    @JavaLang.Thread::new_runnable(Some(r)).start()
    h
  } catch {
    e => {
      self.io_connecting.val = (self.io_connecting.val - 1).max(0)
      self.io_events.push(
        "{\"t\":\"error\",\"h\":\{h},\"message\":" +
        @caps_bundle.encode_json_string(e.to_string()) +
        "}",
      )
      (self.wake)()
      h
    }
  }
}

///|
pub fn AndroidCapBridge::io_send_text(
  self : AndroidCapBridge,
  handle : Int32,
  text : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(conn) if !conn.closed => conn.client.send_text(text) catch { _ => () }
    _ => ()
  }
}

///|
pub fn AndroidCapBridge::io_send_bytes(
  self : AndroidCapBridge,
  handle : Int32,
  data : Bytes,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(conn) if !conn.closed =>
      conn.client.send_binary(data) catch {
        _ => ()
      }
    _ => ()
  }
}

///|
pub fn AndroidCapBridge::io_close(
  self : AndroidCapBridge,
  handle : Int32,
  code : Int32,
  reason : String,
) -> Unit {
  match self.io_ws.get(handle) {
    Some(conn) => {
      conn.closed = true
      ignore(self.io_ws.remove(handle))
      conn.client.close(code~, reason~) catch {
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
pub fn AndroidCapBridge::io_poll(self : AndroidCapBridge) -> String? {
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
pub fn AndroidCapBridge::io_consume(
  self : AndroidCapBridge,
  receipt : Int32,
) -> Unit {
  ignore(self.io_receipts.remove(receipt))
}

///|
pub fn AndroidCapBridge::io_bytes(self : AndroidCapBridge, x : Int32) -> Bytes? {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}

///|
/// Host-testable helper: pre-populate a simulated SAF document pick so tests
/// on macOS/Linux can verify the full `file_panel_open` -> `poll_done` ->
/// `info` -> `read_bytes` / `write` lifecycle without an Android JVM.
pub fn AndroidCapBridge::simulate_file_panel_pick(
  self : AndroidCapBridge,
  path~ : String,
  name~ : String,
  data~ : Bytes,
) -> Unit {
  self.file_panel_items.clear()
  self.file_panel_items.push((path, name, data))
  self.file_panel_status = "ok"
  self.file_panel_done = Some("ok")
  self.file_panel_simulated = true
}

///|
pub fn AndroidCapBridge::has_simulated_file_panel(
  self : AndroidCapBridge,
) -> Bool {
  self.file_panel_simulated
}

///|
fn AndroidCapBridge::simulated_file_panel_paths(
  self : AndroidCapBridge,
) -> Array[String]? {
  if self.file_panel_simulated && !self.file_panel_items.is_empty() {
    Some(self.file_panel_items.map(fn(it) { it.0 }))
  } else {
    None
  }
}

///|
fn AndroidCapBridge::find_simulated_item_index(
  self : AndroidCapBridge,
  path : String,
) -> Int? {
  if !self.file_panel_simulated {
    return None
  }
  for i, item in self.file_panel_items {
    if item.0 == path {
      return Some(i)
    }
  }
  None
}

///|
fn parse_file_panel_default_name(meta_json : String) -> String {
  let parsed : Result[Json, _] = Ok(@json.parse(meta_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) =>
      match m.get("defaultName") {
        Some(String(s)) if s.length() > 0 => s
        _ => "untitled.bin"
      }
    _ => "untitled.bin"
  }
}

///|
pub fn AndroidCapBridge::file_panel_open(
  self : AndroidCapBridge,
  _meta_json : String,
) -> String {
  if !@JniRuntime.is_android() {
    return if self.file_panel_simulated { "pending" } else { "unsupported" }
  }
  match self.activity {
    None => "unsupported"
    Some(act) => {
      self.file_panel_items.clear()
      self.file_panel_status = "pending"
      self.file_panel_done = None
      let intent = @AndroidContent.Intent::new_string(
        @AndroidContent.Intent_ACTION_OPEN_DOCUMENT,
      )
      ignore(intent.add_category(@AndroidContent.Intent_CATEGORY_OPENABLE))
      ignore(intent.set_type(Some("*/*")))
      let ctx = act.as_context()
      let sub = act.start_activity_for_result_callback(intent, fn(code, data) {
        self.file_panel_items.clear()
        if code == @AndroidApp.Activity_RESULT_OK {
          match data {
            Some(res) =>
              match res.data() {
                Some(uri) => {
                  let uri_s = uri.to_string()
                  let bytes = @AndroidContent.read_uri_bytes(ctx, uri) catch {
                    _ => b""
                  }
                  self.file_panel_items.push((uri_s, uri_s, bytes))
                  self.file_panel_status = "ok"
                  self.file_panel_done = Some("ok")
                }
                None => {
                  self.file_panel_status = "cancelled"
                  self.file_panel_done = Some("cancelled")
                }
              }
            None => {
              self.file_panel_status = "cancelled"
              self.file_panel_done = Some("cancelled")
            }
          }
        } else {
          self.file_panel_status = "cancelled"
          self.file_panel_done = Some("cancelled")
        }
        (self.wake)()
      })
      match self.file_panel_sub {
        Some(prev) => prev.cancel()
        None => ()
      }
      self.file_panel_sub = Some(sub)
      "pending"
    }
  }
}

///|
pub fn AndroidCapBridge::file_panel_save(
  self : AndroidCapBridge,
  meta_json : String,
) -> String {
  if !@JniRuntime.is_android() {
    return if self.file_panel_simulated { "pending" } else { "unsupported" }
  }
  match self.activity {
    None => "unsupported"
    Some(act) => {
      self.file_panel_items.clear()
      self.file_panel_status = "pending"
      self.file_panel_done = None
      let default_name = parse_file_panel_default_name(meta_json)
      let intent = @AndroidContent.Intent::new_string(
        @AndroidContent.Intent_ACTION_CREATE_DOCUMENT,
      )
      ignore(intent.add_category(@AndroidContent.Intent_CATEGORY_OPENABLE))
      ignore(intent.set_type(Some("*/*")))
      ignore(
        intent.put_extra(@AndroidContent.Intent_EXTRA_TITLE, Some(default_name)),
      )
      let sub = act.start_activity_for_result_callback(intent, fn(code, data) {
        self.file_panel_items.clear()
        if code == @AndroidApp.Activity_RESULT_OK {
          match data {
            Some(res) =>
              match res.data() {
                Some(uri) => {
                  let uri_s = uri.to_string()
                  self.file_panel_items.push((uri_s, default_name, b""))
                  self.file_panel_status = "ok"
                  self.file_panel_done = Some("ok")
                }
                None => {
                  self.file_panel_status = "cancelled"
                  self.file_panel_done = Some("cancelled")
                }
              }
            None => {
              self.file_panel_status = "cancelled"
              self.file_panel_done = Some("cancelled")
            }
          }
        } else {
          self.file_panel_status = "cancelled"
          self.file_panel_done = Some("cancelled")
        }
        (self.wake)()
      })
      match self.file_panel_sub {
        Some(prev) => prev.cancel()
        None => ()
      }
      self.file_panel_sub = Some(sub)
      "pending"
    }
  }
}

///|
pub fn AndroidCapBridge::file_panel_info(self : AndroidCapBridge) -> String {
  let items_json : Array[Json] = []
  for item in self.file_panel_items {
    let (path, name, bytes) = item
    items_json.push(
      Json::object({
        "path": Json::string(path),
        "name": Json::string(name),
        "size": Json::number(bytes.length().to_double()),
      }),
    )
  }
  Json::object({
    "status": Json::string(self.file_panel_status),
    "items": Json::array(items_json),
  }).stringify()
}

///|
pub fn AndroidCapBridge::file_panel_read_bytes(
  self : AndroidCapBridge,
  index : Int32,
  offset : Int32,
  length : Int32,
) -> Bytes {
  if index < 0 || index >= self.file_panel_items.length() || length <= 0 {
    return b""
  }
  let bytes = self.file_panel_items[index].2
  let start = offset.max(0).min(bytes.length())
  let end = (start + length).min(bytes.length())
  if end <= start {
    return b""
  }
  let out : Array[Byte] = Array::make(end - start, b'\x00')
  for i = start; i < end; i = i + 1 {
    out[i - start] = bytes[i]
  }
  Bytes::from_array(out[:])
}

///|
pub fn AndroidCapBridge::file_panel_write(
  self : AndroidCapBridge,
  index : Int32,
  _offset : Int32,
  data : Bytes,
) -> Int32 {
  if index < 0 || index >= self.file_panel_items.length() {
    return -1
  }
  let (path, name, _) = self.file_panel_items[index]
  self.file_panel_items[index] = (path, name, data)
  if @JniRuntime.is_android() {
    match self.activity {
      Some(act) => {
        let uri = @AndroidNet.Uri::parse(path)
        @AndroidContent.write_uri_bytes(act.as_context(), uri, data) catch {
          _ => return -1
        }
      }
      None => return -1
    }
  }
  data.length()
}

///|
pub fn AndroidCapBridge::file_panel_poll_done(
  self : AndroidCapBridge,
) -> String? {
  let done = self.file_panel_done
  self.file_panel_done = None
  done
}
