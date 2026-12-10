///|
/// Platform implementation of `opraying/caps/Device` (MacosDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosDeviceDriver {
  headless : Bool
  mem : @caps_device.MemoryDeviceDriver
  fb : &@caps_device.DeviceDriver
  orientation : @caps_device.OrientationLockStack
  mut current_icon : String?
  mut orientation_hook : ((@caps_device.OrientationLock) -> Unit)?
  mut capture_hook : ((@caps_device.ScreenCaptureTarget) -> Result[
    Bytes,
    String,
  ])?
}

///|
pub fn MacosDeviceDriver::new(headless~ : Bool = false) -> MacosDeviceDriver {
  let mem = @caps_device.MemoryDeviceDriver::new()
  {
    headless,
    mem,
    fb: mem,
    orientation: @caps_device.OrientationLockStack::new(),
    current_icon: None,
    orientation_hook: None,
    capture_hook: None,
  }
}

///|
fn MacosDeviceDriver::is_native_active(self : MacosDeviceDriver) -> Bool {
  macos_pd_active(self.headless)
}

///|
pub fn MacosDeviceDriver::fallback(
  self : MacosDeviceDriver,
) -> @caps_device.MemoryDeviceDriver {
  self.mem
}

///|
/// Installs the bridge that applies the effective orientation lock to the
/// key window (macOS has no system rotation; used for window-size policies).
pub fn MacosDeviceDriver::set_orientation_hook(
  self : MacosDeviceDriver,
  hook : ((@caps_device.OrientationLock) -> Unit)?,
) -> Unit {
  self.orientation_hook = hook
}

///|
/// Installs a `ScreenCaptureKit` / `CGDisplayCreateImage` snapshot provider.
pub fn MacosDeviceDriver::set_capture_hook(
  self : MacosDeviceDriver,
  hook : ((@caps_device.ScreenCaptureTarget) -> Result[Bytes, String])?,
) -> Unit {
  self.capture_hook = hook
}

///|
fn MacosDeviceDriver::notify_orientation(self : MacosDeviceDriver) -> Unit {
  match self.orientation_hook {
    Some(h) => h(self.orientation.effective())
    None => ()
  }
}

///|
/// `ScreenCaptureKit` is present and Screen Recording access is granted.
pub fn MacosDeviceDriver::screen_capture_available(
  self : MacosDeviceDriver,
) -> Bool {
  self.is_native_active() &&
  @ScreenCaptureKit.SCShareableContent::static_class() is Some(_) &&
  @CoreGraphics.cg_preflight_screen_capture_access()
}

