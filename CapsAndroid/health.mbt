///|
/// Platform implementation of `opraying/caps/Health` (AndroidHealthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidHealthDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_health.MemoryHealthDriver
}

///|
pub fn AndroidHealthDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidHealthDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_health.MemoryHealthDriver::new(
      available=true,
      auto_grant_permissions=true,
      enforce_permissions=false,
    ),
  }
}

///|
fn AndroidHealthDriver::live_ctx(
  self : AndroidHealthDriver,
) -> @AndroidContent.Context? {
  if pd_live(self.headless) {
    resolve_android_context(self.context, self.activity)
  } else {
    None
  }
}

///|
fn AndroidHealthDriver::has_sensor(
  self : AndroidHealthDriver,
  feature : String,
) -> Bool {
  match self.live_ctx() {
    None => true
    Some(ctx) => pd_has_feature(ctx, feature)
  }
}

///|
pub fn AndroidHealthDriver::feed_steps(
  self : AndroidHealthDriver,
  sample : @caps_health.StepWindowSample,
) -> Int32 {
  self.mem.emit_steps(sample)
}

///|
pub fn AndroidHealthDriver::feed_pressure(
  self : AndroidHealthDriver,
  sample : @caps_health.BarometerSample,
) -> Int32 {
  self.mem.emit_pressure(sample)
}

///|
pub fn AndroidHealthDriver::feed_activity(
  self : AndroidHealthDriver,
  kind : @caps_health.MotionActivityKind,
) -> Int32 {
  self.mem.emit_activity(kind)
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn is_available(
  self,
) {
  if self.headless {
    return @caps_health.HealthDriver::is_available(self.mem)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if is_wear_os(context=ctx_opt) {
    // Health Connect is unavailable on Wear OS (apps must use Wear Health Services).
    return match self.live_ctx() {
      None => false
      Some(ctx) =>
        pd_has_feature(ctx, "android.hardware.sensor.stepcounter") ||
        pd_has_feature(ctx, "android.hardware.sensor.barometer")
    }
  }
  match self.live_ctx() {
    None => false
    Some(ctx) =>
      android_health_provider.val is Some(_) ||
      pd_has_feature(ctx, "android.hardware.sensor.stepcounter") ||
      pd_has_feature(ctx, "android.hardware.sensor.barometer") ||
      android_is_package_installed(ctx, "com.google.android.apps.healthdata")
  }
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  if self.headless {
    return @caps_health.HealthDriver::request_permissions(self.mem, kinds, mode)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if is_wear_os(context=ctx_opt) {
    return Err("Health Connect is unavailable on Wear OS; use Health Services")
  }
  match self.live_ctx() {
    None => Err("Android Health Connect requires Android JNI runtime")
    Some(_) =>
      match android_health_provider.val {
        Some(p) => (p.request_permissions)(kinds, mode)
        None => Err("health_provider_not_registered")
      }
  }
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn query_samples(
  self,
  kind,
  start_ms,
  end_ms,
) {
  if self.headless {
    return @caps_health.HealthDriver::query_samples(
      self.mem,
      kind,
      start_ms,
      end_ms,
    )
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if is_wear_os(context=ctx_opt) {
    return Err("Health Connect is unavailable on Wear OS; use Health Services")
  }
  match self.live_ctx() {
    None => Err("Android Health Connect requires Android JNI runtime")
    Some(_) =>
      match android_health_provider.val {
        Some(p) => (p.query_samples)(kind, start_ms, end_ms)
        None => Err("health_provider_not_registered")
      }
  }
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn write_sample(
  self,
  sample,
) {
  if self.headless {
    return @caps_health.HealthDriver::write_sample(self.mem, sample)
  }
  let ctx_opt = resolve_android_context(self.context, self.activity)
  if is_wear_os(context=ctx_opt) {
    return Err("Health Connect is unavailable on Wear OS; use Health Services")
  }
  match self.live_ctx() {
    None => Err("Android Health Connect requires Android JNI runtime")
    Some(_) =>
      match android_health_provider.val {
        Some(p) => (p.write_sample)(sample)
        None => Err("health_provider_not_registered")
      }
  }
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn watch_steps(
  self,
  cb,
) {
  if self.headless {
    if !self.has_sensor("android.hardware.sensor.stepcounter") {
      return Err("sensor_unavailable: TYPE_STEP_COUNTER")
    }
    return @caps_health.HealthDriver::watch_steps(self.mem, cb)
  }
  Err("Android SensorManager live step watch is not yet bound")
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn watch_activity(
  self,
  cb,
) {
  if self.headless {
    if !self.has_sensor("android.hardware.sensor.stepcounter") {
      return Err("sensor_unavailable: activity recognition")
    }
    return @caps_health.HealthDriver::watch_activity(self.mem, cb)
  }
  Err("Android activity recognition watch is not yet bound")
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  if self.headless {
    if !self.has_sensor("android.hardware.sensor.barometer") {
      return Err("sensor_unavailable: TYPE_PRESSURE")
    }
    return @caps_health.HealthDriver::watch_pressure(self.mem, cb)
  }
  Err("Android SensorManager barometer watch is not yet bound")
}

///|
pub impl @caps_health.HealthDriver for AndroidHealthDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    @caps_health.HealthDriver::stop_watch(self.mem, id)
  } else {
    false
  }
}

// ============================================================================
// 3. AndroidDeviceDriver
// ============================================================================

///|
fn pd_orientation_code(lock : @caps_device.OrientationLock) -> Int32 {
  match lock {
    Unspecified => @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_UNSPECIFIED
    Portrait => @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_PORTRAIT
    PortraitUpsideDown =>
      @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_REVERSE_PORTRAIT
    Landscape =>
      @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_SENSOR_LANDSCAPE
    LandscapeLeft => @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_LANDSCAPE
    LandscapeRight =>
      @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_REVERSE_LANDSCAPE
    All => @AndroidContentPm.ActivityInfo_SCREEN_ORIENTATION_FULL_USER
  }
}

///|
fn pd_install_source(installer : String?) -> @caps_device.InstallSourceKind {
  match installer {
    None => SideLoaded
    Some("com.android.vending") => PlayStore
    Some("com.google.android.packageinstaller")
    | Some("com.android.packageinstaller") => SideLoaded
    Some("com.android.shell") => Development
    Some(other) => Other(other)
  }
}

///|
/// Android device driver. Alternate launcher icons are `<activity-alias>`
/// components registered with `register_icon_alias` (the main launcher
/// component is `default_component`).
