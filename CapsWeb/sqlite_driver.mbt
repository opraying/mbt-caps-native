///|
/// Pure-MoonBit Web IndexedDB persistence store + full `__host.db` & `__host.fs`
/// host bridge (`supported_targets = "js"`). Zero handwritten JS files.

///|
pub struct WebIndexedDbStore {
  app_id : String
  priv mut idb : @IndexedDB.IDBDatabase?
  sqlite_snapshots : Map[String, String]
  fs_files : Map[String, Bytes]
  fs_dirs : Map[String, Bool]
  fs_staged : Map[String, Array[Bytes]]
  mut fs_last_error : String
  mut fs_next_async_id : Int32
  fs_pending : Array[Bytes]
}

///|
pub fn WebIndexedDbStore::new(app_id : String) -> WebIndexedDbStore {
  {
    app_id,
    idb: None,
    sqlite_snapshots: Map([]),
    fs_files: Map([]),
    fs_dirs: Map([("", true)]),
    fs_staged: Map([]),
    fs_last_error: "",
    fs_next_async_id: 1,
    fs_pending: [],
  }
}

///|
fn web_b64_encode(b : Bytes) -> String {
  let table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  let sb = StringBuilder()
  let n = b.length()
  let mut i = 0
  while i < n {
    let rem = n - i
    let b0 = b[i].to_uint()
    let b1 = if rem > 1 { b[i + 1].to_uint() } else { 0U }
    let b2 = if rem > 2 { b[i + 2].to_uint() } else { 0U }
    let p = (b0 << 16).lor(b1 << 8).lor(b2)
    let c0 = (p >> 18).land(63U).reinterpret_as_int()
    let c1 = (p >> 12).land(63U).reinterpret_as_int()
    let c2 = (p >> 6).land(63U).reinterpret_as_int()
    let c3 = p.land(63U).reinterpret_as_int()
    sb.write_view(table[c0:c0 + 1])
    sb.write_view(table[c1:c1 + 1])
    sb.write_string(if rem > 1 { table[c2:c2 + 1].to_owned() } else { "=" })
    sb.write_string(if rem > 2 { table[c3:c3 + 1].to_owned() } else { "=" })
    i = i + 3
  }
  sb.to_string()
}

///|
fn web_b64_val(ch : Int32) -> Int32 {
  if ch >= 65 && ch <= 90 {
    ch - 65
  } else if ch >= 97 && ch <= 122 {
    26 + ch - 97
  } else if ch >= 48 && ch <= 57 {
    52 + ch - 48
  } else if ch == 43 {
    62
  } else if ch == 47 {
    63
  } else {
    -1
  }
}

///|
fn web_b64_decode(s : String) -> Bytes {
  let out : Array[Byte] = []
  let len = s.length()
  let mut i = 0
  while i + 3 < len {
    let a = web_b64_val(s[i].to_int())
    let b = web_b64_val(s[i + 1].to_int())
    let c = web_b64_val(s[i + 2].to_int())
    let d = web_b64_val(s[i + 3].to_int())
    if a < 0 || b < 0 {
      break
    }
    out.push(((a << 2) | (b >> 4)).land(0xff).to_byte())
    if c >= 0 {
      out.push((((b & 0xf) << 4) | (c >> 2)).land(0xff).to_byte())
    }
    if d >= 0 {
      out.push((((c & 0x3) << 6) | d).land(0xff).to_byte())
    }
    i = i + 4
  }
  Bytes::from_array(out[:])
}

