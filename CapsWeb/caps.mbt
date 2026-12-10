///|
/// Web platform product paths / capability id (`caps-web`).
/// - `data_dir` is origin-scoped (`opfs://<app_id>`), never Application Support
/// - `bound`: fs, net, clipboard, origin, device, sys, db
/// - `unsupported`: tcp, proc
#derive(Debug, Eq)
pub(all) struct WebProductPaths {
  id : String
  app_id : String
  data_dir : String
  bound : Array[String]
  unsupported : Array[String]
}

///|
pub impl Show for WebProductPaths with fn output(self, logger) {
  logger.write_string(self.summary())
}

///|
/// Keep `[A-Za-z0-9._-]`; replace other characters with `-`. Empty or dot-only
/// inputs fall back to `"app-web"`.
pub fn sanitize_web_app_id(raw : String) -> String {
  let out = StringBuilder()
  for c in raw {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '.' ||
      c == '_' ||
      c == '-' {
      out.write_char(c)
    } else {
      out.write_char('-')
    }
  }
  let id = out.to_string()
  let mut only_dots = true
  for c in id {
    if c != '.' {
      only_dots = false
    }
  }
  if id == "" || only_dots {
    "app-web"
  } else {
    id
  }
}

///|
/// Construct the `caps-web` profile for `DomHostShell` / `WebHostShell`.
/// Defaults `data_dir` to `"opfs://<sanitized app_id>"`.
pub fn WebProductPaths::web(
  app_id~ : String = "app-web",
  origin_root~ : String = "opfs://",
) -> WebProductPaths {
  let clean_id = sanitize_web_app_id(app_id)
  let root = if origin_root == "" ||
    origin_root.contains("Library/Application Support") {
    "opfs://"
  } else if origin_root.has_suffix("/") {
    origin_root
  } else {
    origin_root + "/"
  }
  {
    id: "caps-web",
    app_id: clean_id,
    data_dir: root + clean_id,
    bound: ["fs", "net", "clipboard", "origin", "device", "sys", "db"],
    unsupported: ["tcp", "proc"],
  }
}

///|
/// Returns `true` if `data_dir` points at macOS `Library/Application Support`.
/// For `WebProductPaths::web`, this is always `false`.
pub fn WebProductPaths::uses_macos_application_support(
  self : WebProductPaths,
) -> Bool {
  self.data_dir.contains("Library/Application Support")
}

///|
pub fn WebProductPaths::summary(self : WebProductPaths) -> String {
  let bound = self.bound.join(",")
  let unsupported = self.unsupported.join(",")
  "id=\{self.id} app=\{self.app_id} dir=\{self.data_dir} bound=\{bound} unsupported=\{unsupported}"
}

///|
/// Canned HTTP response for `WebCapBridge` deterministic `net` tests alongside
/// live `@Fetch` transport when running in browser/WinterTC hosts.
#derive(Debug, Eq)
pub(all) struct WebNetResponse {
  status : Int32
  body : String
  content_type : String
}

///|
pub impl Show for WebNetResponse with fn output(self, logger) {
  logger.write_string(
    "WebNetResponse(status=\{self.status}, content_type=\{self.content_type})",
  )
}

///|
/// Capability bridge for `WebHostShell` and `DomHostShell` (`--target js`):
/// - `origin`: `@Storage.safe_storage_{get,set,remove}` (localStorage with
/// in-memory fallback inside ADR-5 sandboxed `about:blank` iframes)
/// - `fs`: synchronous cache + sandbox validation mirrored asynchronously to
/// OPFS (`@StorageManager`) when `navigator.storage.getDirectory()` exists
/// - `net`: deterministic stub table + live `@Fetch` HTTP(S), `@EventSource`,
/// and `@WebSocket` clients
/// - `clipboard`: `@BrowserSystem.clipboard_{read,write}_text` + local mirror
/// - `sys` / `device`: origin-scoped `caps-web` facts
pub struct WebCapBridge {
  paths : WebProductPaths
  fs_files : Map[String, Bytes]
  mut fs_last_error : String
  net_stubs : Map[String, WebNetResponse]
  net_completed : Array[(Int32, Int32, String, String, String)]
  net_buffers : Map[Int32, String]
  mut net_next_handle : Int32
  mut net_last_error : String
  mut clipboard_text : String
  mut host_clipboard_hooked : Bool
  origin_store : Map[String, String]
}

