///|
/// Platform implementation of `opraying/caps/CloudSync` (TvOsCloudSyncDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsCloudSyncDriver {
  priv mem : @caps_cloud_sync.MemoryCloudSyncDriver?
}

///|
pub fn TvOsCloudSyncDriver::new(
  headless~ : Bool = false,
) -> TvOsCloudSyncDriver {
  let mem = if headless {
    Some(@caps_cloud_sync.MemoryCloudSyncDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn is_cloud_available(
  self,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::is_cloud_available(m)
    None => @Foundation.NSUbiquitousKeyValueStore::static_class() is Some(_)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn kv_get(
  self,
  key,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::kv_get(m, key)
    None =>
      @Foundation.NSUbiquitousKeyValueStore::default_store().string_for_key(key)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn kv_set(
  self,
  key,
  value,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::kv_set(m, key, value)
    None => {
      let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
      store.set_string(
        Some(@Foundation.NSString::new_with_string(value)),
        for_key=key,
      )
      ignore(store.synchronize())
      true
    }
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn kv_remove(
  self,
  key,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::kv_remove(m, key)
    None => {
      let store = @Foundation.NSUbiquitousKeyValueStore::default_store()
      store.remove_object_for_key(key)
      ignore(store.synchronize())
      true
    }
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn kv_keys(
  self,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::kv_keys(m)
    None => {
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
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn read_doc(
  self,
  path,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::read_doc(m, path)
    None => Err("tvOS does not support iCloud Drive local Documents")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn write_doc(
  self,
  path,
  data,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::write_doc(m, path, data)
    None => Err("tvOS does not support iCloud Drive local Documents")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn delete_doc(
  self,
  path,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::delete_doc(m, path)
    None => false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn list_docs(
  self,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::list_docs(m)
    None => []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn on_external_change(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::on_external_change(m, cb)
    None => ignore(cb)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn set_handoff(
  self,
  activity,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::set_handoff(m, activity)
    None => false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn clear_handoff(
  self,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::clear_handoff(m)
    None => ()
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn on_continue_handoff(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::on_continue_handoff(m, cb)
    None => ignore(cb)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn request_store_review(
  self,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::request_store_review(m)
    None => false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn drain_incoming_shares(
  self,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::drain_incoming_shares(m)
    None => []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for TvOsCloudSyncDriver with fn on_incoming_share(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_cloud_sync.CloudSyncDriver::on_incoming_share(m, cb)
    None => ignore(cb)
  }
}

///|
