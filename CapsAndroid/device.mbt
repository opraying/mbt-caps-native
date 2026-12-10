///|
/// Platform implementation of `opraying/caps/Device` (AndroidDeviceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidDeviceDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_device.MemoryDeviceDriver
  priv orientation : @caps_device.OrientationLockStack
  priv icon_aliases : Array[(String, String)]
  priv mut default_component : String?
  priv mut last_orientation_code : Int32
  priv mut splash_held : Bool
  priv mut current_bars : @caps_device.SystemBarsSpec
  priv screenshot_callbacks : Map[
    Int32,
    @AndroidApp.Activity_ScreenCaptureCallback,
  ]
  priv mut next_screenshot_id : Int32
  priv fold_listeners : Map[Int32, (@caps_device.FoldFeatureInfo) -> Unit]
  priv mut next_fold_id : Int32
  priv mut current_ambient : @caps_device.AmbientDisplayState
  priv mut burn_in_tick : Int32
  priv rotary_listeners : Map[Int32, (@caps_device.RotaryCrownEvent) -> Unit]
  priv mut next_rotary_id : Int32
  priv ambient_listeners : Map[
    Int32,
    (@caps_device.AmbientDisplayState) -> Unit,
  ]
  priv mut next_ambient_id : Int32
  priv live_window_insets : (() -> (Double, Double, Double, Double))?
}

///|
pub fn AndroidDeviceDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
  live_window_insets~ : (() -> (Double, Double, Double, Double))? = None,
) -> AndroidDeviceDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_device.MemoryDeviceDriver::new(),
    orientation: @caps_device.OrientationLockStack::new(),
    icon_aliases: [],
    default_component: None,
    last_orientation_code: @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_UNSPECIFIED,
    splash_held: false,
    current_bars: @caps_device.SystemBarsSpec::default(),
    screenshot_callbacks: {},
    next_screenshot_id: 1,
    fold_listeners: {},
    next_fold_id: 1,
    current_ambient: @caps_device.AmbientDisplayState::inactive(),
    burn_in_tick: 0,
    rotary_listeners: {},
    next_rotary_id: 1,
    ambient_listeners: {},
    next_ambient_id: 1,
    live_window_insets,
  }
}

///|
/// Declares the manifest launcher component enabled by default
/// (e.g. `app.example.MainActivity`).
pub fn AndroidDeviceDriver::set_default_component(
  self : AndroidDeviceDriver,
  class_name : String?,
) -> Unit {
  self.default_component = class_name
}

///|
/// Registers an alternate icon: `icon_name` maps to an `<activity-alias>`
/// component class (e.g. `("dark", "app.example.MainActivityDark")`).
pub fn AndroidDeviceDriver::register_icon_alias(
  self : AndroidDeviceDriver,
  icon_name : String,
  class_name : String,
) -> Unit {
  self.icon_aliases.push((icon_name, class_name))
}

///|
/// Last `Activity.setRequestedOrientation` code resolved from the lock stack.
pub fn AndroidDeviceDriver::requested_orientation_code(
  self : AndroidDeviceDriver,
) -> Int32 {
  self.last_orientation_code
}

///|
fn AndroidDeviceDriver::live_ctx(
  self : AndroidDeviceDriver,
) -> @AndroidContent.Context? {
  if pd_live(self.headless) {
    resolve_android_context(self.context, self.activity)
  } else {
    None
  }
}

