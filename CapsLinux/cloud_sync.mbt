///|
/// Platform implementation of `opraying/caps/CloudSync` (LinuxCloudSyncDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxCloudSyncDriver {
  priv headless : Bool
  priv fallback : @caps_cloud_sync.MemoryCloudSyncDriver
}

///|
/// Create a new `LinuxCloudSyncDriver`.
pub fn LinuxCloudSyncDriver::new(
  headless~ : Bool = false,
) -> LinuxCloudSyncDriver {
  { headless, fallback: @caps_cloud_sync.MemoryCloudSyncDriver::new(), }
}

///|
/// Access the underlying `MemoryCloudSyncDriver` for test simulation.
pub fn LinuxCloudSyncDriver::fallback(
  self : LinuxCloudSyncDriver,
) -> @caps_cloud_sync.MemoryCloudSyncDriver {
  self.fallback
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn is_cloud_available(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::is_cloud_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn kv_get(
  self,
  key,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_get(self.fallback, key)
  } else {
    None
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn kv_set(
  self,
  key,
  val,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_set(self.fallback, key, val)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn kv_remove(
  self,
  key,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_remove(self.fallback, key)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn kv_keys(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::kv_keys(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn read_doc(
  self,
  path,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::read_doc(self.fallback, path)
  } else {
    Err("Linux cloud document sync is not supported")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn write_doc(
  self,
  path,
  data,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::write_doc(self.fallback, path, data)
  } else {
    Err("Linux cloud document sync is not supported")
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn delete_doc(
  self,
  path,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::delete_doc(self.fallback, path)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn list_docs(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::list_docs(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn on_external_change(
  self,
  cb,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::on_external_change(self.fallback, cb)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn set_handoff(
  self,
  activity,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::set_handoff(self.fallback, activity)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn clear_handoff(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::clear_handoff(self.fallback)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn on_continue_handoff(
  self,
  cb,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::on_continue_handoff(self.fallback, cb)
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn request_store_review(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::request_store_review(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn drain_incoming_shares(
  self,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::drain_incoming_shares(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_cloud_sync.CloudSyncDriver for LinuxCloudSyncDriver with fn on_incoming_share(
  self,
  cb,
) {
  if self.headless {
    @caps_cloud_sync.CloudSyncDriver::on_incoming_share(self.fallback, cb)
  }
}
