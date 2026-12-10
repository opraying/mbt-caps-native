///|
/// Platform implementation of `opraying/caps/Device` (IosDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosDeviceDriver {
  headless : Bool
  mem : @caps_device.MemoryDeviceDriver
  fb : &@caps_device.DeviceDriver
  orientation : @caps_device.OrientationLockStack
  mut orientation_hook : ((@caps_device.OrientationLock) -> Unit)?
  mut capture_hook : ((@caps_device.ScreenCaptureTarget) -> Result[
    Bytes,
    String,
  ])?
  mut splash_held : Bool
  mut bars_spec : @caps_device.SystemBarsSpec
  screenshot_listeners : Map[Int32, (@caps_device.ScreenshotEvent) -> Unit]
  mut next_screenshot_id : Int32
  mut screenshot_sub : @Objc2Runtime.Subscription?
}

///|
pub fn IosDeviceDriver::new(headless~ : Bool = false) -> IosDeviceDriver {
  let mem = @caps_device.MemoryDeviceDriver::new()
  {
    headless,
    mem,
    fb: mem,
    orientation: @caps_device.OrientationLockStack::new(),
    orientation_hook: None,
    capture_hook: None,
    splash_held: false,
    bars_spec: @caps_device.SystemBarsSpec::default(),
    screenshot_listeners: {},
    next_screenshot_id: 1,
    screenshot_sub: None,
  }
}

///|
fn IosDeviceDriver::is_native_active(self : IosDeviceDriver) -> Bool {
  ios_native_active(self.headless)
}

///|
pub fn IosDeviceDriver::fallback(
  self : IosDeviceDriver,
) -> @caps_device.MemoryDeviceDriver {
  self.mem
}

///|
/// Installs the bridge that applies the effective orientation lock to the
/// active `UIViewController.supportedInterfaceOrientations`.
pub fn IosDeviceDriver::set_orientation_hook(
  self : IosDeviceDriver,
  hook : ((@caps_device.OrientationLock) -> Unit)?,
) -> Unit {
  self.orientation_hook = hook
}

///|
/// Installs an app-view snapshot provider (`UIGraphicsImageRenderer` bridge).
pub fn IosDeviceDriver::set_capture_hook(
  self : IosDeviceDriver,
  hook : ((@caps_device.ScreenCaptureTarget) -> Result[Bytes, String])?,
) -> Unit {
  self.capture_hook = hook
}

///|
fn IosDeviceDriver::notify_orientation(self : IosDeviceDriver) -> Unit {
  match self.orientation_hook {
    Some(h) => h(self.orientation.effective())
    None => ()
  }
}

