///|
/// Platform implementation of `opraying/caps/Health` (WindowsHealthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsHealthDriver {
  priv headless : Bool
  priv fallback : @caps_health.MemoryHealthDriver
}

///|
pub fn WindowsHealthDriver::new(
  headless~ : Bool = false,
  available~ : Bool = false,
  auto_grant_permissions~ : Bool = true,
  enforce_permissions~ : Bool = false,
) -> WindowsHealthDriver {
  {
    headless,
    fallback: @caps_health.MemoryHealthDriver::new(
      available~,
      auto_grant_permissions~,
      enforce_permissions~,
    ),
  }
}

///|
pub fn WindowsHealthDriver::headless(self : WindowsHealthDriver) -> Bool {
  self.headless
}

///|
pub fn WindowsHealthDriver::fallback(
  self : WindowsHealthDriver,
) -> @caps_health.MemoryHealthDriver {
  self.fallback
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn is_available(
  self,
) {
  if self.headless {
    @caps_health.HealthDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  if self.headless {
    @caps_health.HealthDriver::request_permissions(self.fallback, kinds, mode)
  } else {
    Err("Windows has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn query_samples(
  self,
  kind,
  from_ms,
  to_ms,
) {
  if self.headless {
    @caps_health.HealthDriver::query_samples(
      self.fallback,
      kind,
      from_ms,
      to_ms,
    )
  } else {
    Err("Windows has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn write_sample(
  self,
  sample,
) {
  if self.headless {
    @caps_health.HealthDriver::write_sample(self.fallback, sample)
  } else {
    Err("Windows has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn watch_steps(
  self,
  cb,
) {
  if self.headless {
    @caps_health.HealthDriver::watch_steps(self.fallback, cb)
  } else {
    Err("Windows has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn watch_activity(
  self,
  cb,
) {
  if self.headless {
    @caps_health.HealthDriver::watch_activity(self.fallback, cb)
  } else {
    Err("Windows has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  if self.headless {
    @caps_health.HealthDriver::watch_pressure(self.fallback, cb)
  } else {
    Err("Windows has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for WindowsHealthDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    @caps_health.HealthDriver::stop_watch(self.fallback, id)
  } else {
    false
  }
}

// ---------------------------------------------------------------------------
// 3. WindowsDeviceDriver
// ---------------------------------------------------------------------------

///|
/// Windows Settings deep link for per-app settings (`Apps & features`).
pub const WINDOWS_APP_SETTINGS_URI : String = "ms-settings:appsfeatures-app"

///|
/// Queries `GetDiskFreeSpaceExW` (via `Fileapi::disk_free`) for the volume
/// containing `path`; `None` when the call fails.
fn win_query_disk_space(path : String) -> @caps_device.DiskSpaceInfo? {
  try {
    let d = @Fileapi.disk_free(path)
    Some(
      @caps_device.DiskSpaceInfo::new(
        total_bytes=win_u64_to_i64_saturating(d.total),
        available_bytes=win_u64_to_i64_saturating(d.free_to_caller),
        opportunistic_bytes=win_u64_to_i64_saturating(d.total_free),
      ),
    )
  } catch {
    _ => None
  }
}

///|
fn win_native_device_identity() -> @caps_device.DeviceIdentity {
  let name = match @env.get_env_var("COMPUTERNAME") {
    Some(n) if n != "" => n
    _ => "windows-pc"
  }
  let os = match @env.get_env_var("OS") {
    Some(o) if o != "" => o
    _ => "Windows"
  }
  let arch = match @env.get_env_var("PROCESSOR_ARCHITECTURE") {
    Some(a) if a != "" => " (\{a})"
    _ => ""
  }
  @caps_device.DeviceIdentity::new(
    device_name=name,
    device_model="Windows PC",
    os_version="\{os}\{arch}",
  )
}

///|
/// Windows `DeviceDriver`:
/// - `disk_space` via `GetDiskFreeSpaceExW`,
/// - `set_pointer_lock` via an injected `ClipCursor` hook (`(locked) -> ok`),
/// - `open_app_settings` via `ShellExecuteW("ms-settings:appsfeatures-app")`,
/// - orientation locks tracked in a scoped `OrientationLockStack` (desktop
///   windows do not rotate; the stack is bookkeeping for portable callers),
/// - `device_identity` from `COMPUTERNAME`/`OS`,
/// - everything else (brightness, icons, capture, provenance) delegates to a
///   deterministic in-process fallback, which is also used when headless.
