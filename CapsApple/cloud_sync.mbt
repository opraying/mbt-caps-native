///|
/// Shared Apple-family implementation of `opraying/caps/CloudSync` over
/// `NSUbiquitousKeyValueStore`, `NSFileManager` iCloud Drive ubiquity container,
/// `NSUserActivity` (Handoff), and `SKStoreReviewController`.

///|
pub struct AppleCloudSyncDriver {
  headless : Bool
  runtime_available : Bool
  mem : @caps_cloud_sync.MemoryCloudSyncDriver
  fallback : &@caps_cloud_sync.CloudSyncDriver
  mut current_activity : @Foundation.NSUserActivity?
  mut kv_observer : @Foundation.NSObject?
  ext_change_cbs : Array[(Array[String]) -> Unit]
}

///|
pub fn AppleCloudSyncDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleCloudSyncDriver {
  let mem = @caps_cloud_sync.MemoryCloudSyncDriver::new()
  {
    headless,
    runtime_available,
    mem,
    fallback: mem,
    current_activity: None,
    kv_observer: None,
    ext_change_cbs: [],
  }
}

///|
pub fn AppleCloudSyncDriver::push_incoming_share(
  self : AppleCloudSyncDriver,
  item : @caps_cloud_sync.IncomingSharedItem,
) -> Unit {
  self.mem.push_incoming_share(item)
}

///|
pub fn AppleCloudSyncDriver::notify_continue_handoff(
  self : AppleCloudSyncDriver,
  activity : @caps_cloud_sync.HandoffActivity,
) -> Unit {
  self.mem.simulate_continue_handoff(activity)
}

///|
fn apple_cloud_clean_rel(raw : String) -> Result[String, String] {
  let trimmed = raw.trim().to_owned()
  if trimmed == "" {
    return Err("iCloud Drive document path must not be empty")
  }
  let parts : Array[String] = []
  for seg in trimmed.split("/") {
    let s = seg.to_owned()
    if s == "" || s == "." {
      continue
    }
    if s == ".." {
      return Err("iCloud Drive document path must not contain '..'")
    }
    parts.push(s)
  }
  if parts.is_empty() {
    Err("iCloud Drive document path must not be empty")
  } else {
    Ok(parts.join("/"))
  }
}

