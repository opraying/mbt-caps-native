///|
/// Shared Apple-family `CoreMotion` sensor driver (`CMMotionManager`,
/// `CMAltimeter`, `CMPedometer`) implementing `opraying/caps/Sensors` for iOS,
/// watchOS, and macOS (reporting honest `Unsupported` on hardware without IMU).

///|
pub struct AppleMotionSensorDriver {
  headless : Bool
  mem : @caps_sensors.MemorySensorDriver
  fb : &@caps_sensors.SensorDriver
  mut motion_mgr : @CoreMotion.CMMotionManager?
  mut altimeter : @CoreMotion.CMAltimeter?
  mut pedometer : @CoreMotion.CMPedometer?
  active : Map[String, Bool]
  buffers : Map[String, Array[@caps_sensors.SensorSample]]
}

///|
pub fn AppleMotionSensorDriver::new(
  headless~ : Bool = false,
) -> AppleMotionSensorDriver {
  let mem = @caps_sensors.MemorySensorDriver::new(enable_all=true)
  {
    headless,
    mem,
    fb: mem,
    motion_mgr: None,
    altimeter: None,
    pedometer: None,
    active: Map([]),
    buffers: Map([]),
  }
}

///|
pub fn AppleMotionSensorDriver::fallback(
  self : AppleMotionSensorDriver,
) -> @caps_sensors.MemorySensorDriver {
  self.mem
}

///|
fn AppleMotionSensorDriver::ensure_motion(
  self : AppleMotionSensorDriver,
) -> @CoreMotion.CMMotionManager? {
  if @CoreMotion.CMMotionManager::static_class() is None {
    return None
  }
  match self.motion_mgr {
    Some(m) => Some(m)
    None => {
      let m = @CoreMotion.CMMotionManager::new()
      self.motion_mgr = Some(m)
      Some(m)
    }
  }
}

///|
fn AppleMotionSensorDriver::kind_supported_native(
  self : AppleMotionSensorDriver,
  kind : @caps_sensors.SensorKind,
) -> Bool {
  match kind {
    Accelerometer =>
      match self.ensure_motion() {
        Some(m) => m.is_accelerometer_available()
        None => false
      }
    Gyroscope =>
      match self.ensure_motion() {
        Some(m) => m.is_gyro_available()
        None => false
      }
    Magnetometer =>
      match self.ensure_motion() {
        Some(m) => m.is_magnetometer_available()
        None => false
      }
    Orientation =>
      match self.ensure_motion() {
        Some(m) => m.is_device_motion_available()
        None => false
      }
    Barometer =>
      @CoreMotion.CMAltimeter::static_class() is Some(_) &&
      @CoreMotion.CMAltimeter::is_relative_altitude_available()
    Pedometer =>
      @CoreMotion.CMPedometer::static_class() is Some(_) &&
      @CoreMotion.CMPedometer::is_step_counting_available()
    AmbientLight | Proximity => false
  }
}

///|
fn AppleMotionSensorDriver::push_sample(
  self : AppleMotionSensorDriver,
  key : String,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  let buf = match self.buffers.get(key) {
    Some(b) => b
    None => {
      let b : Array[@caps_sensors.SensorSample] = []
      self.buffers.set(key, b)
      b
    }
  }
  while buf.length() >= 64 {
    ignore(buf.remove(0))
  }
  buf.push(sample)
}

///|
fn apple_sensor_now_ms() -> Int64 {
  (@Foundation.NSDate::date().time_interval_since1970() * 1000.0).to_int64()
}

///|
pub impl @caps_sensors.SensorDriver for AppleMotionSensorDriver with fn availability(
  self,
  kind,
) {
  if self.headless {
    return self.fb.availability(kind)
  }
  if !self.kind_supported_native(kind) {
    return @caps_sensors.SensorAvailability::unsupported(kind)
  }
  {
    kind,
    supported: true,
    permission: if apple_has_app_bundle() {
      Granted
    } else {
      NotDetermined
    },
    min_delay_ms: 10,
    max_rate_hz: 100.0,
    vendor: "Apple CoreMotion",
  }
}

///|
pub impl @caps_sensors.SensorDriver for AppleMotionSensorDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    return self.fb.request_permission(kind)
  }
  if !self.kind_supported_native(kind) {
    return Unavailable
  }
  if apple_has_app_bundle() {
    Granted
  } else {
    Denied
  }
}

