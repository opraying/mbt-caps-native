///|
/// Platform implementation of `opraying/caps/Sensors` (AndroidSensorDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Android capability drivers for `caps/sensors`, `caps/desktop_io` (eyedropper),
/// and `caps/updater` (`supported_targets = "native"`).

///|
/// Android NDK `ASensorManager` / `ASensorEventQueue` driver with host-safe
/// simulated fallback.
pub struct AndroidSensorDriver {
  priv headless : Bool
  priv sim : @caps_sensors.MemorySensorDriver
  priv streams : Map[String, @JniRuntime.SensorStream]
}

///|
pub fn AndroidSensorDriver::new(
  headless~ : Bool = false,
) -> AndroidSensorDriver {
  {
    headless,
    sim: @caps_sensors.MemorySensorDriver::new(enable_all=true),
    streams: {},
  }
}

///|
fn sensor_kind_to_ndk_type(kind : @caps_sensors.SensorKind) -> Int32 {
  match kind {
    Accelerometer => @JniRuntime.SENSOR_TYPE_ACCELEROMETER
    Magnetometer => @JniRuntime.SENSOR_TYPE_MAGNETIC_FIELD
    Orientation => 3 // ASENSOR_TYPE_ORIENTATION
    Gyroscope => @JniRuntime.SENSOR_TYPE_GYROSCOPE
    AmbientLight => @JniRuntime.SENSOR_TYPE_LIGHT
    Barometer => 6 // ASENSOR_TYPE_PRESSURE
    Proximity => @JniRuntime.SENSOR_TYPE_PROXIMITY
    Pedometer => @JniRuntime.SENSOR_TYPE_STEP_COUNTER
  }
}

///|
fn ndk_event_to_sensor_sample(
  kind : @caps_sensors.SensorKind,
  ev : @JniRuntime.SensorEventSample,
) -> @caps_sensors.SensorSample {
  let ts_ms = ev.timestamp_ns / 1_000_000L
  let reading : @caps_sensors.SensorReading = match kind {
    Accelerometer | Gyroscope | Magnetometer =>
      Vec3Sample(
        x=ev.x.to_double(),
        y=ev.y.to_double(),
        z=ev.z.to_double(),
        timestamp_ms=ts_ms,
      )
    Barometer =>
      ScalarSample(value=ev.x.to_double(), unit="hPa", timestamp_ms=ts_ms)
    AmbientLight =>
      ScalarSample(value=ev.x.to_double(), unit="lux", timestamp_ms=ts_ms)
    Proximity =>
      ScalarSample(value=ev.x.to_double(), unit="cm", timestamp_ms=ts_ms)
    Orientation =>
      OrientationSample(
        heading_deg=ev.x.to_double(),
        pitch_deg=ev.y.to_double(),
        roll_deg=ev.z.to_double(),
        accuracy_deg=0.0,
        timestamp_ms=ts_ms,
      )
    Pedometer =>
      PedometerSample(
        steps=ev.x.to_double().round().to_int64(),
        distance_m=None,
        floors_ascended=None,
        timestamp_ms=ts_ms,
      )
  }
  { kind, reading, accuracy: ev.accuracy, }
}

///|
pub fn AndroidSensorDriver::push_simulated_sample(
  self : AndroidSensorDriver,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  self.sim.push_sample(sample)
}

///|
pub extend AndroidSensorDriver with @caps_sensors.SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl @caps_sensors.SensorDriver for AndroidSensorDriver with fn availability(
  self,
  kind,
) {
  if self.headless {
    let avail = @caps_sensors.SensorDriver::availability(self.sim, kind)
    return { ..avail, vendor: "android-sim", }
  }
  if !@JniRuntime.is_android() {
    return @caps_sensors.SensorAvailability::unsupported(kind)
  }
  let supported = @JniRuntime.sensor_available(sensor_kind_to_ndk_type(kind))
  {
    kind,
    supported,
    permission: if supported {
      @caps_sensors.Granted
    } else {
      @caps_sensors.Unavailable
    },
    min_delay_ms: 10,
    max_rate_hz: 100.0,
    vendor: "android-ndk-asensormanager",
  }
}

