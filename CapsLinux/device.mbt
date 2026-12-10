///|
/// Platform implementation of `opraying/caps/Device` (LinuxDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxDeviceDriver {
  priv headless : Bool
  priv disk_path : String
  priv identity_override : @caps_device.DeviceIdentity?
  priv settings_commands : Array[String]
  priv fallback : @caps_device.MemoryDeviceDriver
  priv orientation : @caps_device.OrientationLockStack
  priv pointer_lock_hook : ((Bool) -> Bool)?
  priv capture_hook : ((@caps_device.ScreenCaptureTarget) -> Result[
    Bytes,
    String,
  ])?
  priv mut pointer_locked : Bool
}

///|
pub fn LinuxDeviceDriver::new(
  headless~ : Bool = false,
  disk_path~ : String = "/",
  identity~ : @caps_device.DeviceIdentity? = None,
  settings_commands~ : Array[String]? = None,
  pointer_lock_hook~ : ((Bool) -> Bool)? = None,
  capture_hook~ : ((@caps_device.ScreenCaptureTarget) -> Result[Bytes, String])? = None,
) -> LinuxDeviceDriver {
  {
    headless,
    disk_path,
    identity_override: identity,
    settings_commands: match settings_commands {
      Some(c) => c
      None => linux_settings_commands(@GLib.getenv("XDG_CURRENT_DESKTOP"))
    },
    fallback: @caps_device.MemoryDeviceDriver::new(),
    orientation: @caps_device.OrientationLockStack::new(),
    pointer_lock_hook,
    capture_hook,
    pointer_locked: false,
  }
}

///|
fn LinuxDeviceDriver::native(self : LinuxDeviceDriver) -> Bool {
  !self.headless
}

///|
/// Commands tried by `open_app_settings`.
pub fn LinuxDeviceDriver::settings_commands(
  self : LinuxDeviceDriver,
) -> Array[String] {
  self.settings_commands.copy()
}

///|
/// Builds `ScreenCast.SelectSources` options for `target`.
pub fn LinuxDeviceDriver::screencast_select_options(
  _self : LinuxDeviceDriver,
  target : @caps_device.ScreenCaptureTarget,
) -> @GLib.Variant {
  @Portal.build_screencast_select_sources_options(
    types=linux_screencast_source_types(target),
    multiple=false,
  )
}

///|
pub fn LinuxDeviceDriver::headless(self : LinuxDeviceDriver) -> Bool {
  self.headless
}

///|
pub fn LinuxDeviceDriver::fallback(
  self : LinuxDeviceDriver,
) -> @caps_device.MemoryDeviceDriver {
  self.fallback
}

///|
/// Number of active scoped orientation locks (desktop: bookkeeping only).
pub fn LinuxDeviceDriver::orientation_scope_count(
  self : LinuxDeviceDriver,
) -> Int32 {
  self.orientation.len()
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn supports_alternate_icons(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::supports_alternate_icons(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn current_app_icon(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::current_app_icon(self.fallback)
  } else {
    None
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn set_app_icon(
  self,
  name,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_app_icon(self.fallback, name)
  } else {
    Err("Linux does not support runtime alternate app icons")
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn brightness(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::brightness(self.fallback)
  } else {
    0.0
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn set_brightness(
  self,
  level,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_brightness(self.fallback, level)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn push_orientation_lock(
  self,
  scope_id,
  lock,
) {
  self.orientation.push(scope_id, lock)
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn pop_orientation_lock(
  self,
  scope_id,
) {
  self.orientation.pop(scope_id)
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation.effective()
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn set_deferred_system_gestures(
  self,
  edges,
  rects,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_deferred_system_gestures(
      self.fallback,
      edges,
      rects,
    )
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn install_provenance(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::install_provenance(self.fallback)
  } else {
    @caps_device.InstallProvenance::new(
      source=@caps_device.InstallSourceKind::Other("unknown"),
    )
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  match self.capture_hook {
    Some(hook) => hook(target)
    None =>
      if self.headless {
        @caps_device.DeviceDriver::capture_screen_png(self.fallback, target)
      } else {
        Err("XDG ScreenCast/Screenshot portal client is not installed")
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn set_pointer_lock(
  self,
  locked,
) {
  match self.pointer_lock_hook {
    Some(hook) =>
      if hook(locked) {
        self.pointer_locked = locked
        true
      } else {
        false
      }
    None =>
      if self.headless {
        @caps_device.DeviceDriver::set_pointer_lock(self.fallback, locked)
      } else {
        false
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn is_pointer_locked(
  self,
) {
  match self.pointer_lock_hook {
    Some(_) => self.pointer_locked
    None =>
      if self.headless {
        @caps_device.DeviceDriver::is_pointer_locked(self.fallback)
      } else {
        false
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn disk_space(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::disk_space(self.fallback)
  }
  if self.native() {
    match lin_query_disk_space(self.disk_path) {
      Some(info) => info
      None => @caps_device.DiskSpaceInfo::new()
    }
  } else {
    @caps_device.DiskSpaceInfo::new()
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn device_identity(
  self,
) {
  match self.identity_override {
    Some(id) => id
    None =>
      if self.headless {
        @caps_device.DeviceDriver::device_identity(self.fallback)
      } else if self.native() {
        lin_native_device_identity()
      } else {
        @caps_device.DeviceIdentity::new()
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn open_app_settings(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::open_app_settings(self.fallback)
  }
  if self.native() {
    for cmd in self.settings_commands {
      let ok = @GLib.spawn_command_line_async(cmd) catch { _ => false }
      if ok {
        return true
      }
    }
    false
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn hold_splash_screen(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::hold_splash_screen(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn hide_splash_screen(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::hide_splash_screen(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn is_splash_held(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::is_splash_held(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn set_system_bars(
  self,
  spec,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_system_bars(self.fallback, spec)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn system_bars(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::system_bars(self.fallback)
  } else {
    @caps_device.SystemBarsSpec::default()
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn on_user_screenshot(
  self,
  cb,
) {
  if self.headless {
    @caps_device.DeviceDriver::on_user_screenshot(self.fallback, cb)
  } else {
    -1
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn off_user_screenshot(
  self,
  id,
) {
  if self.headless {
    @caps_device.DeviceDriver::off_user_screenshot(self.fallback, id)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn fold_info(self) {
  if self.headless {
    @caps_device.DeviceDriver::fold_info(self.fallback)
  } else {
    @caps_device.FoldFeatureInfo::flat()
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn on_fold_change(
  self,
  cb,
) {
  if self.headless {
    @caps_device.DeviceDriver::on_fold_change(self.fallback, cb)
  } else {
    -1
  }
}

///|
pub impl @caps_device.DeviceDriver for LinuxDeviceDriver with fn off_fold_change(
  self,
  id,
) {
  if self.headless {
    @caps_device.DeviceDriver::off_fold_change(self.fallback, id)
  } else {
    false
  }
}

// ---------------------------------------------------------------------------
// 4. LinuxPrintPdfDriver
// ---------------------------------------------------------------------------

///|
/// Linux `PrintPdfDriver`. Native printing goes through an injected XDG Print
/// portal client hook (`org.freedesktop.portal.Print` needs fd passing that
/// the generic `Portal` binding does not expose); without a hook a desktop
/// session reports `Unavailable`. Headless sessions use a deterministic
/// in-process job log. `export_pdf` is pure and always available; PDF input is
/// checked with `inspect_pdf_bytes`.