///|
pub async fn WebIndexedDbStore::open_and_hydrate(
  app_id : String,
) -> WebIndexedDbStore {
  let store = WebIndexedDbStore::new(app_id)
  if !@IndexedDB.is_available() {
    return store
  }
  try {
    let db = @IndexedDB.open_async("app-storage:\{app_id}", version=1, on_upgrade=fn(
      d,
      _old_v,
      _new_v,
    ) {
      try {
        let names = d.as_any()["objectStoreNames"]
        let has_sql : Bool = names
          .call("contains", [@JsRuntime.any("sqlite")])
          .cast()
        if !has_sql {
          ignore(d.create_object_store("sqlite", key_path="name"))
        }
        let has_fs : Bool = names
          .call("contains", [@JsRuntime.any("fs")])
          .cast()
        if !has_fs {
          ignore(d.create_object_store("fs", key_path="path"))
        }
      } catch {
        _ => ()
      }
    })
    store.idb = Some(db)
    let tx = db.transaction_many(["sqlite", "fs"], mode="readonly")
    let sql_req : @IndexedDB.IDBRequest = tx.object_store("sqlite").get_all()
    let sql_res = sql_req.wait()
    if @JsRuntime.is_array(sql_res) {
      let n : Int32 = sql_res["length"].cast()
      for i in 0..<n {
        let rec = sql_res.get_index(i)
        let name = rec["name"].to_string()
        let snap = rec["snap"].to_string()
        if name != "" && snap != "" {
          store.sqlite_snapshots.set(name, snap)
        }
      }
    }
    let fs_req : @IndexedDB.IDBRequest = tx.object_store("fs").get_all()
    let fs_res = fs_req.wait()
    if @JsRuntime.is_array(fs_res) {
      let n : Int32 = fs_res["length"].cast()
      for i in 0..<n {
        let rec = fs_res.get_index(i)
        let path = rec["path"].to_string()
        let kind = rec["kind"].to_string()
        if path != "" {
          if kind == "dir" {
            store.fs_dirs.set(path, true)
          } else {
            store.fs_files.set(path, web_b64_decode(rec["data"].to_string()))
          }
        }
      }
    }
    tx.wait_complete() catch {
      _ => ()
    }
  } catch {
    _ => ()
  }
  store
}

///|
pub fn WebIndexedDbStore::flush_sqlite(
  self : WebIndexedDbStore,
  name : String,
  snap : String,
) -> Unit {
  self.sqlite_snapshots.set(name, snap)
  match self.idb {
    Some(db) =>
      @JsRuntime.run_async(async fn() {
        try {
          let tx = db.transaction_many(["sqlite"], mode="readwrite")
          let req = tx
            .object_store("sqlite")
            .put(
              @JsRuntime.from_entries([
                ("name", @JsRuntime.any(name)),
                ("snap", @JsRuntime.any(snap)),
              ]),
            )
          ignore(req.wait())
          tx.wait_complete()
        } catch {
          _ => ()
        }
      })
    None => ()
  }
}

///|
fn WebIndexedDbStore::flush_fs_put(
  self : WebIndexedDbStore,
  path : String,
  kind : String,
  data : Bytes,
) -> Unit {
  match self.idb {
    Some(db) =>
      @JsRuntime.run_async(async fn() {
        try {
          let tx = db.transaction_many(["fs"], mode="readwrite")
          let req = tx
            .object_store("fs")
            .put(
              @JsRuntime.from_entries([
                ("path", @JsRuntime.any(path)),
                ("kind", @JsRuntime.any(kind)),
                ("data", @JsRuntime.any(web_b64_encode(data))),
              ]),
            )
          ignore(req.wait())
          tx.wait_complete()
        } catch {
          _ => ()
        }
      })
    None => ()
  }
}

///|
fn WebIndexedDbStore::flush_fs_del(
  self : WebIndexedDbStore,
  path : String,
) -> Unit {
  match self.idb {
    Some(db) =>
      @JsRuntime.run_async(async fn() {
        try {
          let tx = db.transaction_many(["fs"], mode="readwrite")
          let req = tx.object_store("fs").delete_(path)
          ignore(req.wait())
          tx.wait_complete()
        } catch {
          _ => ()
        }
      })
    None => ()
  }
}

///|
pub fn WebIndexedDbStore::create_db_host(
  self : WebIndexedDbStore,
) -> @caps_db.DbSessionHost {
  let drv = @caps_db.WebOpfsMockDriver::new(
    self.app_id,
    on_mutate=Some(fn(name, snap) { self.flush_sqlite(name, snap) }),
    initial_snapshots=self.sqlite_snapshots,
  )
  @caps_db.DbSessionHost::new(
    drv,
    dir=Some(self.app_id),
    options=@caps_db.OpenOptions::web_opfs(self.app_id),
  )
}

///|
fn web_pack_hlt1(meta_json : String, blobs : Array[Bytes]) -> Bytes {
  let m = @utf8.encode(meta_json)
  let mlen = m.length()
  let mut total = 12 + mlen
  for b in blobs {
    total = total + 4 + b.length()
  }
  let out : Array[Byte] = Array::make(total, b'\x00')
  out[0] = b'H'
  out[1] = b'L'
  out[2] = b'T'
  out[3] = b'1'
  out[4] = mlen.land(0xff).to_byte()
  out[5] = (mlen >> 8).land(0xff).to_byte()
  out[6] = (mlen >> 16).land(0xff).to_byte()
  out[7] = (mlen >> 24).land(0xff).to_byte()
  let bc = blobs.length()
  out[8] = bc.land(0xff).to_byte()
  out[9] = (bc >> 8).land(0xff).to_byte()
  out[10] = (bc >> 16).land(0xff).to_byte()
  out[11] = (bc >> 24).land(0xff).to_byte()
  for i in 0..<mlen {
    out[12 + i] = m[i]
  }
  let mut pos = 12 + mlen
  for b in blobs {
    let n = b.length()
    out[pos] = n.land(0xff).to_byte()
    out[pos + 1] = (n >> 8).land(0xff).to_byte()
    out[pos + 2] = (n >> 16).land(0xff).to_byte()
    out[pos + 3] = (n >> 24).land(0xff).to_byte()
    pos = pos + 4
    for j in 0..<n {
      out[pos + j] = b[j]
    }
    pos = pos + n
  }
  Bytes::from_array(out[:])
}