///|
pub impl @caps_sensors.SensorDriver for AppleMotionSensorDriver with fn start(
  self,
  kind,
  cfg,
) {
  if self.headless {
    self.fb.start(kind, cfg)
    return
  }
  @caps_sensors.validate_sampling_config(cfg)
  if !self.kind_supported_native(kind) {
    raise @caps_sensors.SensorError::Unsupported(kind)
  }
  let key = kind.wire_name()
  if self.active.get(key) == Some(true) {
    raise @caps_sensors.SensorError::AlreadyActive(kind)
  }
  let interval = if cfg.rate_hz > 0.0 { 1.0 / cfg.rate_hz } else { 0.02 }
  match kind {
    Accelerometer =>
      match self.ensure_motion() {
        Some(m) => {
          m.set_accelerometer_update_interval(interval)
          m.start_accelerometer_updates()
        }
        None => raise @caps_sensors.SensorError::Unsupported(kind)
      }
    Gyroscope =>
      match self.ensure_motion() {
        Some(m) => {
          m.set_gyro_update_interval(interval)
          m.start_gyro_updates()
        }
        None => raise @caps_sensors.SensorError::Unsupported(kind)
      }
    Magnetometer =>
      match self.ensure_motion() {
        Some(m) => {
          m.set_magnetometer_update_interval(interval)
          m.start_magnetometer_updates()
        }
        None => raise @caps_sensors.SensorError::Unsupported(kind)
      }
    Orientation =>
      match self.ensure_motion() {
        Some(m) => {
          m.set_device_motion_update_interval(interval)
          m.start_device_motion_updates()
        }
        None => raise @caps_sensors.SensorError::Unsupported(kind)
      }
    Barometer => {
      let alt = match self.altimeter {
        Some(a) => a
        None => {
          let a = @CoreMotion.CMAltimeter::new()
          self.altimeter = Some(a)
          a
        }
      }
      alt.start_relative_altitude_updates_to_queue(
        @Foundation.NSOperationQueue::main_queue(),
        with_handler=fn(data_opt, _err) {
          match data_opt {
            Some(d) =>
              self.push_sample(key, {
                kind,
                reading: ScalarSample(
                  value=d.pressure().double_value() * 1000.0,
                  unit="Pa",
                  timestamp_ms=apple_sensor_now_ms(),
                ),
                accuracy: 2,
              })
            None => ()
          }
        },
      )
    }
    Pedometer => {
      let pedo = match self.pedometer {
        Some(p) => p
        None => {
          let p = @CoreMotion.CMPedometer::new()
          self.pedometer = Some(p)
          p
        }
      }
      pedo.start_pedometer_updates_from_date(@Foundation.NSDate::date(), with_handler=fn(
        data_opt,
        _err,
      ) {
        match data_opt {
          Some(d) =>
            self.push_sample(key, {
              kind,
              reading: PedometerSample(
                steps=d.number_of_steps().double_value().to_int64(),
                distance_m=d.distance().map(fn(n) { n.double_value() }),
                floors_ascended=d
                  .floors_ascended()
                  .map(fn(n) { n.double_value().to_int() }),
                timestamp_ms=apple_sensor_now_ms(),
              ),
              accuracy: 2,
            })
          None => ()
        }
      })
    }
    AmbientLight | Proximity =>
      raise @caps_sensors.SensorError::Unsupported(kind)
  }
  self.active.set(key, true)
}

///|
pub impl @caps_sensors.SensorDriver for AppleMotionSensorDriver with fn stop(
  self,
  kind,
) {
  if self.headless {
    self.fb.stop(kind)
    return
  }
  let key = kind.wire_name()
  self.active.remove(key)
  match kind {
    Accelerometer =>
      match self.motion_mgr {
        Some(m) => m.stop_accelerometer_updates()
        None => ()
      }
    Gyroscope =>
      match self.motion_mgr {
        Some(m) => m.stop_gyro_updates()
        None => ()
      }
    Magnetometer =>
      match self.motion_mgr {
        Some(m) => m.stop_magnetometer_updates()
        None => ()
      }
    Orientation =>
      match self.motion_mgr {
        Some(m) => m.stop_device_motion_updates()
        None => ()
      }
    Barometer =>
      match self.altimeter {
        Some(a) => a.stop_relative_altitude_updates()
        None => ()
      }
    Pedometer =>
      match self.pedometer {
        Some(p) => p.stop_pedometer_updates()
        None => ()
      }
    AmbientLight | Proximity => ()
  }
}

///|
pub impl @caps_sensors.SensorDriver for AppleMotionSensorDriver with fn poll_batch(
  self,
  kind,
) {
  if self.headless {
    return self.fb.poll_batch(kind)
  }
  let key = kind.wire_name()
  let out : Array[@caps_sensors.SensorSample] = match self.buffers.get(key) {
    Some(buf) => {
      let copy = buf.copy()
      buf.clear()
      copy
    }
    None => []
  }
  if self.active.get(key) != Some(true) {
    return out
  }
  let ts = apple_sensor_now_ms()
  match (kind, self.motion_mgr) {
    (Accelerometer, Some(m)) =>
      match m.accelerometer_data() {
        Some(d) => {
          let (x, y, z) = d.acceleration()
          out.push({
            kind,
            reading: Vec3Sample(x~, y~, z~, timestamp_ms=ts),
            accuracy: 2,
          })
        }
        None => ()
      }
    (Gyroscope, Some(m)) =>
      match m.gyro_data() {
        Some(d) => {
          let (x, y, z) = d.rotation_rate()
          out.push({
            kind,
            reading: Vec3Sample(x~, y~, z~, timestamp_ms=ts),
            accuracy: 2,
          })
        }
        None => ()
      }
    (Magnetometer, Some(m)) =>
      match m.magnetometer_data() {
        Some(d) => {
          let (x, y, z) = d.magnetic_field()
          out.push({
            kind,
            reading: Vec3Sample(x~, y~, z~, timestamp_ms=ts),
            accuracy: 2,
          })
        }
        None => ()
      }
    (Orientation, Some(m)) =>
      match m.device_motion() {
        Some(dm) => {
          let att = dm.attitude()
          let rad2deg = 180.0 / @math.PI
          out.push({
            kind,
            reading: OrientationSample(
              heading_deg=att.yaw() * rad2deg,
              pitch_deg=att.pitch() * rad2deg,
              roll_deg=att.roll() * rad2deg,
              accuracy_deg=2.0,
              timestamp_ms=ts,
            ),
            accuracy: 2,
          })
        }
        None => ()
      }
    _ => ()
  }
  out
}
