///|
/// Persistent browser SQLite (`@caps_db.SqliteDriver`) and jailed FS
/// (`@caps_fs.FsBackend`) adapters backed by `WebIndexedDbStore` (IndexedDB
/// primary, with `localStorage` fallback when IndexedDB is unavailable).
/// In non-headless mode, persistent opens/writes fail honestly if neither
/// IndexedDB nor `localStorage` is available.

///|
extern "js" fn js_web_has_usable_local_storage() -> Bool =
  #| () => {
  #|   try {
  #|     const ls = globalThis.localStorage;
  #|     return (
  #|       typeof ls === "object" &&
  #|       ls !== null &&
  #|       typeof ls.getItem === "function" &&
  #|       typeof ls.setItem === "function" &&
  #|       typeof ls.removeItem === "function"
  #|     );
  #|   } catch (_) {
  #|     return false;
  #|   }
  #| }

///|
/// Return `true` only when `globalThis.localStorage` is a usable Web Storage
/// object with `getItem`, `setItem`, and `removeItem` methods (avoiding Node v25+
/// false positives where `sessionStorage` exists or `localStorage` is disabled).
pub fn web_has_local_storage() -> Bool {
  js_web_has_usable_local_storage()
}

///|
fn web_store_has_local_storage() -> Bool {
  web_has_local_storage()
}

///|
pub fn WebIndexedDbStore::has_persistent_backing(
  self : WebIndexedDbStore,
) -> Bool {
  self.idb is Some(_) || web_store_has_local_storage()
}

///|
fn WebIndexedDbStore::ls_db_key(
  self : WebIndexedDbStore,
  name : String,
) -> String {
  "app:idb_fb:\{self.app_id}:db:\{name}"
}

///|
fn WebIndexedDbStore::ls_fs_key(
  self : WebIndexedDbStore,
  path : String,
) -> String {
  "app:idb_fb:\{self.app_id}:fs:\{path}"
}

///|
fn WebIndexedDbStore::ls_fs_index_key(self : WebIndexedDbStore) -> String {
  "app:idb_fb:\{self.app_id}:fs_index"
}

///|
fn WebIndexedDbStore::hydrate_local_storage_fallback(
  self : WebIndexedDbStore,
) -> Unit {
  if !web_store_has_local_storage() {
    return
  }
  match @Storage.safe_storage_get(self.ls_fs_index_key()) {
    Some(raw) =>
      for entry in raw.split("\n") {
        let rel = entry.to_owned()
        if rel == "" || self.fs_files.contains(rel) {
          continue
        }
        match @Storage.safe_storage_get(self.ls_fs_key(rel)) {
          Some(b64) => {
            self.fs_ensure_parents(rel)
            self.fs_files.set(rel, web_b64_decode(b64))
          }
          None => ()
        }
      }
    None => ()
  }
}

///|
fn WebIndexedDbStore::save_local_storage_fs_index(
  self : WebIndexedDbStore,
) -> Unit {
  if !web_store_has_local_storage() {
    return
  }
  let keys : Array[String] = []
  self.fs_files.each(fn(k, _v) { keys.push(k) })
  @Storage.safe_storage_set(self.ls_fs_index_key(), keys.join("\n"))
}

///|
fn WebIndexedDbStore::persist_sqlite_snapshot(
  self : WebIndexedDbStore,
  name : String,
  snap : String,
) -> Unit {
  self.flush_sqlite(name, snap)
  if self.idb is None && web_store_has_local_storage() {
    @Storage.safe_storage_set(self.ls_db_key(name), snap)
  }
}

///|
fn WebIndexedDbStore::persist_fs_put(
  self : WebIndexedDbStore,
  rel : String,
  data : Bytes,
) -> Unit {
  self.flush_fs_put(rel, "file", data)
  if self.idb is None && web_store_has_local_storage() {
    @Storage.safe_storage_set(self.ls_fs_key(rel), web_b64_encode(data))
    self.save_local_storage_fs_index()
  }
}

///|
fn WebIndexedDbStore::persist_fs_del(
  self : WebIndexedDbStore,
  rel : String,
) -> Unit {
  self.flush_fs_del(rel)
  if self.idb is None && web_store_has_local_storage() {
    @Storage.safe_storage_remove(self.ls_fs_key(rel))
    self.save_local_storage_fs_index()
  }
}

///|
fn web_clean_rel(raw : String) -> String {
  match web_normalize_rel(raw) {
    Ok(s) => s
    Err(_) => ""
  }
}

///|
/// Write a raw byte file into `WebIndexedDbStore` (e.g. from file picker or drop).
pub fn WebIndexedDbStore::put_bytes(
  self : WebIndexedDbStore,
  rel : String,
  data : Bytes,
) -> String {
  let clean = web_clean_rel(rel)
  if clean == "" {
    return ""
  }
  self.fs_ensure_parents(clean)
  self.fs_files.set(clean, data)
  self.persist_fs_put(clean, data)
  "/" + clean
}

///|
pub struct WebPersistentSqliteDriver {
  priv store : WebIndexedDbStore
  priv headless : Bool
}

///|
pub fn WebIndexedDbStore::sqlite_driver(
  self : WebIndexedDbStore,
  headless~ : Bool = false,
) -> WebPersistentSqliteDriver {
  { store: self, headless, }
}

