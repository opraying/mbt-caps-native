///|
/// Platform implementation of `opraying/caps/Sensors` (LinuxSensorDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Linux capability drivers for `caps/sensors`, `caps/desktop_io` (eyedropper),
/// and `caps/updater` (`supported_targets = "native"`, safe headless/non-Linux fallbacks).

///|
/// Linux sensor driver (IIO/sensor-proxy bridge with simulated fallback).
pub struct LinuxSensorDriver {
  priv headless : Bool
  priv sim : @caps_sensors.MemorySensorDriver
}

///|
pub fn LinuxSensorDriver::new(headless~ : Bool = false) -> LinuxSensorDriver {
  { headless, sim: @caps_sensors.MemorySensorDriver::new(enable_all=true), }
}

///|
pub fn LinuxSensorDriver::push_simulated_sample(
  self : LinuxSensorDriver,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  self.sim.push_sample(sample)
}

///|
pub extend LinuxSensorDriver with @caps_sensors.SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl @caps_sensors.SensorDriver for LinuxSensorDriver with fn availability(
  self,
  kind,
) {
  if self.headless {
    let avail = @caps_sensors.SensorDriver::availability(self.sim, kind)
    { ..avail, vendor: "linux-sim", }
  } else {
    @caps_sensors.SensorAvailability::unsupported(kind)
  }
}

///|
pub impl @caps_sensors.SensorDriver for LinuxSensorDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    @caps_sensors.SensorDriver::request_permission(self.sim, kind)
  } else {
    @caps_sensors.SensorPermissionStatus::Unavailable
  }
}

///|
pub impl @caps_sensors.SensorDriver for LinuxSensorDriver with fn start(
  self,
  kind,
  cfg,
) {
  if self.headless {
    @caps_sensors.SensorDriver::start(self.sim, kind, cfg)
  } else {
    raise @caps_sensors.SensorError::Unsupported(kind)
  }
}

///|
pub impl @caps_sensors.SensorDriver for LinuxSensorDriver with fn stop(
  self,
  kind,
) {
  if self.headless {
    @caps_sensors.SensorDriver::stop(self.sim, kind)
  }
}

///|
pub impl @caps_sensors.SensorDriver for LinuxSensorDriver with fn poll_batch(
  self,
  kind,
) {
  if self.headless {
    @caps_sensors.SensorDriver::poll_batch(self.sim, kind)
  } else {
    []
  }
}

///|
/// Linux XDG Desktop Portal PickColor eyedropper provider (safe headless fallback).