///|
/// Reads a volume capacity resource (`NSURLVolume*CapacityKey`) for `path`.
fn macos_pd_volume_value(path : String, key : String?) -> Int64? {
  match key {
    None => None
    Some(k) =>
      match @Foundation.NSURL::file_path(path).resource_value(k) {
        Some(obj) =>
          match @Objc2Runtime.cast(obj) {
            Some(n) => Some((n : @Foundation.NSNumber).as_i64())
            None => None
          }
        None => None
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn supports_alternate_icons(
  self,
) {
  // The dock icon can be swapped at runtime via `NSApplication`.
  if self.headless {
    self.fb.supports_alternate_icons()
  } else {
    self.is_native_active()
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn current_app_icon(
  self,
) {
  if self.headless {
    self.fb.current_app_icon()
  } else {
    self.current_icon
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn set_app_icon(
  self,
  name,
) {
  if self.headless {
    return self.fb.set_app_icon(name)
  }
  if !self.is_native_active() {
    return Err("macOS alternate app icon requires macOS runtime")
  }
  match name {
    Some(n) =>
      match @AppKit.NSImage::from_named(n) {
        Some(img) => {
          @AppKit.NSApplication::shared_application().set_application_icon_image(
            img,
          )
          self.current_icon = Some(n)
          Ok(())
        }
        None => Err("macOS NSImage named '" + n + "' not found")
      }
    None => {
      self.current_icon = None
      Ok(())
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn brightness(
  self,
) {
  if self.headless {
    self.fb.brightness()
  } else {
    0.0
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn set_brightness(
  self,
  value,
) {
  if self.headless {
    self.fb.set_brightness(value)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  match self.capture_hook {
    Some(h) => h(target)
    None =>
      if self.headless {
        self.fb.capture_screen_png(target)
      } else {
        Err("macOS screen capture hook is not attached")
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn push_orientation_lock(
  self,
  scope_id,
  lock,
) {
  let eff = self.orientation.push(scope_id, lock)
  self.notify_orientation()
  eff
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn pop_orientation_lock(
  self,
  scope_id,
) {
  let eff = self.orientation.pop(scope_id)
  self.notify_orientation()
  eff
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation.effective()
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn set_deferred_system_gestures(
  self,
  edges,
  rects,
) {
  if self.headless {
    self.fb.set_deferred_system_gestures(edges, rects)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn set_pointer_lock(
  self,
  locked,
) {
  if self.headless {
    self.fb.set_pointer_lock(locked)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn is_pointer_locked(
  self,
) {
  if self.headless {
    self.fb.is_pointer_locked()
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn install_provenance(
  self,
) {
  if self.headless {
    return self.fb.install_provenance()
  }
  if !self.is_native_active() {
    return @caps_device.InstallProvenance::new(
      source=@caps_device.InstallSourceKind::Other("unknown"),
    )
  }
  let bundle = @Foundation.NSBundle::main_bundle()
  let has_receipt = match bundle.app_store_receipt_url() {
    Some(u) =>
      match u.path_str() {
        Some(p) =>
          @Foundation.NSFileManager::default_manager().file_exists_at_path(p)
        None => false
      }
    None => false
  }
  let source = if has_receipt {
    @caps_device.InstallSourceKind::AppStore
  } else {
    @caps_device.InstallSourceKind::SideLoaded
  }
  @caps_device.InstallProvenance::new(
    source~,
    installer_package=bundle.bundle_identifier(),
  )
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn disk_space(
  self,
) {
  if self.headless {
    return self.fb.disk_space()
  }
  if !self.is_native_active() {
    return @caps_device.DiskSpaceInfo::new()
  }
  let total = macos_pd_volume_value(
    "/",
    @Foundation.nsurl_volume_total_capacity_key(),
  ).unwrap_or(0L)
  let available = macos_pd_volume_value(
    "/",
    @Foundation.nsurl_volume_available_capacity_for_important_usage_key(),
  ).unwrap_or(0L)
  let opportunistic = macos_pd_volume_value(
    "/",
    @Foundation.nsurl_volume_available_capacity_for_opportunistic_usage_key(),
  ).unwrap_or(0L)
  @caps_device.DiskSpaceInfo::new(
    total_bytes=total,
    available_bytes=available,
    opportunistic_bytes=opportunistic,
  )
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn device_identity(
  self,
) {
  if self.headless {
    return self.fb.device_identity()
  }
  if !self.is_native_active() {
    return @caps_device.DeviceIdentity::new()
  }
  let info = @Foundation.NSProcessInfo::process_info()
  @caps_device.DeviceIdentity::new(
    device_name=info.host_name(),
    device_model="Mac",
    os_version=info.operating_system_version_string(),
  )
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn open_app_settings(
  self,
) {
  if self.headless {
    return self.fb.open_app_settings()
  }
  if !self.is_native_active() {
    return false
  }
  match @Foundation.NSURL::parse("x-apple.systempreferences:") {
    Some(url) => @AppKit.NSWorkspace::shared_workspace().open_url(url)
    None => false
  }
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn hold_splash_screen(
  self,
) {
  if self.headless {
    return self.fb.hold_splash_screen()
  }
  // Honest: macOS has no native launch/splash screen hold API.
  false
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn hide_splash_screen(
  self,
) {
  if self.headless {
    return self.fb.hide_splash_screen()
  }
  false
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn is_splash_held(
  self,
) {
  if self.headless {
    return self.fb.is_splash_held()
  }
  false
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn set_system_bars(
  self,
  spec,
) {
  if self.headless {
    return self.fb.set_system_bars(spec)
  }
  // Honest: macOS has no mobile status/navigation system bars.
  false
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn system_bars(
  self,
) {
  if self.headless {
    return self.fb.system_bars()
  }
  @caps_device.SystemBarsSpec::default()
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn on_user_screenshot(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_user_screenshot(cb)
  }
  0
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn off_user_screenshot(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_user_screenshot(id)
  }
  false
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn fold_info(self) {
  if self.headless {
    return self.fb.fold_info()
  }
  // Honest: Macs have no foldable hinge.
  @caps_device.FoldFeatureInfo::flat()
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn on_fold_change(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_fold_change(cb)
  }
  0
}

///|
pub impl @caps_device.DeviceDriver for MacosDeviceDriver with fn off_fold_change(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_fold_change(id)
  }
  false
}

///|