///|
pub impl @caps_db.SqliteDriver for WebPersistentSqliteDriver with fn driver_name(
  self,
) {
  if self.store.idb is Some(_) {
    "web-indexeddb"
  } else if web_store_has_local_storage() {
    "web-localstorage"
  } else if self.headless {
    "web-headless-memory"
  } else {
    "web-unavailable"
  }
}

///|
pub impl @caps_db.SqliteDriver for WebPersistentSqliteDriver with fn open(
  self,
  path,
  options~,
) {
  let is_mem = path == ":memory:" || path == ""
  if !is_mem && !self.headless && !self.store.has_persistent_backing() {
    raise @caps_db.DbError::OpenFailed(
      "caps-web: persistent browser storage (IndexedDB/localStorage) is unavailable",
    )
  }
  if !is_mem &&
    !self.store.sqlite_snapshots.contains(path) &&
    web_store_has_local_storage() {
    match @Storage.safe_storage_get(self.store.ls_db_key(path)) {
      Some(snap) => self.store.sqlite_snapshots.set(path, snap)
      None => ()
    }
  }
  let on_mut : ((String, String) -> Unit)? = if is_mem {
    None
  } else {
    Some(fn(name, snap) { self.store.persist_sqlite_snapshot(name, snap) })
  }
  let inner = @caps_db.WebOpfsMockDriver::new(
    self.store.app_id,
    on_mutate=on_mut,
    initial_snapshots=self.store.sqlite_snapshots,
  )
  inner.open(path, options~)
}

///|
fn web_scope_rel(root_dir : String, rel : String) -> String {
  let r = web_clean_rel(root_dir)
  let p = web_clean_rel(rel)
  if r == "" {
    p
  } else if p == "" {
    r
  } else {
    r + "/" + p
  }
}

///|
/// Build a `@caps_fs.FsBackend` backed by `WebIndexedDbStore` with write-through
/// persistence to IndexedDB (or `localStorage` fallback). In non-headless mode,
/// non-`:memory:` operations raise `SandboxError::IoFailed` if no persistent
/// browser storage exists.
pub fn WebIndexedDbStore::sandbox_backend(
  self : WebIndexedDbStore,
  root_dir : String,
  headless~ : Bool = false,
) -> @caps_fs.FsBackend {
  if root_dir == ":memory:" {
    return @caps_fs.mem_fs_backend()
  }
  self.hydrate_local_storage_fallback()
  let require_backing = fn() -> Unit raise @caps_fs.SandboxError {
    if !headless && !self.has_persistent_backing() {
      raise @caps_fs.SandboxError::IoFailed(
        "caps-web: persistent browser storage (IndexedDB/localStorage) is unavailable",
      )
    }
  }
  {
    read_bytes: rel => {
      require_backing()
      let key = web_scope_rel(root_dir, rel)
      match self.fs_files.get(key) {
        Some(b) => b
        None => raise @caps_fs.SandboxError::NotFound(rel)
      }
    },
    write_bytes: (rel, data) => {
      require_backing()
      let key = web_scope_rel(root_dir, rel)
      if key == "" {
        raise @caps_fs.SandboxError::IoFailed("empty sandbox file path")
      }
      self.fs_ensure_parents(key)
      self.fs_files.set(key, data)
      self.persist_fs_put(key, data)
    },
    remove_file: rel => {
      require_backing()
      let key = web_scope_rel(root_dir, rel)
      if !self.fs_files.contains(key) {
        raise @caps_fs.SandboxError::NotFound(rel)
      }
      self.fs_files.remove(key)
      self.persist_fs_del(key)
    },
    list_dir: dir => {
      require_backing()
      let prefix_base = web_scope_rel(root_dir, dir)
      let prefix = if prefix_base == "" { "" } else { prefix_base + "/" }
      let seen : Map[String, Bool] = Map([])
      let out : Array[String] = []
      self.fs_files.each(fn(k, _v) {
        if prefix == "" || k.has_prefix(prefix) {
          let rest = if prefix == "" {
            k
          } else {
            k[prefix.length():].to_owned()
          }
          if rest != "" {
            let head = match rest.find("/") {
              Some(idx) => rest[:idx].to_owned()
              None => rest
            }
            if head != "" && !seen.contains(head) {
              seen.set(head, true)
              out.push(head)
            }
          }
        }
      })
      out
    },
    exists: fn(rel) {
      if !headless && !self.has_persistent_backing() {
        return false
      }
      let key = web_scope_rel(root_dir, rel)
      self.fs_files.contains(key) || self.fs_dirs.contains(key)
    },
    total_bytes: fn() {
      let base = web_clean_rel(root_dir)
      let prefix = if base == "" { "" } else { base + "/" }
      let mut total = 0L
      self.fs_files.each(fn(k, v) {
        if prefix == "" || k == base || k.has_prefix(prefix) {
          total += v.length().to_int64()
        }
      })
      total
    },
    stat_bytes: fn(rel) {
      let key = web_scope_rel(root_dir, rel)
      match self.fs_files.get(key) {
        Some(b) => b.length().to_int64()
        None => 0L
      }
    },
  }
}