///|
fn web_normalize_rel(raw : String) -> Result[String, String] {
  if raw == "" || raw == "." || raw == "/" {
    return Ok("")
  }
  if raw.contains("\\") || raw.contains("Library/Application Support") {
    return Err("invalid path")
  }
  let parts : Array[String] = []
  for seg_v in raw.split("/") {
    let seg = seg_v.to_owned()
    if seg == "" || seg == "." {
      continue
    }
    if seg == ".." {
      return Err("invalid path")
    }
    parts.push(seg)
  }
  Ok(parts.join("/"))
}

///|
fn web_fs_parent(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path[:i].to_owned()
    None => ""
  }
}

///|
fn web_json_quote(s : String) -> String {
  Json::string(s).stringify()
}

///|
pub fn WebIndexedDbStore::fs_ensure_parents(
  self : WebIndexedDbStore,
  rel : String,
) -> Unit {
  let p = web_fs_parent(rel)
  if p != "" && !self.fs_dirs.contains(p) {
    self.fs_ensure_parents(p)
    self.fs_dirs.set(p, true)
    self.flush_fs_put(p, "dir", b"")
  }
}

///|
pub fn WebIndexedDbStore::fs_stat_json(
  self : WebIndexedDbStore,
  raw : String,
) -> String {
  let rel = match web_normalize_rel(raw) {
    Ok(r) => r
    Err(e) => return "{\"error\":" + web_json_quote(e) + "}"
  }
  if rel == "" || self.fs_dirs.contains(rel) {
    return "{\"kind\":\"dir\",\"size\":0,\"mtime\":0,\"mode\":16877}"
  }
  match self.fs_files.get(rel) {
    Some(b) =>
      "{\"kind\":\"file\",\"size\":\{b.length()},\"mtime\":0,\"mode\":33188}"
    None => "{\"error\":\"not found\"}"
  }
}

///|
pub fn WebIndexedDbStore::fs_list_json(
  self : WebIndexedDbStore,
  raw : String,
  offset : Int32,
) -> String {
  let rel = match web_normalize_rel(raw) {
    Ok(r) => r
    Err(e) => return "{\"error\":" + web_json_quote(e) + "}"
  }
  if self.fs_files.contains(rel) {
    return "{\"error\":\"not a directory\"}"
  }
  if rel != "" && !self.fs_dirs.contains(rel) {
    return "{\"error\":\"not found\"}"
  }
  let prefix = if rel == "" { "" } else { rel + "/" }
  let seen : Map[String, String] = Map([])
  self.fs_dirs.each((d, _) => {
    if d != "" && d.has_prefix(prefix) {
      let rest = d[prefix.length():].to_owned()
      let name = match rest.find("/") {
        Some(i) => rest[:i].to_owned()
        None => rest
      }
      if name != "" {
        seen.set(name, "dir")
      }
    }
  })
  self.fs_files.each((f, _) => {
    if f.has_prefix(prefix) {
      let rest = f[prefix.length():].to_owned()
      match rest.find("/") {
        Some(i) => seen.set(rest[:i].to_owned(), "dir")
        None => if rest != "" { seen.set(rest, "file") }
      }
    }
  })
  let names : Array[String] = []
  seen.each((k, _) => names.push(k))
  names.sort()
  let start = if offset < 0 { 0 } else { offset }
  let sb = StringBuilder()
  sb.write_string("{\"entries\":[")
  let mut emitted = 0
  for i in start..<names.length() {
    if emitted >= 256 {
      break
    }
    if emitted > 0 {
      sb.write_char(',')
    }
    let nm = names[i]
    let kd = seen.get(nm).unwrap_or("file")
    sb.write_string(
      "{\"name\":" +
      web_json_quote(nm) +
      ",\"kind\":" +
      web_json_quote(kd) +
      "}",
    )
    emitted = emitted + 1
  }
  let eof = start + emitted >= names.length()
  sb.write_string("],\"eof\":\{eof}}")
  sb.to_string()
}

