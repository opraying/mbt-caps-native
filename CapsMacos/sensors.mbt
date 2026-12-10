///|
/// Platform implementation of `opraying/caps/Sensors` (`MacosSensorDriver`) backed
/// by shared `@apple_common.AppleMotionSensorDriver` (reporting honest
/// `Unsupported` on Macs lacking CoreMotion IMU hardware).

///|
pub struct MacosSensorDriver {
  priv headless : Bool
  priv inner : @apple_common.AppleMotionSensorDriver
}

///|
pub fn MacosSensorDriver::new(headless~ : Bool = false) -> MacosSensorDriver {
  { headless, inner: @apple_common.AppleMotionSensorDriver::new(headless~), }
}

///|
pub fn MacosSensorDriver::push_simulated_sample(
  self : MacosSensorDriver,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  self.inner.fallback().push_sample(sample)
}

///|
pub extend MacosSensorDriver with @caps_sensors.SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl @caps_sensors.SensorDriver for MacosSensorDriver with fn availability(
  self,
  kind,
) {
  let avail = @caps_sensors.SensorDriver::availability(self.inner, kind)
  if self.headless {
    { ..avail, vendor: "macos-sim", }
  } else {
    avail
  }
}

///|
pub impl @caps_sensors.SensorDriver for MacosSensorDriver with fn request_permission(
  self,
  kind,
) {
  @caps_sensors.SensorDriver::request_permission(self.inner, kind)
}

///|
pub impl @caps_sensors.SensorDriver for MacosSensorDriver with fn start(
  self,
  kind,
  cfg,
) {
  @caps_sensors.SensorDriver::start(self.inner, kind, cfg)
}

///|
pub impl @caps_sensors.SensorDriver for MacosSensorDriver with fn stop(
  self,
  kind,
) {
  @caps_sensors.SensorDriver::stop(self.inner, kind)
}

///|
pub impl @caps_sensors.SensorDriver for MacosSensorDriver with fn poll_batch(
  self,
  kind,
) {
  @caps_sensors.SensorDriver::poll_batch(self.inner, kind)
}
