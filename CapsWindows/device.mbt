///|
/// Platform implementation of `opraying/caps/Device` (WindowsDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsDeviceDriver {
  priv headless : Bool
  priv disk_path : String
  priv identity_override : @caps_device.DeviceIdentity?
  priv fallback : @caps_device.MemoryDeviceDriver
  priv orientation : @caps_device.OrientationLockStack
  priv pointer_lock_hook : ((Bool) -> Bool)?
  priv mut pointer_locked : Bool
}

///|
pub fn WindowsDeviceDriver::new(
  headless~ : Bool = false,
  disk_path~ : String = "C:\\",
  identity~ : @caps_device.DeviceIdentity? = None,
  pointer_lock_hook~ : ((Bool) -> Bool)? = None,
) -> WindowsDeviceDriver {
  {
    headless,
    disk_path,
    identity_override: identity,
    fallback: @caps_device.MemoryDeviceDriver::new(),
    orientation: @caps_device.OrientationLockStack::new(),
    pointer_lock_hook,
    pointer_locked: false,
  }
}

///|
fn WindowsDeviceDriver::native(self : WindowsDeviceDriver) -> Bool {
  !self.headless && win_desktop_supported()
}

///|
/// Settings deep link opened by `open_app_settings` on real Windows hosts.
pub fn WindowsDeviceDriver::app_settings_uri(
  _self : WindowsDeviceDriver,
) -> String {
  WINDOWS_APP_SETTINGS_URI
}

///|
pub fn WindowsDeviceDriver::headless(self : WindowsDeviceDriver) -> Bool {
  self.headless
}

///|
pub fn WindowsDeviceDriver::fallback(
  self : WindowsDeviceDriver,
) -> @caps_device.MemoryDeviceDriver {
  self.fallback
}

///|
/// Number of active scoped orientation locks (desktop: bookkeeping only).
pub fn WindowsDeviceDriver::orientation_scope_count(
  self : WindowsDeviceDriver,
) -> Int32 {
  self.orientation.len()
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn supports_alternate_icons(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::supports_alternate_icons(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn current_app_icon(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::current_app_icon(self.fallback)
  } else {
    None
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn set_app_icon(
  self,
  name,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_app_icon(self.fallback, name)
  } else {
    Err("Windows does not support runtime alternate app icons")
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn brightness(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::brightness(self.fallback)
  } else {
    0.0
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn set_brightness(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn push_orientation_lock(
  self,
  scope_id,
  lock,
) {
  self.orientation.push(scope_id, lock)
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn pop_orientation_lock(
  self,
  scope_id,
) {
  self.orientation.pop(scope_id)
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation.effective()
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn set_deferred_system_gestures(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn install_provenance(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  if self.headless {
    @caps_device.DeviceDriver::capture_screen_png(self.fallback, target)
  } else {
    Err("Windows Graphics Capture screen capture is not yet bound")
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn set_pointer_lock(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn is_pointer_locked(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn disk_space(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::disk_space(self.fallback)
  }
  if self.native() {
    match win_query_disk_space(self.disk_path) {
      Some(info) => info
      None => @caps_device.DiskSpaceInfo::new()
    }
  } else {
    @caps_device.DiskSpaceInfo::new()
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn device_identity(
  self,
) {
  match self.identity_override {
    Some(id) => id
    None =>
      if self.headless {
        @caps_device.DeviceDriver::device_identity(self.fallback)
      } else if self.native() {
        win_native_device_identity()
      } else {
        @caps_device.DeviceIdentity::new()
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn open_app_settings(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::open_app_settings(self.fallback)
  }
  if self.native() {
    @Shellapi.shell_execute(
      WINDOWS_APP_SETTINGS_URI,
      @Winuser.SW_SHOWNORMAL,
      operation="open",
    ) >
    32UL
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn hold_splash_screen(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::hold_splash_screen(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn hide_splash_screen(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::hide_splash_screen(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn is_splash_held(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::is_splash_held(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn set_system_bars(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn system_bars(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::system_bars(self.fallback)
  } else {
    @caps_device.SystemBarsSpec::default()
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn on_user_screenshot(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn off_user_screenshot(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn fold_info(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::fold_info(self.fallback)
  } else {
    @caps_device.FoldFeatureInfo::flat()
  }
}

///|
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn on_fold_change(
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
pub impl @caps_device.DeviceDriver for WindowsDeviceDriver with fn off_fold_change(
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
// 4. WindowsPrintPdfDriver
// ---------------------------------------------------------------------------

///|
/// Default scratch directory for spooled print jobs (`%TEMP%`).
fn win_print_temp_dir() -> String {
  match @env.get_env_var("TEMP") {
    Some(d) if d != "" => d
    _ =>
      match @env.get_env_var("TMP") {
        Some(d) if d != "" => d
        _ => "C:\\Windows\\Temp"
      }
  }
}

///|
/// Spools `content` to a temp file and invokes the `print` shell verb once per
/// copy (`ShellExecuteW`).
fn win_shell_print(
  spec : @caps_print_pdf.PrintJobSpec,
  content : @caps_print_pdf.PrintContent,
  temp_dir : String,
) -> @caps_print_pdf.PrintResult {
  let (ext, data) = match content {
    PlainText(t) => ("txt", @utf8.encode(t))
    Html(h) => ("html", @utf8.encode(h))
    PdfBytes(b) => ("pdf", b)
    ImagePng(b) => ("png", b)
  }
  let sep = if temp_dir.has_suffix("\\") || temp_dir.has_suffix("/") {
    ""
  } else {
    "\\"
  }
  let path = "\{temp_dir}\{sep}app-print-\{win_sanitize_path_component(spec.job_name)}.\{ext}"
  match win_fs_write_all(path, data) {
    Err(e) => Failed("failed to spool print job: \{e}")
    Ok(_) => {
      for _ in 0..<spec.copies {
        let code = @Shellapi.shell_execute(
          path,
          @Winuser.SW_SHOWNORMAL,
          operation="print",
        )
        if code <= 32UL {
          return Failed("ShellExecuteW print failed with code \{code}")
        }
      }
      Completed
    }
  }
}

///|
/// Windows `PrintPdfDriver`. `print_content` uses the injected print hook when
/// present, otherwise the Win32 `print` shell verb on native hosts, otherwise a
/// deterministic in-process job log (headless). `export_pdf` is pure and always
/// available; PDF input is checked with `inspect_pdf_bytes`.
