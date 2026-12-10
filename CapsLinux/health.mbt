///|
/// Platform implementation of `opraying/caps/Health` (LinuxHealthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxHealthDriver {
  priv headless : Bool
  priv fallback : @caps_health.MemoryHealthDriver
}

///|
pub fn LinuxHealthDriver::new(
  headless~ : Bool = false,
  available~ : Bool = false,
  auto_grant_permissions~ : Bool = true,
  enforce_permissions~ : Bool = false,
) -> LinuxHealthDriver {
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
pub fn LinuxHealthDriver::headless(self : LinuxHealthDriver) -> Bool {
  self.headless
}

///|
pub fn LinuxHealthDriver::fallback(
  self : LinuxHealthDriver,
) -> @caps_health.MemoryHealthDriver {
  self.fallback
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn is_available(
  self,
) {
  if self.headless {
    @caps_health.HealthDriver::is_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  if self.headless {
    @caps_health.HealthDriver::request_permissions(self.fallback, kinds, mode)
  } else {
    Err("Linux has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn query_samples(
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
    Err("Linux has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn write_sample(
  self,
  sample,
) {
  if self.headless {
    @caps_health.HealthDriver::write_sample(self.fallback, sample)
  } else {
    Err("Linux has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn watch_steps(
  self,
  cb,
) {
  if self.headless {
    @caps_health.HealthDriver::watch_steps(self.fallback, cb)
  } else {
    Err("Linux has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn watch_activity(
  self,
  cb,
) {
  if self.headless {
    @caps_health.HealthDriver::watch_activity(self.fallback, cb)
  } else {
    Err("Linux has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  if self.headless {
    @caps_health.HealthDriver::watch_pressure(self.fallback, cb)
  } else {
    Err("Linux has no native health data store")
  }
}

///|
pub impl @caps_health.HealthDriver for LinuxHealthDriver with fn stop_watch(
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
// 3. LinuxDeviceDriver
// ---------------------------------------------------------------------------

///|
/// Control-center commands tried (in order) to open per-app settings, chosen
/// from `XDG_CURRENT_DESKTOP`.
pub fn linux_settings_commands(desktop : String?) -> Array[String] {
  let d = match desktop {
    Some(s) => s.to_upper()
    None => ""
  }
  if d.contains("KDE") {
    ["systemsettings", "gnome-control-center applications"]
  } else if d.contains("GNOME") || d.contains("UNITY") || d.contains("PANTHEON") {
    ["gnome-control-center applications", "systemsettings"]
  } else if d.contains("XFCE") {
    ["xfce4-settings-manager", "gnome-control-center applications"]
  } else {
    ["gnome-control-center applications", "systemsettings"]
  }
}

///|
/// `org.freedesktop.portal.ScreenCast` source-type bitmask for `target`
/// (1 = monitor, 2 = window).
pub fn linux_screencast_source_types(
  target : @caps_device.ScreenCaptureTarget,
) -> UInt32 {
  match target {
    PrimaryDisplay | Display(_) => 1U
    Window(_) | AppView => 2U
  }
}

///|
/// Queries `g_file_query_filesystem_info` for the filesystem containing `path`.
fn lin_query_disk_space(path : String) -> @caps_device.DiskSpaceInfo? {
  try {
    let info = @Gio.File::new_for_path(path).query_filesystem_info(
      "\{@Gio.FILE_ATTRIBUTE_FILESYSTEM_SIZE},\{@Gio.FILE_ATTRIBUTE_FILESYSTEM_FREE}",
    )
    let free = lin_u64_to_i64_saturating(
      info.get_attribute_uint64(@Gio.FILE_ATTRIBUTE_FILESYSTEM_FREE),
    )
    Some(
      @caps_device.DiskSpaceInfo::new(
        total_bytes=lin_u64_to_i64_saturating(
          info.get_attribute_uint64(@Gio.FILE_ATTRIBUTE_FILESYSTEM_SIZE),
        ),
        available_bytes=free,
        opportunistic_bytes=free,
      ),
    )
  } catch {
    _ => None
  }
}

///|
fn lin_native_device_identity() -> @caps_device.DeviceIdentity {
  let os = match @GLib.get_os_info("PRETTY_NAME") {
    Some(s) if s != "" => s
    _ => "Linux"
  }
  @caps_device.DeviceIdentity::new(
    device_name=@GLib.get_host_name(),
    device_model="Linux Desktop",
    os_version=os,
  )
}

///|
/// Linux `DeviceDriver`:
/// - `disk_space` via `g_file_query_filesystem_info`,
/// - `capture_screen_png` via an injected XDG Screenshot/ScreenCast portal
///   client hook (`linux_screencast_source_types` selects monitor vs window),
/// - `set_pointer_lock` via an injected Wayland/X11 pointer-constraint hook,
/// - `open_app_settings` by spawning the desktop control center
///   (`linux_settings_commands`),
/// - orientation locks tracked in a scoped `OrientationLockStack`,
/// - `device_identity` from `g_get_host_name` / `os-release`,
/// - everything else delegates to a deterministic in-process fallback, which
///   is also used when headless.