///|
pub fn WebCapBridge::new(
  paths~ : WebProductPaths = WebProductPaths::web(),
) -> WebCapBridge {
  {
    paths,
    fs_files: {},
    fs_last_error: "",
    net_stubs: {},
    net_completed: [],
    net_buffers: {},
    net_next_handle: 1,
    net_last_error: "",
    clipboard_text: "",
    host_clipboard_hooked: false,
    origin_store: {},
  }
}

///|
pub fn WebCapBridge::product_paths(self : WebCapBridge) -> WebProductPaths {
  self.paths
}

///|
/// Whether `localStorage` is exposed and usable on this host.
pub fn WebCapBridge::storage_available() -> Bool {
  web_has_local_storage()
}

///|
/// Whether OPFS (`navigator.storage`) is exposed on this host.
pub fn WebCapBridge::opfs_available() -> Bool {
  @StorageManager.is_available()
}

///|
/// Whether browser/WinterTC `fetch` is exposed on this host.
pub fn WebCapBridge::fetch_available() -> Bool {
  @JsRuntime.js_typeof(@JsRuntime.global_this()["fetch"]) == "function"
}

///|
fn WebCapBridge::opfs_relative_segments(
  self : WebCapBridge,
  raw : String,
) -> Result[Array[String], String] {
  if raw == "" {
    self.fs_last_error = "empty path"
    return Err(self.fs_last_error)
  }
  if raw.contains("Library/Application Support") {
    self.fs_last_error = "caps-web: macOS Application Support path rejected in OPFS sandbox"
    return Err(self.fs_last_error)
  }
  let parts : Array[String] = []
  for seg_view in raw.split("/") {
    let seg = seg_view.to_owned()
    if seg == "" || seg == "." {
      continue
    }
    if seg == ".." {
      self.fs_last_error = "caps-web: path traversal outside OPFS sandbox"
      return Err(self.fs_last_error)
    }
    parts.push(seg)
  }
  if parts.length() == 0 {
    self.fs_last_error = "empty path"
    return Err(self.fs_last_error)
  }
  Ok(parts)
}

///|
fn WebCapBridge::resolve_opfs_path(
  self : WebCapBridge,
  raw : String,
) -> Result[String, String] {
  match self.opfs_relative_segments(raw) {
    Err(e) => Err(e)
    Ok(parts) => Ok(self.paths.data_dir + "/fs/" + parts.join("/"))
  }
}

///|
async fn opfs_walk_dir(
  root : @StorageManager.FileSystemDirectoryHandle,
  app_id : String,
  segments : Array[String],
  create : Bool,
) -> (@StorageManager.FileSystemDirectoryHandle, String) raise @JsRuntime.JsError {
  let mut dir = root.get_directory_handle("app", create~)
  dir = dir.get_directory_handle(app_id, create~)
  let last = segments.length() - 1
  for i in 0..<last {
    dir = dir.get_directory_handle(segments[i], create~)
  }
  (dir, segments[last])
}

