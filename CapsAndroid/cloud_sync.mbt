///|
/// Platform implementation of `opraying/caps/CloudSync` (AndroidCloudSyncDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidCloudSyncDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_cloud_sync.MemoryCloudSyncDriver
}

///|
pub fn AndroidCloudSyncDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidCloudSyncDriver {
  {
    headless,
    context,
    mem: @caps_cloud_sync.MemoryCloudSyncDriver::new(available=true),
  }
}

///|
pub fn AndroidCloudSyncDriver::push_incoming_share(
  self : AndroidCloudSyncDriver,
  item : @caps_cloud_sync.IncomingSharedItem,
) -> Unit {
  self.mem.push_incoming_share(item)
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn is_cloud_available(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::is_cloud_available(self.mem)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn kv_get(
  self,
  key,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_get(self.mem, key)
  } else {
    None
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn kv_set(
  self,
  key,
  value,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_set(self.mem, key, value)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn kv_remove(
  self,
  key,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_remove(self.mem, key)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn kv_keys(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_keys(self.mem)
  } else {
    []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn read_doc(
  self,
  path,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::read_doc(self.mem, path)
  } else {
    Err("Android cloud document sync is not yet bound")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn write_doc(
  self,
  path,
  data,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::write_doc(self.mem, path, data)
  } else {
    Err("Android cloud document sync is not yet bound")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn delete_doc(
  self,
  path,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::delete_doc(self.mem, path)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn list_docs(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::list_docs(self.mem)
  } else {
    []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn on_external_change(
  self,
  cb,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::on_external_change(self.mem, cb)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn set_handoff(
  self,
  activity,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::set_handoff(self.mem, activity)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn clear_handoff(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::clear_handoff(self.mem)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn on_continue_handoff(
  self,
  cb,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::on_continue_handoff(self.mem, cb)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn request_store_review(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::request_store_review(self.mem)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn drain_incoming_shares(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::drain_incoming_shares(self.mem)
  } else {
    []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for AndroidCloudSyncDriver with fn on_incoming_share(
  self,
  cb,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::on_incoming_share(self.mem, cb)
  }
}