///|
fn AndroidDeviceDriver::set_component_state(
  self : AndroidDeviceDriver,
  ctx : @AndroidContent.Context,
  class_name : String,
  enabled : Bool,
) -> Bool {
  let pm = @AndroidContentPm.PackageManager::from_jobject(ctx.package_manager())
  let cn = @AndroidContent.ComponentName::new_string_string(
    ctx.package_name(),
    class_name,
  )
  let state = if enabled {
    @AndroidContentPm.PackageManager_COMPONENT_ENABLED_STATE_ENABLED
  } else {
    @AndroidContentPm.PackageManager_COMPONENT_ENABLED_STATE_DISABLED
  }
  pm.set_component_enabled_setting(
    cn,
    state,
    @AndroidContentPm.PackageManager_DONT_KILL_APP,
  )
  @JniRuntime.check_jni() catch {
    _ => return false
  }
  ignore(self)
  true
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn supports_alternate_icons(
  self,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::supports_alternate_icons(self.mem)
      } else {
        false
      }
    Some(_) => !self.icon_aliases.is_empty()
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn current_app_icon(
  self,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::current_app_icon(self.mem)
      } else {
        None
      }
    Some(ctx) => {
      let pm = @AndroidContentPm.PackageManager::from_jobject(
        ctx.package_manager(),
      )
      for pair in self.icon_aliases {
        let cn = @AndroidContent.ComponentName::new_string_string(
          ctx.package_name(),
          pair.1,
        )
        let st = pm.get_component_enabled_setting(cn)
        if st ==
          @AndroidContentPm.PackageManager_COMPONENT_ENABLED_STATE_ENABLED {
          return Some(pair.0)
        }
      }
      None
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn set_app_icon(
  self,
  name,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::set_app_icon(self.mem, name)
      } else {
        Err("Android alternate icons require Android JNI runtime")
      }
    Some(ctx) => {
      if self.icon_aliases.is_empty() {
        return Err("alternate_icons_unsupported")
      }
      let target = match name {
        None => None
        Some(n) => {
          let mut found : String? = None
          for pair in self.icon_aliases {
            if pair.0 == n {
              found = Some(pair.1)
            }
          }
          match found {
            None => return Err("unknown_icon: \{n}")
            f => f
          }
        }
      }
      let mut ok = true
      match target {
        Some(cls) => {
          // Enable the chosen alias first so the launcher entry never vanishes.
          ok = self.set_component_state(ctx, cls, true) && ok
          match self.default_component {
            Some(d) => ok = self.set_component_state(ctx, d, false) && ok
            None => ()
          }
        }
        None =>
          match self.default_component {
            Some(d) => ok = self.set_component_state(ctx, d, true) && ok
            None => ()
          }
      }
      for pair in self.icon_aliases {
        if Some(pair.1) != target {
          ok = self.set_component_state(ctx, pair.1, false) && ok
        }
      }
      if ok {
        Ok(())
      } else {
        Err("set_component_enabled_setting_failed")
      }
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn brightness(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::brightness(self.mem)
  }
  match (self.live_ctx(), self.activity) {
    (Some(_), Some(act)) => {
      let attrs = act.window().attributes()
      @JniRuntime.check_jni() catch {
        _ => return 0.0
      }
      match attrs {
        Some(lp) => {
          let b = lp.get_screen_brightness().to_double()
          if b < 0.0 {
            0.0
          } else {
            b
          }
        }
        None => 0.0
      }
    }
    _ => 0.0
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn set_brightness(
  self,
  value,
) {
  let v = @caps_device.clamp_brightness(value)
  if self.headless {
    return @caps_device.DeviceDriver::set_brightness(self.mem, v)
  }
  match (self.live_ctx(), self.activity) {
    (Some(_), Some(act)) => {
      let win = act.window()
      match win.attributes() {
        Some(lp) => {
          lp.set_screen_brightness(Float::from_double(v))
          win.set_attributes(lp)
          @JniRuntime.check_jni() catch {
            _ => return false
          }
          true
        }
        None => false
      }
    }
    _ => false
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn capture_screen_png(
  self,
  target,
) {
  if self.headless {
    @caps_device.DeviceDriver::capture_screen_png(self.mem, target)
  } else {
    Err("Android MediaProjection screen capture is not yet bound")
  }
}

///|
fn AndroidDeviceDriver::apply_orientation(
  self : AndroidDeviceDriver,
  effective : @caps_device.OrientationLock,
) -> Unit {
  let code = pd_orientation_code(effective)
  self.last_orientation_code = code
  match (self.live_ctx(), self.activity) {
    (Some(_), Some(act)) => {
      act.set_requested_orientation(code)
      @JniRuntime.check_jni() catch {
        _ => ()
      }
    }
    _ => ()
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn push_orientation_lock(
  self,
  scope,
  lock,
) {
  let eff = self.orientation.push(scope, lock)
  self.apply_orientation(eff)
  eff
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn pop_orientation_lock(
  self,
  scope,
) {
  let eff = self.orientation.pop(scope)
  self.apply_orientation(eff)
  eff
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation.effective()
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn set_deferred_system_gestures(
  self,
  edges,
  rects,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_deferred_system_gestures(
      self.mem,
      edges,
      rects,
    )
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn set_pointer_lock(
  self,
  locked,
) {
  if self.headless {
    @caps_device.DeviceDriver::set_pointer_lock(self.mem, locked)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn is_pointer_locked(
  self,
) {
  if self.headless {
    @caps_device.DeviceDriver::is_pointer_locked(self.mem)
  } else {
    false
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn install_provenance(
  self,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::install_provenance(self.mem)
      } else {
        @caps_device.InstallProvenance::new(
          source=@caps_device.InstallSourceKind::Other("unknown"),
        )
      }
    Some(ctx) => {
      let pkg = ctx.package_name()
      let pm = @AndroidContentPm.PackageManager::from_jobject(
        ctx.package_manager(),
      )
      let installer : String? = if @AndroidContentPm.PackageManager::get_install_source_info_available() {
        pm.get_install_source_info(pkg).installing_package_name() catch {
          _ => None
        }
      } else {
        pm.get_installer_package_name(pkg)
      }
      let mut installed = 0L
      let mut updated = 0L
      let pi = pm.get_package_info(pkg, 0) catch { _ => None }
      match pi {
        Some(p) => {
          installed = p.get_first_install_time()
          updated = p.get_last_update_time()
        }
        None => ()
      }
      @caps_device.InstallProvenance::new(
        source=pd_install_source(installer),
        installer_package=installer,
        installed_at_ms=installed,
        updated_at_ms=updated,
      )
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn disk_space(
  self,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::disk_space(self.mem)
      } else {
        @caps_device.DiskSpaceInfo::new()
      }
    Some(ctx) => {
      let stat = @AndroidOs.StatFs::new(ctx.files_dir().path())
      @caps_device.DiskSpaceInfo::new(
        total_bytes=stat.total_bytes(),
        available_bytes=stat.available_bytes(),
        // Free blocks include space the system may reclaim (cache) on demand.
        opportunistic_bytes=stat.free_bytes(),
      )
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn device_identity(
  self,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::device_identity(self.mem)
      } else {
        @caps_device.DeviceIdentity::new()
      }
    Some(_) => {
      let maker = @AndroidOs.Build::get_manufacturer().unwrap_or("")
      let model = @AndroidOs.Build::get_model().unwrap_or("Android")
      let rel = @AndroidOs.Build_VERSION::get_release().unwrap_or("14")
      let sdk = @AndroidOs.Build_VERSION::get_sdk_int()
      @caps_device.DeviceIdentity::new(
        device_name=if maker == "" { model } else { "\{maker} \{model}" },
        device_model=model,
        os_version="Android \{rel} (API \{sdk})",
      )
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn open_app_settings(
  self,
) {
  match self.live_ctx() {
    None =>
      if self.headless {
        @caps_device.DeviceDriver::open_app_settings(self.mem)
      } else {
        false
      }
    Some(ctx) => {
      let uri = @AndroidNet.Uri::from_parts("package", ctx.package_name(), "")
      let intent = @AndroidContent.Intent::new_string_uri(
        @AndroidProvider.Settings_ACTION_APPLICATION_DETAILS_SETTINGS,
        uri,
      )
      ignore(intent.add_flags(@AndroidContent.Intent_FLAG_ACTIVITY_NEW_TASK))
      ctx.start_activity(intent)
      @JniRuntime.check_jni() catch {
        _ => return false
      }
      true
    }
  }
}

///|
fn AndroidDeviceDriver::live_activity(
  self : AndroidDeviceDriver,
) -> @AndroidApp.Activity? {
  if !pd_live(self.headless) {
    return None
  }
  match self.activity {
    Some(a) => Some(a)
    None => android_window_activity.val
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn hold_splash_screen(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::hold_splash_screen(self.mem)
  }
  self.splash_held = true
  true
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn hide_splash_screen(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::hide_splash_screen(self.mem)
  }
  self.splash_held = false
  true
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn is_splash_held(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::is_splash_held(self.mem)
  }
  self.splash_held
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn set_system_bars(
  self,
  spec,
) {
  if self.headless {
    return @caps_device.DeviceDriver::set_system_bars(self.mem, spec)
  }
  let act = match self.live_activity() {
    Some(a) => a
    None => return false
  }
  let win = act.window()
  match spec.status_bar_color_hex {
    Some(hex) if hex != "" => {
      let c = @AndroidGraphics.Color::parse_color(hex)
      let ok = try {
        @JniRuntime.check_jni()
        true
      } catch {
        _ => false
      }
      if ok {
        win.set_status_bar_color(c)
      }
    }
    _ => ()
  }
  match spec.nav_bar_color_hex {
    Some(hex) if hex != "" => {
      let c = @AndroidGraphics.Color::parse_color(hex)
      let ok = try {
        @JniRuntime.check_jni()
        true
      } catch {
        _ => false
      }
      if ok {
        win.set_navigation_bar_color(c)
      }
    }
    _ => ()
  }
  if !@AndroidView.Window::insets_controller_available() {
    return false
  }
  let ctrl = match (win.insets_controller() catch { _ => None }) {
    Some(c) => c
    None => return false
  }
  let status_type = @AndroidView.WindowInsets_Type::status_bars() catch {
    _ => return false
  }
  let nav_type = @AndroidView.WindowInsets_Type::navigation_bars() catch {
    _ => return false
  }
  if spec.hide_status_bar {
    ctrl.hide(status_type) catch {
      _ => return false
    }
  } else {
    ctrl.show(status_type) catch {
      _ => return false
    }
  }
  if spec.hide_navigation_bar {
    ctrl.hide(nav_type) catch {
      _ => return false
    }
  } else {
    ctrl.show(nav_type) catch {
      _ => return false
    }
  }
  let light_mask = @AndroidView.WindowInsetsController_APPEARANCE_LIGHT_STATUS_BARS |
    @AndroidView.WindowInsetsController_APPEARANCE_LIGHT_NAVIGATION_BARS
  let appearance = match spec.style {
    @caps_device.SystemBarStyle::DarkContent => light_mask
    @caps_device.SystemBarStyle::LightContent => 0
    @caps_device.SystemBarStyle::Auto => 0
  }
  ctrl.set_system_bars_appearance(appearance, light_mask) catch {
    _ => return false
  }
  self.current_bars = spec
  true
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn system_bars(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::system_bars(self.mem)
  }
  self.current_bars
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn on_user_screenshot(
  self,
  cb,
) {
  if self.headless {
    return @caps_device.DeviceDriver::on_user_screenshot(self.mem, cb)
  }
  let act = match self.live_activity() {
    Some(a) => a
    None => return -1
  }
  if @AndroidOs.Build_VERSION::get_sdk_int() < 34 ||
    !@AndroidApp.Activity::register_screen_capture_callback_available() {
    return -1
  }
  let executor = match (act.main_executor() catch { _ => None }) {
    Some(e) => e
    None => return -1
  }
  let jcb = @AndroidApp.Activity_ScreenCaptureCallback::implement(fn() {
    cb(@caps_device.ScreenshotEvent::new(timestamp_ms=0L, display_id=0))
  }) catch {
    _ => return -1
  }
  act.register_screen_capture_callback(executor, jcb) catch {
    _ => return -1
  }
  let id = self.next_screenshot_id
  self.next_screenshot_id += 1
  self.screenshot_callbacks[id] = jcb
  id
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn off_user_screenshot(
  self,
  id,
) {
  if self.headless {
    return @caps_device.DeviceDriver::off_user_screenshot(self.mem, id)
  }
  match self.screenshot_callbacks.get(id) {
    None => false
    Some(jcb) => {
      ignore(self.screenshot_callbacks.remove(id))
      match self.live_activity() {
        Some(act) if @AndroidApp.Activity::unregister_screen_capture_callback_available() =>
          act.unregister_screen_capture_callback(jcb) catch {
            _ => ()
          }
        _ => ()
      }
      true
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn fold_info(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::fold_info(self.mem)
  }
  // Honest flat posture for non-foldable devices (or when no foldable
  // WindowLayoutInfo stream is attached).
  @caps_device.FoldFeatureInfo::flat()
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn on_fold_change(
  self,
  cb,
) {
  if self.headless {
    return @caps_device.DeviceDriver::on_fold_change(self.mem, cb)
  }
  match self.live_activity() {
    None => -1
    Some(_) => {
      let id = self.next_fold_id
      self.next_fold_id += 1
      self.fold_listeners[id] = cb
      id
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn off_fold_change(
  self,
  id,
) {
  if self.headless {
    return @caps_device.DeviceDriver::off_fold_change(self.mem, id)
  }
  match self.fold_listeners.get(id) {
    Some(_) => {
      ignore(self.fold_listeners.remove(id))
      true
    }
    None => false
  }
}

///|
/// Delivers a normalized rotary crown event to registered `on_rotary_crown`
/// listeners (both live Wear OS and headless mode).
pub fn AndroidDeviceDriver::dispatch_rotary_crown(
  self : AndroidDeviceDriver,
  ev : @caps_device.RotaryCrownEvent,
) -> Unit {
  if self.headless {
    self.mem.emit_rotary_crown(ev)
    return
  }
  self.rotary_listeners.each(fn(_id, cb) { cb(ev) })
}

///|
/// Converts a live Android `MotionEvent` from `InputDevice.SOURCE_ROTARY_ENCODER`
/// and dispatches it to registered `on_rotary_crown` listeners.
pub fn AndroidDeviceDriver::dispatch_rotary_motion_event(
  self : AndroidDeviceDriver,
  event : @AndroidView.MotionEvent,
  dt_ms~ : Int64 = 16L,
) -> Bool {
  let ctx_opt = resolve_android_context(self.context, self.activity)
  match rotary_crown_event_from_motion_event(event, context=ctx_opt, dt_ms~) {
    Some(ev) => {
      self.dispatch_rotary_crown(ev)
      true
    }
    None => false
  }
}

///|
/// Updates Wear OS always-on ambient mode state (computing OLED burn-in pixel
/// shift offsets via `@caps_device.compute_burn_in_pixel_offset`) and notifies
/// registered `on_ambient_change` listeners.
pub fn AndroidDeviceDriver::set_ambient_mode(
  self : AndroidDeviceDriver,
  active : Bool,
  low_bit_ambient~ : Bool = false,
  burn_in_protection~ : Bool = true,
  max_burn_in_offset_px~ : Double = 10.0,
) -> @caps_device.AmbientDisplayState {
  let (ox, oy) = if active && burn_in_protection {
    let off = @caps_device.compute_burn_in_pixel_offset(
      self.burn_in_tick,
      max_burn_in_offset_px,
    )
    self.burn_in_tick += 1
    off
  } else {
    (0.0, 0.0)
  }
  let state = @caps_device.AmbientDisplayState::new(
    active~,
    low_bit_ambient~,
    burn_in_protection~,
    burn_in_offset_x=ox,
    burn_in_offset_y=oy,
  )
  if self.headless {
    self.mem.set_ambient_state(state)
    return state
  }
  self.current_ambient = state
  self.ambient_listeners.each(fn(_id, cb) { cb(state) })
  state
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn form_factor(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::form_factor(self.mem)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if is_wear_os(context=ctx_opt) {
    @caps_device.DeviceFormFactor::Watch
  } else if is_android_tv(context=ctx_opt) {
    @caps_device.DeviceFormFactor::Tv
  } else if is_android_tablet(context=ctx_opt) {
    @caps_device.DeviceFormFactor::Tablet
  } else {
    @caps_device.DeviceFormFactor::Phone
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn safe_area_insets(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::safe_area_insets(self.mem)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  let (w, h) = android_screen_dimensions_px(context=ctx_opt)
  let base = if is_wear_os(context=ctx_opt) &&
    is_round_watch_screen(context=ctx_opt) {
    compute_round_watch_safe_insets(w, h)
  } else if is_android_tv(context=ctx_opt) {
    compute_tv_overscan_insets(w, h)
  } else {
    @caps_device.SafeAreaInsets::zero()
  }
  match self.live_window_insets {
    Some(get_insets) => {
      let (t, r, b, l) = get_insets()
      @caps_device.SafeAreaInsets::new(
        top=t.max(base.top),
        right=r.max(base.right),
        bottom=b.max(base.bottom),
        left=l.max(base.left),
        is_round_display=base.is_round_display,
      )
    }
    None => base
  }
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn ambient_state(
  self,
) {
  if self.headless {
    return @caps_device.DeviceDriver::ambient_state(self.mem)
  }
  self.current_ambient
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn on_rotary_crown(
  self,
  cb,
) {
  if self.headless {
    return @caps_device.DeviceDriver::on_rotary_crown(self.mem, cb)
  }
  let id = self.next_rotary_id
  self.next_rotary_id += 1
  self.rotary_listeners[id] = cb
  id
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn off_rotary_crown(
  self,
  id,
) {
  if self.headless {
    @caps_device.DeviceDriver::off_rotary_crown(self.mem, id)
    return
  }
  ignore(self.rotary_listeners.remove(id))
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn on_ambient_change(
  self,
  cb,
) {
  if self.headless {
    return @caps_device.DeviceDriver::on_ambient_change(self.mem, cb)
  }
  let id = self.next_ambient_id
  self.next_ambient_id += 1
  self.ambient_listeners[id] = cb
  id
}

///|
pub impl @caps_device.DeviceDriver for AndroidDeviceDriver with fn off_ambient_change(
  self,
  id,
) {
  if self.headless {
    @caps_device.DeviceDriver::off_ambient_change(self.mem, id)
    return
  }
  ignore(self.ambient_listeners.remove(id))
}

// ============================================================================
// 4. AndroidPrintPdfDriver
// ============================================================================

///|
let android_print_handler : Ref[
  ((
    @AndroidContent.Context,
    @caps_print_pdf.PrintJobSpec,
    @caps_print_pdf.PrintContent,
  ) -> @caps_print_pdf.PrintResult)?,
] = { val: None, }

///|
/// Registers the `PrintManager.print` bridge (builds a `PrintDocumentAdapter`
/// for the content). Pass `None` to detach.
pub fn set_android_print_handler(
  handler : ((
    @AndroidContent.Context,
    @caps_print_pdf.PrintJobSpec,
    @caps_print_pdf.PrintContent,
  ) -> @caps_print_pdf.PrintResult)?,
) -> Unit {
  android_print_handler.val = handler
}

///|
/// Android print / PDF driver. `PdfBytes` content is validated with the pure
/// `inspect_pdf_bytes` parser before hand-off to `PrintManager`.