///|
/// Persist `bytes` to OPFS (`@StorageManager.get_directory()`) under
/// the app's OPFS directory (`<app_id>/<path>`).
pub async fn WebCapBridge::opfs_write_bytes(
  self : WebCapBridge,
  path : String,
  bytes : Bytes,
) -> Result[Unit, String] {
  if !@StorageManager.is_available() {
    return Err("caps-web: OPFS unavailable")
  }
  let parts = match self.opfs_relative_segments(path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  try {
    let root = @StorageManager.get_directory()
    let (dir, name) = opfs_walk_dir(root, self.paths.app_id, parts, true)
    let file = dir.get_file_handle(name, create=true)
    let writable = file.create_writable()
    writable.write_bytes(bytes)
    writable.close()
    Ok(())
  } catch {
    e => Err(e.to_string())
  }
}

///|
/// Read `bytes` from OPFS (`@StorageManager.get_directory()`) under
/// the app's OPFS directory (`<app_id>/<path>`).
pub async fn WebCapBridge::opfs_read_bytes(
  self : WebCapBridge,
  path : String,
) -> Result[Bytes, String] {
  if !@StorageManager.is_available() {
    return Err("caps-web: OPFS unavailable")
  }
  let parts = match self.opfs_relative_segments(path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  try {
    let root = @StorageManager.get_directory()
    let (dir, name) = opfs_walk_dir(root, self.paths.app_id, parts, false)
    let file_handle = dir.get_file_handle(name, create=false)
    let file = file_handle.get_file()
    Ok(file.bytes())
  } catch {
    e => Err(e.to_string())
  }
}

///|
/// Remove a file entry from OPFS under the app's OPFS directory (`<app_id>/<path>`).
pub async fn WebCapBridge::opfs_remove(
  self : WebCapBridge,
  path : String,
) -> Result[Unit, String] {
  if !@StorageManager.is_available() {
    return Err("caps-web: OPFS unavailable")
  }
  let parts = match self.opfs_relative_segments(path) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  try {
    let root = @StorageManager.get_directory()
    let (dir, name) = opfs_walk_dir(root, self.paths.app_id, parts, false)
    dir.remove_entry(name)
    Ok(())
  } catch {
    e => Err(e.to_string())
  }
}

///|
pub fn WebCapBridge::fs_write_bytes(
  self : WebCapBridge,
  path : String,
  bytes : Bytes,
) -> Result[Unit, String] {
  match self.resolve_opfs_path(path) {
    Err(e) => Err(e)
    Ok(key) => {
      self.fs_files[key] = bytes
      self.fs_last_error = ""
      if @StorageManager.is_available() {
        @JsRuntime.run_async(async fn() {
          ignore(self.opfs_write_bytes(path, bytes))
        })
      }
      Ok(())
    }
  }
}

///|
pub fn WebCapBridge::fs_write_text(
  self : WebCapBridge,
  path : String,
  text : String,
) -> Result[Unit, String] {
  self.fs_write_bytes(path, @utf8.encode(text))
}

///|
pub fn WebCapBridge::fs_read_bytes(
  self : WebCapBridge,
  path : String,
) -> Result[Bytes, String] {
  match self.resolve_opfs_path(path) {
    Err(e) => Err(e)
    Ok(key) =>
      match self.fs_files.get(key) {
        Some(b) => {
          self.fs_last_error = ""
          Ok(b)
        }
        None => {
          self.fs_last_error = "ENOENT: \{path}"
          Err(self.fs_last_error)
        }
      }
  }
}

///|
pub fn WebCapBridge::fs_read_text(
  self : WebCapBridge,
  path : String,
) -> Result[String, String] {
  match self.fs_read_bytes(path) {
    Ok(b) => Ok(@utf8.decode_lossy(b))
    Err(e) => Err(e)
  }
}

///|
pub fn WebCapBridge::fs_stat(
  self : WebCapBridge,
  path : String,
) -> Result[Int32, String] {
  match self.resolve_opfs_path(path) {
    Err(e) => Err(e)
    Ok(key) =>
      match self.fs_files.get(key) {
        Some(b) => {
          self.fs_last_error = ""
          Ok(b.length())
        }
        None => {
          self.fs_last_error = "ENOENT: \{path}"
          Err(self.fs_last_error)
        }
      }
  }
}

///|
pub fn WebCapBridge::fs_remove(self : WebCapBridge, path : String) -> Bool {
  match self.resolve_opfs_path(path) {
    Err(_) => false
    Ok(key) =>
      if self.fs_files.contains(key) {
        self.fs_files.remove(key)
        self.fs_last_error = ""
        if @StorageManager.is_available() {
          @JsRuntime.run_async(async fn() { ignore(self.opfs_remove(path)) })
        }
        true
      } else {
        self.fs_last_error = "ENOENT: \{path}"
        false
      }
  }
}

///|
pub fn WebCapBridge::fs_last_error(self : WebCapBridge) -> String {
  self.fs_last_error
}

///|
pub fn WebCapBridge::net_stub_response(
  self : WebCapBridge,
  url : String,
  status~ : Int32 = 200,
  body~ : String = "",
  content_type~ : String = "text/plain",
) -> Unit {
  self.net_stubs[url] = { status, body, content_type, }
}

///|
/// Execute a typed HTTP request via `@Fetch.fetch` and return
/// `(status, body_bytes, response_headers)`.
pub async fn WebCapBridge::net_fetch_async(
  _self : WebCapBridge,
  url : String,
  method_~ : String = "GET",
  headers~ : Array[(String, String)] = [],
  body? : String,
) -> Result[(Int32, Bytes, Array[(String, String)]), String] {
  if url == "" {
    return Err("caps-web: empty url")
  }
  try {
    let req_headers = @Fetch.Headers::from_pairs(headers)
    let body_init : @Fetch.BodyInit? = match body {
      Some(text) => Some(@Fetch.BodyInit::Text(text))
      None => None
    }
    let resp = @Fetch.fetch(
      url,
      method_~,
      headers=@Fetch.HeadersInit::Headers(req_headers),
      body?=body_init,
    )
    let data = resp.bytes()
    let pairs = resp.headers().to_pairs()
    Ok((resp.status(), data, pairs))
  } catch {
    e => Err(e.to_string())
  }
}

///|
/// Open a browser `EventSource` SSE stream for `url`.
pub fn WebCapBridge::open_event_source(
  _self : WebCapBridge,
  url : String,
  with_credentials~ : Bool = false,
) -> @EventSource.EventSource raise @JsRuntime.JsError {
  @EventSource.EventSource::new(url, with_credentials~)
}

///|
/// Open a browser `WebSocket` connection for `url`.
pub fn WebCapBridge::open_websocket(
  _self : WebCapBridge,
  url : String,
  protocols? : Array[String],
) -> @WebSocket.WebSocket raise @JsRuntime.JsError {
  @WebSocket.WebSocket::new(url, protocols?=protocols.map(fn(p) { p[:] }))
}

///|
/// Start a `net` request against `url`. When a stub response has been
/// registered via `net_stub_response`, queues an immediate `"done"` event for
/// `net_poll_json()`; otherwise dispatches an async `@Fetch.fetch` request
/// when `globalThis.fetch` is available (queuing completion on settle), or
/// queues an immediate `"error"` when `fetch` is unavailable.
pub fn WebCapBridge::net_start(self : WebCapBridge, url : String) -> Int32 {
  if url == "" {
    self.net_last_error = "caps-web: empty url"
    return -1
  }
  let h = self.net_next_handle
  self.net_next_handle = h + 1
  match self.net_stubs.get(url) {
    Some(resp) => {
      self.net_buffers[h] = resp.body
      self.net_completed.push(
        (h, resp.status, resp.body, resp.content_type, ""),
      )
      self.net_last_error = ""
    }
    None =>
      if WebCapBridge::fetch_available() {
        self.net_last_error = ""
        @JsRuntime.run_async(async fn() {
          try {
            let resp = @Fetch.fetch(url)
            let body_text = resp.text()
            let ct = resp.headers().get("content-type").unwrap_or("text/plain")
            self.net_buffers[h] = body_text
            self.net_completed.push((h, resp.status(), body_text, ct, ""))
          } catch {
            e => {
              let msg = e.to_string()
              self.net_last_error = msg
              self.net_completed.push((h, 0, "", "", msg))
            }
          }
        })
      } else {
        let msg = "caps-web: fetch is unavailable on this JS host for \{url}"
        self.net_completed.push((h, 0, "", "", msg))
        self.net_last_error = msg
      }
  }
  h
}

///|
fn json_escape(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
pub fn WebCapBridge::net_poll_json(self : WebCapBridge) -> String {
  if self.net_completed.length() == 0 {
    return "[]"
  }
  let items : Array[String] = []
  for item in self.net_completed {
    let (h, status, _body, content_type, err) = item
    if err == "" {
      let ct = json_escape(content_type)
      items.push(
        "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"headers\":{\"content-type\":\"\{ct}\"}}",
      )
    } else {
      let emsg = json_escape(err)
      items.push(
        "{\"h\":\{h},\"t\":\"error\",\"code\":\"ENETWEB\",\"message\":\"\{emsg}\"}",
      )
    }
  }
  self.net_completed.clear()
  "[" + items.join(",") + "]"
}

///|
pub fn WebCapBridge::net_take_buffer(
  self : WebCapBridge,
  handle : Int32,
) -> String {
  match self.net_buffers.get(handle) {
    Some(body) => {
      self.net_buffers.remove(handle)
      body
    }
    None => ""
  }
}

///|
pub fn WebCapBridge::net_last_error(self : WebCapBridge) -> String {
  self.net_last_error
}

///|
pub fn WebCapBridge::clipboard_read(self : WebCapBridge) -> String {
  self.clipboard_text
}

///|
/// Read the system clipboard asynchronously via `@BrowserSystem` when available,
/// falling back to the cached value.
pub async fn WebCapBridge::clipboard_read_async(self : WebCapBridge) -> String {
  if @BrowserSystem.is_available() {
    try {
      let text = @BrowserSystem.clipboard_read_text()
      self.clipboard_text = text
      return text
    } catch {
      _ => ()
    }
  }
  self.clipboard_text
}

///|
pub fn WebCapBridge::set_host_clipboard_hooked(
  self : WebCapBridge,
  hooked : Bool,
) -> Unit {
  self.host_clipboard_hooked = hooked
}

///|
pub fn WebCapBridge::clipboard_write_local(
  self : WebCapBridge,
  text : String,
) -> Unit {
  self.clipboard_text = text
}

///|
pub fn WebCapBridge::clipboard_write(
  self : WebCapBridge,
  text : String,
) -> Unit {
  self.clipboard_text = text
  if !self.host_clipboard_hooked && @BrowserSystem.is_available() {
    @JsRuntime.run_async(async fn() {
      @BrowserSystem.clipboard_write_text(text) catch {
        _ => ()
      }
    })
  }
}

///|
fn WebCapBridge::origin_storage_key(
  self : WebCapBridge,
  key : String,
) -> String {
  "app:origin:\{self.paths.app_id}:\{key}"
}

///|
pub fn WebCapBridge::origin_get(self : WebCapBridge, key : String) -> String? {
  match self.origin_store.get(key) {
    Some(v) => Some(v)
    None =>
      match @Storage.safe_storage_get(self.origin_storage_key(key)) {
        Some(v) => {
          self.origin_store[key] = v
          Some(v)
        }
        None => None
      }
  }
}

///|
pub fn WebCapBridge::origin_set(
  self : WebCapBridge,
  key : String,
  value : String,
) -> Unit {
  self.origin_store[key] = value
  @Storage.safe_storage_set(self.origin_storage_key(key), value)
}

///|
pub fn WebCapBridge::origin_remove(self : WebCapBridge, key : String) -> Unit {
  self.origin_store.remove(key)
  @Storage.safe_storage_remove(self.origin_storage_key(key))
}

///|
pub fn WebCapBridge::sys_facts_json(self : WebCapBridge) -> String {
  let dir = json_escape(self.paths.data_dir)
  "{\"platform\":\"web\",\"homedir\":\"\{dir}\",\"arch\":\"wasm32/js\"}"
}

///|
pub fn WebCapBridge::device_identity_json(self : WebCapBridge) -> String {
  let app = json_escape(self.paths.app_id)
  "{\"deviceId\":\"web-\{app}\",\"modelIdentifier\":\"web\",\"platform\":\"web\"}"
}

///|
pub fn WebCapBridge::unsupported_error(ns : String) -> String {
  "caps-web: \{ns} is not supported in browser host (use OPFS/fetch/clipboard/origin)"
}

///|
pub fn WebCapBridge::secret_get(self : WebCapBridge, key : String) -> String? {
  @Storage.safe_storage_get("app:sec:\{self.paths.app_id}:\{key}")
}

///|
pub fn WebCapBridge::secret_set(
  self : WebCapBridge,
  key : String,
  value : String,
) -> Bool {
  @Storage.safe_storage_set("app:sec:\{self.paths.app_id}:\{key}", value)
  true
}

///|
pub fn WebCapBridge::secret_delete(self : WebCapBridge, key : String) -> Bool {
  let k = "app:sec:\{self.paths.app_id}:\{key}"
  let had = @Storage.safe_storage_get(k) is Some(_)
  @Storage.safe_storage_remove(k)
  had
}

///|
pub fn WebCapBridge::net_start_meta(
  self : WebCapBridge,
  meta_or_url : String,
  body : Bytes,
) -> Int32 {
  if !meta_or_url.has_prefix("{") {
    return self.net_start(meta_or_url)
  }
  let parsed : @JsRuntime.Any = @JsRuntime.try_sync(fn() {
    @JsRuntime.global_this()
    .get_prop("JSON")
    .call("parse", [@JsRuntime.any(meta_or_url)])
  }) catch {
    _ => return -1
  }
  let url = {
    let u = parsed.get_prop("url")
    if @JsRuntime.js_typeof(u) == "string" {
      u.to_string()
    } else {
      ""
    }
  }
  if url == "" {
    self.net_last_error = "invalid_request: empty url"
    return -1
  }
  let meth = {
    let m = parsed.get_prop("method")
    if @JsRuntime.js_typeof(m) == "string" {
      let s = m.to_string()
      if s == "" {
        "GET"
      } else {
        s
      }
    } else {
      "GET"
    }
  }
  let hdrs : Array[(String, String)] = []
  let hobj = parsed.get_prop("headers")
  if @JsRuntime.is_object(hobj) {
    let keys = @JsRuntime.global_this().get_prop("Object").call("keys", [hobj])
    let len_v = keys.get_prop("length")
    let n : Int32 = if @JsRuntime.js_typeof(len_v) == "number" {
      len_v.cast()
    } else {
      0
    }
    for i = 0; i < n; i = i + 1 {
      let k = keys.get_index(i).to_string()
      let v = hobj.get_prop(k).to_string()
      hdrs.push((k, v))
    }
  }
  let h = self.net_next_handle
  self.net_next_handle = h + 1
  if !WebCapBridge::fetch_available() {
    let msg = "caps-web: fetch is unavailable for \{url}"
    self.net_last_error = msg
    self.net_completed.push((h, 0, "", "", msg))
    return h
  }
  self.net_last_error = ""
  let body_str : String? = if body.length() > 0 &&
    meth != "GET" &&
    meth != "HEAD" {
    Some(@utf8.decode_lossy(body[:]))
  } else {
    None
  }
  @JsRuntime.run_async(async fn() {
    match
      self.net_fetch_async(url, method_=meth, headers=hdrs, body?=body_str) {
      Ok((status, data, _pairs)) => {
        let body_text = @utf8.decode_lossy(data[:])
        self.net_buffers[h] = body_text
        self.net_completed.push(
          (h, status, body_text, "application/octet-stream", ""),
        )
      }
      Err(msg) => {
        self.net_last_error = msg
        self.net_completed.push((h, 0, "", "", msg))
      }
    }
  })
  h
}

///|
pub fn WebCapBridge::net_poll_v5_json(self : WebCapBridge) -> String {
  if self.net_completed.length() == 0 {
    return "[]"
  }
  let items : Array[String] = []
  for item in self.net_completed {
    let (h, status, body, content_type, err) = item
    if err == "" {
      let ct = json_escape(content_type)
      let blen = @utf8.encode(body).length()
      items.push(
        "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"url\":\"https://web.local/\",\"headers\":{\"content-type\":\"\{ct}\"},\"bytes\":\{blen}}",
      )
    } else {
      let emsg = json_escape(err)
      items.push(
        "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":\"\{emsg}\"}",
      )
    }
  }
  self.net_completed.clear()
  "[" + items.join(",") + "]"
}