///|
/// Reads a volume capacity resource (`NSURLVolume*CapacityKey`) for `path`.
fn ios_pd_volume_value(path : String, key : String?) -> Int64? {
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
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn supports_alternate_icons(
  self,
) {
  if self.headless {
    self.fb.supports_alternate_icons()
  } else if self.is_native_active() {
    match @UIKit.UIApplication::shared_application() {
      Some(app) => app.supports_alternate_icons()
      None => false
    }
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn current_app_icon(
  self,
) {
  if self.headless {
    self.fb.current_app_icon()
  } else if self.is_native_active() {
    match @UIKit.UIApplication::shared_application() {
      Some(app) => app.alternate_icon_name()
      None => None
    }
  } else {
    None
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn set_app_icon(
  self,
  name,
) {
  if self.headless {
    return self.fb.set_app_icon(name)
  }
  if !self.is_native_active() {
    return Err("iOS alternate app icons require UIKit runtime")
  }
  match @UIKit.UIApplication::shared_application() {
    Some(app) => {
      if !app.supports_alternate_icons() {
        return Err("iOS alternate icons are not supported by this app bundle")
      }
      app.set_alternate_icon_name(
        name.map(fn(n) { @Foundation.NSString::of(n) }),
        fn(_err) { () },
      )
      Ok(())
    }
    None => Err("UIApplication unavailable")
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn brightness(self) {
  if self.headless {
    self.fb.brightness()
  } else if self.is_native_active() {
    @UIKit.UIScreen::main_screen().brightness()
  } else {
    0.0
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn set_brightness(
  self,
  value,
) {
  if self.headless {
    self.fb.set_brightness(value)
  } else if self.is_native_active() {
    if value.is_nan() || value < 0.0 || value > 1.0 {
      return false
    }
    @UIKit.UIScreen::main_screen().set_brightness(value)
    true
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  match self.capture_hook {
    Some(h) => h(target)
    None =>
      if self.headless {
        self.fb.capture_screen_png(target)
      } else {
        Err("iOS screen capture hook is not attached")
      }
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn push_orientation_lock(
  self,
  scope_id,
  lock,
) {
  let eff = self.orientation.push(scope_id, lock)
  self.notify_orientation()
  eff
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn pop_orientation_lock(
  self,
  scope_id,
) {
  let eff = self.orientation.pop(scope_id)
  self.notify_orientation()
  eff
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation.effective()
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn set_deferred_system_gestures(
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
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn set_pointer_lock(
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
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn is_pointer_locked(
  self,
) {
  if self.headless {
    self.fb.is_pointer_locked()
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn install_provenance(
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
  let receipt = match bundle.app_store_receipt_url() {
    Some(u) => u.path_str()
    None => None
  }
  let source = match receipt {
    Some(p) =>
      if p.has_suffix("sandboxReceipt") {
        @caps_device.InstallSourceKind::TestFlight
      } else {
        @caps_device.InstallSourceKind::AppStore
      }
    None => @caps_device.InstallSourceKind::Development
  }
  @caps_device.InstallProvenance::new(
    source~,
    installer_package=bundle.bundle_identifier(),
  )
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn disk_space(self) {
  if self.headless {
    return self.fb.disk_space()
  }
  if !self.is_native_active() {
    return @caps_device.DiskSpaceInfo::new()
  }
  let total = ios_pd_volume_value(
    "/",
    @Foundation.nsurl_volume_total_capacity_key(),
  ).unwrap_or(0L)
  let available = ios_pd_volume_value(
    "/",
    @Foundation.nsurl_volume_available_capacity_for_important_usage_key(),
  ).unwrap_or(0L)
  let opportunistic = ios_pd_volume_value(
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
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn device_identity(
  self,
) {
  if self.headless {
    return self.fb.device_identity()
  }
  if !self.is_native_active() {
    return @caps_device.DeviceIdentity::new()
  }
  let dev = @UIKit.UIDevice::current_device()
  @caps_device.DeviceIdentity::new(
    device_name=dev.name(),
    device_model=dev.model(),
    os_version=dev.system_version(),
  )
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn open_app_settings(
  self,
) {
  if self.headless {
    return self.fb.open_app_settings()
  }
  if !self.is_native_active() {
    return false
  }
  match
    (
      @UIKit.UIApplication::shared_application(),
      @UIKit.ui_application_open_settings_url_string(),
    ) {
    (Some(app), Some(s)) =>
      match @Foundation.NSURL::parse(s) {
        Some(_) => app.open_settings()
        None => false
      }
    _ => false
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn hold_splash_screen(
  self,
) {
  if self.headless {
    return self.fb.hold_splash_screen()
  }
  self.splash_held = true
  true
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn hide_splash_screen(
  self,
) {
  if self.headless {
    return self.fb.hide_splash_screen()
  }
  self.splash_held = false
  true
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn is_splash_held(
  self,
) {
  if self.headless {
    return self.fb.is_splash_held()
  }
  self.splash_held
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn set_system_bars(
  self,
  spec,
) {
  if self.headless {
    return self.fb.set_system_bars(spec)
  }
  self.bars_spec = spec
  if !@UIKit.is_uikit_available() {
    return false
  }
  match @UIKit.UIApplication::shared_application() {
    Some(app) => {
      let ui_style = match spec.style {
        @caps_device.SystemBarStyle::Auto => @UIKit.UIStatusBarStyle::default()
        @caps_device.SystemBarStyle::LightContent =>
          @UIKit.UIStatusBarStyle::light_content()
        @caps_device.SystemBarStyle::DarkContent =>
          @UIKit.UIStatusBarStyle::dark_content()
      }
      status_bar_state.val = (ui_style, spec.hide_status_bar)
      // The root view controller (`CapsIosRootViewController_*`, window.mbt)
      // answers `preferredStatusBarStyle` / `prefersStatusBarHidden` from
      // `status_bar_state`; ask UIKit to query it again.
      match app.active_key_window() {
        Some(win) =>
          if win.root_view_controller() is Some(vc) {
            vc.set_needs_status_bar_appearance_update()
          }
        None => ()
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn system_bars(self) {
  if self.headless {
    return self.fb.system_bars()
  }
  self.bars_spec
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn on_user_screenshot(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_user_screenshot(cb)
  }
  let id = self.next_screenshot_id
  self.next_screenshot_id += 1
  self.screenshot_listeners[id] = cb
  if self.screenshot_sub is None {
    let note_name = @UIKit.ui_application_user_did_take_screenshot_notification().unwrap_or(
      "UIApplicationUserDidTakeScreenshotNotification",
    )
    let sub = @Foundation.NSNotificationCenter::default_center().on_notification(
      note_name,
      fn(_note) {
        let ts = (@Foundation.NSDate::date().time_interval_since1970() * 1000.0).to_int64()
        let ev = @caps_device.ScreenshotEvent::new(
          timestamp_ms=ts,
          display_id=0,
        )
        self.screenshot_listeners.each(fn(_k, listener) { listener(ev) })
      },
    )
    self.screenshot_sub = Some(sub)
  }
  id
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn off_user_screenshot(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_user_screenshot(id)
  }
  if !self.screenshot_listeners.contains(id) {
    return false
  }
  ignore(self.screenshot_listeners.remove(id))
  if self.screenshot_listeners.length() == 0 {
    match self.screenshot_sub {
      Some(sub) => {
        sub.cancel()
        self.screenshot_sub = None
      }
      None => ()
    }
  }
  true
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn fold_info(self) {
  if self.headless {
    return self.fb.fold_info()
  }
  // Honest: Apple iOS devices have no foldable hinge.
  @caps_device.FoldFeatureInfo::flat()
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn on_fold_change(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_fold_change(cb)
  }
  0
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn off_fold_change(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_fold_change(id)
  }
  false
}

///|
/// Maps a raw `UIUserInterfaceIdiom` value (`UIDevice.currentDevice.userInterfaceIdiom`)
/// to a portable `@caps_device.DeviceFormFactor`.
pub fn ios_idiom_to_form_factor(
  idiom_raw : Int64,
) -> @caps_device.DeviceFormFactor {
  if idiom_raw == @UIKit.UIUserInterfaceIdiomPad {
    @caps_device.DeviceFormFactor::Tablet
  } else if idiom_raw == @UIKit.UIUserInterfaceIdiomTV {
    @caps_device.DeviceFormFactor::Tv
  } else if idiom_raw == @UIKit.UIUserInterfaceIdiomCarPlay {
    @caps_device.DeviceFormFactor::Car
  } else if idiom_raw == @UIKit.UIUserInterfaceIdiomMac {
    @caps_device.DeviceFormFactor::Desktop
  } else if idiom_raw == 6L {
    @caps_device.DeviceFormFactor::Headset
  } else {
    @caps_device.DeviceFormFactor::Phone
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn form_factor(self) {
  if self.headless {
    return self.fb.form_factor()
  }
  if !@UIKit.is_uikit_available() {
    return @caps_device.DeviceFormFactor::Phone
  }
  let idiom = @UIKit.UIDevice::current_device().user_interface_idiom()
  ios_idiom_to_form_factor(idiom.0)
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn safe_area_insets(
  self,
) {
  if self.headless {
    return self.fb.safe_area_insets()
  }
  if !@UIKit.is_uikit_available() {
    return @caps_device.SafeAreaInsets::zero()
  }
  match
    @UIKit.UIApplication::shared_application().bind(fn(app) {
      app.active_key_window()
    }) {
    Some(win) => {
      let ins = win.as_uiview().safe_area_insets_or_zero()
      @caps_device.SafeAreaInsets::new(
        top=ins.top,
        right=ins.right,
        bottom=ins.bottom,
        left=ins.left,
        is_round_display=false,
      )
    }
    None => @caps_device.SafeAreaInsets::zero()
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn ambient_state(
  self,
) {
  if self.headless {
    return self.fb.ambient_state()
  }
  @caps_device.AmbientDisplayState::inactive()
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn on_rotary_crown(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_rotary_crown(cb)
  }
  0
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn off_rotary_crown(
  self,
  id,
) {
  if self.headless {
    self.fb.off_rotary_crown(id)
  }
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn on_ambient_change(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_ambient_change(cb)
  }
  0
}

///|
pub impl @caps_device.DeviceDriver for IosDeviceDriver with fn off_ambient_change(
  self,
  id,
) {
  if self.headless {
    self.fb.off_ambient_change(id)
  }
}

// ============================================================================
// 4. Print / PDF (`PDFKit` + `UIPrintInteractionController`)
// ============================================================================

///|
/// Status bar style / visibility the root view controller reports
/// (`preferredStatusBarStyle` / `prefersStatusBarHidden`); written by
/// `set_system_bars`.
let status_bar_state : Ref[(@UIKit.UIStatusBarStyle, Bool)] = Ref(
  (@UIKit.UIStatusBarStyle::default(), false),
)

///|
/// Read the current status bar `(UIStatusBarStyle, hidden)` state updated by
/// `IosDeviceDriver::set_system_bars`.
pub fn ios_status_bar_state() -> (@UIKit.UIStatusBarStyle, Bool) {
  status_bar_state.val
}