///|
fn apple_cloud_docs_root_url() -> @Foundation.NSURL? {
  if !apple_has_app_bundle() {
    return None
  }
  let fm = @Foundation.NSFileManager::default_manager()
  match fm.url_for_ubiquity_container_identifier(None) {
    Some(root) => {
      let docs = root.url_by_appending_path_component("Documents")
      docs
    }
    None => None
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn is_cloud_available(
  self,
) {
  if self.headless {
    return self.fallback.is_cloud_available()
  }
  if !self.runtime_available || !apple_has_app_bundle() {
    return false
  }
  @Foundation.NSFileManager::default_manager().ubiquity_identity_token()
  is Some(_)
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn kv_get(
  self,
  key,
) {
  if self.headless {
    return self.fallback.kv_get(key)
  }
  if !self.runtime_available || !apple_has_app_bundle() {
    return None
  }
  @Foundation.NSUbiquitousKeyValueStore::default_store().string_for_key(key)
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn kv_set(
  self,
  key,
  value,
) {
  if self.headless {
    return self.fallback.kv_set(key, value)
  }
  if !self.runtime_available || !apple_has_app_bundle() {
    return false
  }
  let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
  store.set_string(
    Some(@Foundation.NSString::new_with_string(value)),
    for_key=key,
  )
  let _ = store.synchronize()
  true
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn kv_remove(
  self,
  key,
) {
  if self.headless {
    return self.fallback.kv_remove(key)
  }
  if !self.runtime_available || !apple_has_app_bundle() {
    return false
  }
  let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
  store.remove_object_for_key(key)
  let _ = store.synchronize()
  true
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn kv_keys(
  self,
) {
  if self.headless {
    return self.fallback.kv_keys()
  }
  if !self.runtime_available || !apple_has_app_bundle() {
    return []
  }
  let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
  let dict = store.dictionary_representation().as_nsdictionary()
  let out : Array[String] = []
  for obj in dict.all_keys().iter() {
    match @Foundation.NSString::cast(obj) {
      Some(ns) => out.push(ns.to_string())
      None => ()
    }
  }
  out
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn read_doc(
  self,
  path,
) {
  if self.headless {
    return self.fallback.read_doc(path)
  }
  let rel = match apple_cloud_clean_rel(path) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let docs = match apple_cloud_docs_root_url() {
    Some(u) => u
    None =>
      return Err(
        "iCloud Drive ubiquity container is unavailable (check iCloud entitlement and sign-in)",
      )
  }
  match docs.url_by_appending_path_component(rel) {
    Some(url) =>
      match @Foundation.NSData::data_with_contents_of_url(url) {
        Some(d) => Ok(d.to_bytes())
        None => Err("iCloud Drive document not found: \{rel}")
      }
    None => Err("invalid iCloud Drive document URL: \{rel}")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn write_doc(
  self,
  path,
  data,
) {
  if self.headless {
    return self.fallback.write_doc(path, data)
  }
  let rel = match apple_cloud_clean_rel(path) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let docs = match apple_cloud_docs_root_url() {
    Some(u) => u
    None =>
      return Err(
        "iCloud Drive ubiquity container is unavailable (check iCloud entitlement and sign-in)",
      )
  }
  let url = match docs.url_by_appending_path_component(rel) {
    Some(u) => u
    None => return Err("invalid iCloud Drive document URL: \{rel}")
  }
  let fm = @Foundation.NSFileManager::default_manager()
  match url.url_by_deleting_last_path_component() {
    Some(parent) =>
      fm.create_directory_at_url(parent, with_intermediate_directories=true) catch {
        _ => ()
      }
    None => ()
  }
  if @Foundation.NSData::from_bytes(data).write_to_url_atomically(url, true) {
    Ok(())
  } else {
    Err("failed to write iCloud Drive document: \{rel}")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn delete_doc(
  self,
  path,
) {
  if self.headless {
    return self.fallback.delete_doc(path)
  }
  let rel = match apple_cloud_clean_rel(path) {
    Ok(r) => r
    Err(_) => return false
  }
  let docs = match apple_cloud_docs_root_url() {
    Some(u) => u
    None => return false
  }
  let url = match docs.url_by_appending_path_component(rel) {
    Some(u) => u
    None => return false
  }
  try {
    @Foundation.NSFileManager::default_manager().remove_item_at_url(url)
    true
  } catch {
    _ => false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn list_docs(
  self,
) {
  if self.headless {
    return self.fallback.list_docs()
  }
  let docs = match apple_cloud_docs_root_url() {
    Some(u) => u
    None => return []
  }
  let docs_path = match docs.path() {
    Some(p) => p
    None => return []
  }
  let out : Array[String] = []
  try {
    let entries = @Foundation.NSFileManager::default_manager().subpaths_of_directory_at_path(
      docs_path,
    )
    for item in entries.iter() {
      match @Foundation.NSString::cast(item) {
        Some(ns) => out.push(ns.to_string())
        None => ()
      }
    }
  } catch {
    _ => ()
  }
  out
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn on_external_change(
  self,
  cb,
) {
  if self.headless {
    self.fallback.on_external_change(cb)
    return
  }
  self.ext_change_cbs.push(cb)
  if !self.runtime_available || self.kv_observer is Some(_) {
    return
  }
  let center = @Foundation.NSNotificationCenter::default_center()
  let obs = center.add_observer_for_name(
    Some(
      @Foundation.NSString::of(
        "NSUbiquitousKeyValueStoreDidChangeExternallyNotification",
      ),
    ),
    object=Some(
      @Foundation.NSUbiquitousKeyValueStore::default_store().as_nsobject(),
    ),
    queue=Some(@Foundation.NSOperationQueue::main_queue()),
    using_block=fn(note) {
      let changed : Array[String] = []
      match note.user_info() {
        Some(info) =>
          match
            info.object_for_key(
              @Foundation.NSString::of(
                "NSUbiquitousKeyValueStoreChangedKeysKey",
              ).as_nsobject(),
            ) {
            Some(arr_obj) =>
              match @Foundation.NSArray::cast(arr_obj) {
                Some(arr) =>
                  for item in arr.iter() {
                    match @Foundation.NSString::cast(item) {
                      Some(ns) => changed.push(ns.to_string())
                      None => ()
                    }
                  }
                None => ()
              }
            None => ()
          }
        None => ()
      }
      for listener in self.ext_change_cbs {
        listener(changed)
      }
    },
  )
  self.kv_observer = Some(obs)
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn set_handoff(
  self,
  activity,
) {
  if self.headless {
    return self.fallback.set_handoff(activity)
  }
  if !self.runtime_available {
    return false
  }
  match self.current_activity {
    Some(old) => old.invalidate()
    None => ()
  }
  let ua = @Foundation.NSUserActivity::new_with_activity_type(
    activity.activity_type,
  )
  ua.set_title(Some(@Foundation.NSString::new_with_string(activity.title)))
  match activity.webpage_url {
    Some(raw_url) =>
      match @Foundation.NSURL::url_with_string(raw_url) {
        Some(u) => ua.set_webpage_url(Some(u))
        None => ()
      }
    None => ()
  }
  ua.become_current()
  self.current_activity = Some(ua)
  true
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn clear_handoff(
  self,
) {
  if self.headless {
    self.fallback.clear_handoff()
    return
  }
  if !self.runtime_available {
    return
  }
  match self.current_activity {
    Some(ua) => {
      ua.invalidate()
      self.current_activity = None
    }
    None => ()
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn on_continue_handoff(
  self,
  cb,
) {
  if self.headless {
    self.fallback.on_continue_handoff(cb)
    return
  }
  ignore(cb)
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn request_store_review(
  self,
) {
  if self.headless {
    return self.fallback.request_store_review()
  }
  if !self.runtime_available || !apple_has_app_bundle() {
    return false
  }
  @StoreKit.SKStoreReviewController::request_review()
  true
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn drain_incoming_shares(
  self,
) {
  if self.headless {
    return self.fallback.drain_incoming_shares()
  }
  []
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AppleCloudSyncDriver with fn on_incoming_share(
  self,
  cb,
) {
  if self.headless {
    self.fallback.on_incoming_share(cb)
    return
  }
  ignore(cb)
}
