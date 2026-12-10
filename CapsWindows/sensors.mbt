///|
/// Platform implementation of `opraying/caps/Sensors` (WindowsSensorDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Windows capability drivers for `caps/sensors`, `caps/desktop_io` (eyedropper),
/// and `caps/updater` (`supported_targets = "native"`, safe off-Windows/headless fallbacks).

///|
/// Windows sensor driver (Windows.Devices.Sensors bridge with simulated fallback).
pub struct WindowsSensorDriver {
  priv headless : Bool
  priv sim : @caps_sensors.MemorySensorDriver
}

///|
pub fn WindowsSensorDriver::new(
  headless~ : Bool = false,
) -> WindowsSensorDriver {
  { headless, sim: @caps_sensors.MemorySensorDriver::new(enable_all=true), }
}

///|
pub fn WindowsSensorDriver::push_simulated_sample(
  self : WindowsSensorDriver,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  self.sim.push_sample(sample)
}

///|
pub extend WindowsSensorDriver with @caps_sensors.SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl @caps_sensors.SensorDriver for WindowsSensorDriver with fn availability(
  self,
  kind,
) {
  if self.headless {
    let avail = @caps_sensors.SensorDriver::availability(self.sim, kind)
    { ..avail, vendor: "win32-sim", }
  } else {
    @caps_sensors.SensorAvailability::unsupported(kind)
  }
}

///|
pub impl @caps_sensors.SensorDriver for WindowsSensorDriver with fn request_permission(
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
pub impl @caps_sensors.SensorDriver for WindowsSensorDriver with fn start(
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
pub impl @caps_sensors.SensorDriver for WindowsSensorDriver with fn stop(
  self,
  kind,
) {
  if self.headless {
    @caps_sensors.SensorDriver::stop(self.sim, kind)
  }
}

///|
pub impl @caps_sensors.SensorDriver for WindowsSensorDriver with fn poll_batch(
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
/// Windows screen eyedropper provider (safe off-Windows / headless fallback).
