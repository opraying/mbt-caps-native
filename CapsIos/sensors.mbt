///|
/// Platform implementation of `opraying/caps/Sensors` (`IosSensorDriver`) backed by
/// shared `@apple_common.AppleMotionSensorDriver` (`CMMotionManager`,
/// `CMAltimeter`, `CMPedometer`), plus iOS eyedropper/updater helpers.

///|
pub struct IosSensorDriver {
  priv headless : Bool
  priv inner : @apple_common.AppleMotionSensorDriver
}

///|
pub fn IosSensorDriver::new(headless~ : Bool = false) -> IosSensorDriver {
  { headless, inner: @apple_common.AppleMotionSensorDriver::new(headless~), }
}

///|
pub fn IosSensorDriver::push_simulated_sample(
  self : IosSensorDriver,
  sample : @caps_sensors.SensorSample,
) -> Unit {
  self.inner.fallback().push_sample(sample)
}

///|
pub extend IosSensorDriver with @caps_sensors.SensorDriver::{
  availability,
  request_permission,
  start,
  stop,
  poll_batch,
}

///|
pub impl @caps_sensors.SensorDriver for IosSensorDriver with fn availability(
  self,
  kind,
) {
  let avail = @caps_sensors.SensorDriver::availability(self.inner, kind)
  if self.headless {
    { ..avail, vendor: "ios-sim", }
  } else {
    avail
  }
}

///|
pub impl @caps_sensors.SensorDriver for IosSensorDriver with fn request_permission(
  self,
  kind,
) {
  @caps_sensors.SensorDriver::request_permission(self.inner, kind)
}

///|
pub impl @caps_sensors.SensorDriver for IosSensorDriver with fn start(
  self,
  kind,
  cfg,
) {
  @caps_sensors.SensorDriver::start(self.inner, kind, cfg)
}

///|
pub impl @caps_sensors.SensorDriver for IosSensorDriver with fn stop(self, kind) {
  @caps_sensors.SensorDriver::stop(self.inner, kind)
}

///|
pub impl @caps_sensors.SensorDriver for IosSensorDriver with fn poll_batch(
  self,
  kind,
) {
  @caps_sensors.SensorDriver::poll_batch(self.inner, kind)
}

///|
pub fn ios_eyedropper_provider() -> @caps_desktop_io.NoopEyedropperProvider {
  @caps_desktop_io.NoopEyedropperProvider::new(
    reason="screen color sampler unavailable on iOS",
  )
}

///|
pub fn ios_updater_driver() -> @caps_updater.NoopUpdaterDriver {
  @caps_updater.NoopUpdaterDriver::new(platform=@caps_updater.MacOS)
}