///|
pub fn WebIndexedDbStore::fs_mkdir(
  self : WebIndexedDbStore,
  raw : String,
) -> Int32 {
  let rel = match web_normalize_rel(raw) {
    Ok(r) => r
    Err(e) => {
      self.fs_last_error = e
      return 1
    }
  }
  if rel == "" {
    return 0
  }
  if self.fs_files.contains(rel) {
    self.fs_last_error = "destination exists"
    return 1
  }
  self.fs_ensure_parents(rel)
  self.fs_dirs.set(rel, true)
  self.flush_fs_put(rel, "dir", b"")
  self.fs_last_error = ""
  0
}

///|
pub fn WebIndexedDbStore::fs_write(
  self : WebIndexedDbStore,
  raw : String,
  bytes : Bytes,
  mode : Int32,
) -> Int32 {
  let rel = match web_normalize_rel(raw) {
    Ok(r) if r != "" => r
    _ => {
      self.fs_last_error = "invalid path"
      return 1
    }
  }
  if self.fs_dirs.contains(rel) {
    self.fs_last_error = "is a directory"
    return 1
  }
  if mode == 2 {
    self.fs_staged.set(rel, [bytes])
    self.fs_last_error = ""
    return 0
  }
  if mode == 3 {
    let chunks = self.fs_staged.get(rel).unwrap_or([])
    chunks.push(bytes)
    self.fs_staged.set(rel, chunks)
    self.fs_last_error = ""
    return 0
  }
  if mode == 4 {
    let chunks = self.fs_staged.get(rel).unwrap_or([])
    self.fs_staged.remove(rel)
    let mut total = 0
    for c in chunks {
      total = total + c.length()
    }
    let merged : Array[Byte] = Array::make(total, b'\x00')
    let mut pos = 0
    for c in chunks {
      for j in 0..<c.length() {
        merged[pos + j] = c[j]
      }
      pos = pos + c.length()
    }
    let final_b = Bytes::from_array(merged[:])
    self.fs_ensure_parents(rel)
    self.fs_files.set(rel, final_b)
    self.flush_fs_put(rel, "file", final_b)
    self.fs_last_error = ""
    return 0
  }
  let out_b = if mode == 1 {
    match self.fs_files.get(rel) {
      Some(prev) => prev + bytes
      None => bytes
    }
  } else {
    bytes
  }
  self.fs_ensure_parents(rel)
  self.fs_files.set(rel, out_b)
  self.flush_fs_put(rel, "file", out_b)
  self.fs_last_error = ""
  0
}

///|
pub fn WebIndexedDbStore::fs_read_chunk(
  self : WebIndexedDbStore,
  raw : String,
  offset : Int32,
  max : Int32,
) -> Result[(Bytes, Int32, Bool), String] {
  let rel = match web_normalize_rel(raw) {
    Ok(r) if r != "" => r
    _ => return Err("not found")
  }
  if self.fs_dirs.contains(rel) {
    return Err("is a directory")
  }
  match self.fs_files.get(rel) {
    Some(b) => {
      let total = b.length()
      let start = if offset < 0 {
        0
      } else if offset > total {
        total
      } else {
        offset
      }
      let cap = if max < 0 { 0 } else { max }
      let end = if start + cap > total { total } else { start + cap }
      let slice = b[start:end].to_owned()
      Ok((slice, total, end >= total))
    }
    None => Err("not found")
  }
}

///|
pub fn WebIndexedDbStore::fs_remove(
  self : WebIndexedDbStore,
  raw : String,
  recursive : Bool,
) -> Int32 {
  let rel = match web_normalize_rel(raw) {
    Ok(r) if r != "" => r
    _ => {
      self.fs_last_error = "invalid path"
      return 1
    }
  }
  if self.fs_files.contains(rel) {
    self.fs_files.remove(rel)
    self.flush_fs_del(rel)
    self.fs_last_error = ""
    return 0
  }
  if self.fs_dirs.contains(rel) {
    let prefix = rel + "/"
    let del_f : Array[String] = []
    let del_d : Array[String] = []
    self.fs_files.each((k, _) => if k.has_prefix(prefix) { del_f.push(k) })
    self.fs_dirs.each((k, _) => if k.has_prefix(prefix) { del_d.push(k) })
    if !recursive && (del_f.length() > 0 || del_d.length() > 0) {
      self.fs_last_error = "directory not empty"
      return 1
    }
    for k in del_f {
      self.fs_files.remove(k)
      self.flush_fs_del(k)
    }
    for k in del_d {
      self.fs_dirs.remove(k)
      self.flush_fs_del(k)
    }
    self.fs_dirs.remove(rel)
    self.flush_fs_del(rel)
    self.fs_last_error = ""
    return 0
  }
  self.fs_last_error = "not found"
  1
}

