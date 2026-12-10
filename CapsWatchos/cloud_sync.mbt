///|
/// Platform implementation of `opraying/caps/CloudSync` (WatchOsCloudSyncDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsCloudSyncDriver {
  _unused : Unit
}

///|
pub fn WatchOsCloudSyncDriver::new() -> WatchOsCloudSyncDriver {
  { _unused: (), }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn is_cloud_available(
  _self,
) {
  watchos_has_app_bundle() &&
  @Foundation.NSUbiquitousKeyValueStore::static_class() is Some(_)
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn kv_get(
  self,
  key,
) {
  if !@caps_cloud_sync.CloudSyncDriver::is_cloud_available(self) {
    return None
  }
  let dict = @Foundation.NSUbiquitousKeyValueStore::default_store().dictionary_representation()
  match dict.object_for_key(@Foundation.NSString::of(key)) {
    Some(v) =>
      match @Foundation.NSString::cast(v) {
        Some(s) => Some(s.to_string())
        None => v.description()
      }
    None => None
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn kv_set(
  self,
  key,
  value,
) {
  if !@caps_cloud_sync.CloudSyncDriver::is_cloud_available(self) {
    return false
  }
  let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
  @Objc2Runtime.msg_send_void_id_id(
    store.as_object(),
    @Objc2Runtime.sel_register(b"setString:forKey:"),
    @Foundation.NSString::of(value).as_object(),
    @Foundation.NSString::of(key).as_object(),
  )
  store.synchronize()
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn kv_remove(
  self,
  key,
) {
  if !@caps_cloud_sync.CloudSyncDriver::is_cloud_available(self) {
    return false
  }
  let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
  @Objc2Runtime.msg_send_void_id(
    store.as_object(),
    @Objc2Runtime.sel_register(b"removeObjectForKey:"),
    @Foundation.NSString::of(key).as_object(),
  )
  store.synchronize()
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn kv_keys(
  self,
) {
  if !@caps_cloud_sync.CloudSyncDriver::is_cloud_available(self) {
    return []
  }
  let dict = @Foundation.NSUbiquitousKeyValueStore::default_store().dictionary_representation()
  let out : Array[String] = []
  for k, _v in dict.iter2() {
    match @Foundation.NSString::cast(k) {
      Some(s) => out.push(s.to_string())
      None => ()
    }
  }
  out
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn read_doc(
  _self,
  _path,
) {
  Err("iCloud Drive document sync requires ubiquitous container entitlement")
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn write_doc(
  _self,
  _path,
  _bytes,
) {
  Err("iCloud Drive document sync requires ubiquitous container entitlement")
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn delete_doc(
  _self,
  _path,
) {
  false
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn list_docs(
  _self,
) {
  []
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn on_external_change(
  _self,
  _cb,
) {
  ()
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn set_handoff(
  _self,
  _activity,
) {
  false
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn clear_handoff(
  _self,
) {
  ()
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn on_continue_handoff(
  _self,
  _cb,
) {
  ()
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn request_store_review(
  _self,
) {
  false
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn drain_incoming_shares(
  _self,
) {
  []
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for WatchOsCloudSyncDriver with fn on_incoming_share(
  _self,
  _cb,
) {
  ()
}

///|