///|
pub impl @caps_sensors.SensorDriver for AndroidSensorDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    return @caps_sensors.SensorDriver::request_permission(self.sim, kind)
  }
  if !@JniRuntime.is_android() {
    return @caps_sensors.Unavailable
  }
  if @JniRuntime.sensor_available(sensor_kind_to_ndk_type(kind)) {
    @caps_sensors.Granted
  } else {
    @caps_sensors.Unavailable
  }
}

///|
pub impl @caps_sensors.SensorDriver for AndroidSensorDriver with fn start(
  self,
  kind,
  cfg,
) {
  if self.headless {
    @caps_sensors.SensorDriver::start(self.sim, kind, cfg)
    return
  }
  if !@JniRuntime.is_android() {
    raise @caps_sensors.Unsupported(kind)
  }
  @caps_sensors.validate_sampling_config(cfg)
  let ndk_type = sensor_kind_to_ndk_type(kind)
  if !@JniRuntime.sensor_available(ndk_type) {
    raise @caps_sensors.Unsupported(kind)
  }
  let key = kind.wire_name()
  match self.streams.get(key) {
    Some(old) => {
      old.close()
      self.streams.remove(key)
    }
    None => ()
  }
  let period_us = if cfg.rate_hz > 0.0 {
    (1_000_000.0 / cfg.rate_hz).round().to_int().max(1000)
  } else {
    20000
  }
  let stream = @JniRuntime.SensorStream::open(
    ndk_type,
    sampling_period_us=period_us,
  ) catch {
    err =>
      raise @caps_sensors.DriverError("NDK SensorStream::open failed: \{err}")
  }
  self.streams[key] = stream
}

///|
pub impl @caps_sensors.SensorDriver for AndroidSensorDriver with fn stop(
  self,
  kind,
) {
  if self.headless {
    @caps_sensors.SensorDriver::stop(self.sim, kind)
    return
  }
  if !@JniRuntime.is_android() {
    return
  }
  let key = kind.wire_name()
  match self.streams.get(key) {
    Some(stream) => {
      stream.close()
      self.streams.remove(key)
    }
    None => ()
  }
}

///|
pub impl @caps_sensors.SensorDriver for AndroidSensorDriver with fn poll_batch(
  self,
  kind,
) {
  if self.headless {
    return @caps_sensors.SensorDriver::poll_batch(self.sim, kind)
  }
  if !@JniRuntime.is_android() {
    return []
  }
  let key = kind.wire_name()
  match self.streams.get(key) {
    Some(stream) => {
      let raw = stream.poll_events(max_events=32)
      let out : Array[@caps_sensors.SensorSample] = Array(capacity=raw.length())
      for ev in raw {
        out.push(ndk_event_to_sensor_sample(kind, ev))
      }
      out
    }
    None => []
  }
}

///|
pub fn android_eyedropper_provider() -> @caps_desktop_io.NoopEyedropperProvider {
  @caps_desktop_io.NoopEyedropperProvider::new(
    reason="screen color sampler unavailable on Android",
  )
}

///|
/// Google Play Store compliance guard for Android OTA updates:
/// ONLY Hermes bytecode / JS bundles (`.jsbundle`, `.hbc`) may be staged
/// and loaded dynamically. Native libraries (`.so`), Dalvik bytecode (`.dex`,
/// `.jar`), and packages (`.apk`, `.aab`) are strictly rejected.
pub fn is_allowed_android_ota_url(url : String) -> Bool {
  let lower = @caps_updater.ascii_lowercase(url)
  let mut end = lower.length()
  for i = 0; i < lower.length(); i = i + 1 {
    let c = lower[i]
    if c == '?' || c == '#' {
      end = i
      break
    }
  }
  let clean = lower[:end].to_owned()
  if clean.has_suffix(".dex") ||
    clean.has_suffix(".jar") ||
    clean.has_suffix(".so") ||
    clean.has_suffix(".apk") ||
    clean.has_suffix(".aab") ||
    clean.has_suffix(".zip") ||
    clean.has_suffix(".tar") ||
    clean.has_suffix(".gz") {
    return false
  }
  clean.has_suffix(".jsbundle") || clean.has_suffix(".hbc")
}

///|
/// Android JS-bundle-only OTA updater driver (`@caps_updater.UpdaterDriver`).
/// Verifies manifest signatures (Ed25519 via `@caps_updater.check_release`) and
/// SHA-256 checksums, rejects any native/DEX executable artifact, and atomically
/// stages verified `.jsbundle`/`.hbc` payloads into `<ota_dir>/current.jsbundle`.