///|
pub fn WebIndexedDbStore::fs_rename(
  self : WebIndexedDbStore,
  src_raw : String,
  dst_raw : String,
) -> Int32 {
  let src = match web_normalize_rel(src_raw) {
    Ok(r) if r != "" => r
    _ => {
      self.fs_last_error = "invalid path"
      return 1
    }
  }
  let dst = match web_normalize_rel(dst_raw) {
    Ok(r) if r != "" => r
    _ => {
      self.fs_last_error = "invalid path"
      return 1
    }
  }
  match self.fs_files.get(src) {
    Some(b) => {
      self.fs_files.remove(src)
      self.flush_fs_del(src)
      self.fs_ensure_parents(dst)
      self.fs_files.set(dst, b)
      self.flush_fs_put(dst, "file", b)
      self.fs_last_error = ""
      0
    }
    None => {
      self.fs_last_error = "not found"
      1
    }
  }
}

///|
pub fn WebIndexedDbStore::fs_usage_json(self : WebIndexedDbStore) -> String {
  let mut used = 0L
  self.fs_files.each((_, b) => used = used + b.length().to_int64())
  "{\"usedBytes\":\{used},\"quotaBytes\":268435456}"
}

///|
pub fn WebIndexedDbStore::fs_next_id(self : WebIndexedDbStore) -> Int32 {
  let id = self.fs_next_async_id
  self.fs_next_async_id = id + 1
  id
}

///|
pub fn WebIndexedDbStore::fs_push_packet(
  self : WebIndexedDbStore,
  meta_json : String,
  blobs : Array[Bytes],
) -> Unit {
  self.fs_pending.push(web_pack_hlt1(meta_json, blobs))
}

///|
pub fn WebIndexedDbStore::fs_poll_packet(self : WebIndexedDbStore) -> Bytes? {
  if self.fs_pending.length() > 0 {
    Some(self.fs_pending.remove(0))
  } else {
    None
  }
}

///|
pub fn WebIndexedDbStore::fs_fail_read_all(self : WebIndexedDbStore) -> Int32 {
  self.fs_last_error = "readAll async unsupported"
  0
}

///|
pub fn WebIndexedDbStore::fs_last_error(self : WebIndexedDbStore) -> String {
  self.fs_last_error
}

///|
extern "js" fn ffi_wrap_vararg(
  f : (FixedArray[@JsRuntime.Any]) -> @JsRuntime.Any,
) -> @JsRuntime.Any =
  #| (f) => (...args) => f(args)

///|
pub fn wrap_js_vararg(
  f : (Array[@JsRuntime.Any]) -> @JsRuntime.Any,
) -> @JsRuntime.Any {
  ffi_wrap_vararg(fn(xs) { f(Array::from_fixed_array(xs)) })
}

///|
pub fn pack_js_blobs(blobs : Array[Bytes]) -> Bytes {
  let mut total = 0
  for b in blobs {
    total = total + 4 + b.length()
  }
  if total == 0 {
    return b""
  }
  let arr : Array[Byte] = Array::make(total, b'\x00')
  let mut o = 0
  for b in blobs {
    let n = b.length()
    arr[o] = n.land(0xff).to_byte()
    arr[o + 1] = (n >> 8).land(0xff).to_byte()
    arr[o + 2] = (n >> 16).land(0xff).to_byte()
    arr[o + 3] = (n >> 24).land(0xff).to_byte()
    o = o + 4
    for j in 0..<n {
      arr[o + j] = b[j]
    }
    o = o + n
  }
  Bytes::from_array(arr[:])
}

///|
pub fn WebIndexedDbStore::fs_read_json(
  self : WebIndexedDbStore,
  path : String,
  offset : Int32,
  max : Int32,
) -> String {
  match self.fs_read_chunk(path, offset, max) {
    Ok((slice, total, eof)) =>
      "{\"data\":{\"$b64\":" +
      web_json_quote(web_b64_encode(slice)) +
      "},\"size\":\{total},\"eof\":\{eof}}"
    Err(e) => "{\"error\":" + web_json_quote(e) + "}"
  }
}
