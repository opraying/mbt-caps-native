///|
/// Platform implementation of `opraying/caps/Health` (`IosHealthDriver`) backed by
/// shared `@apple_common.AppleHealthDriver` (`HKHealthStore` + `CoreMotion`).

///|
pub struct IosHealthDriver {
  headless : Bool
  inner : @apple_common.AppleHealthDriver
}

///|
pub fn IosHealthDriver::new(headless~ : Bool = false) -> IosHealthDriver {
  { headless, inner: @apple_common.AppleHealthDriver::new(headless~), }
}

///|
fn IosHealthDriver::is_native_active(self : IosHealthDriver) -> Bool {
  ios_native_active(self.headless)
}

///|
/// `CMPedometer.isStepCountingAvailable` (false when headless).
pub fn IosHealthDriver::motion_available(self : IosHealthDriver) -> Bool {
  self.is_native_active() &&
  @CoreMotion.CMPedometer::static_class() is Some(_) &&
  @CoreMotion.CMPedometer::is_step_counting_available()
}

///|
pub fn IosHealthDriver::fallback(
  self : IosHealthDriver,
) -> @caps_health.MemoryHealthDriver {
  self.inner.fallback()
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn is_available(
  self,
) {
  @caps_health.HealthDriver::is_available(self.inner)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  @caps_health.HealthDriver::request_permissions(self.inner, kinds, mode)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn query_samples(
  self,
  kind,
  from_ms,
  to_ms,
) {
  @caps_health.HealthDriver::query_samples(self.inner, kind, from_ms, to_ms)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn write_sample(
  self,
  sample,
) {
  @caps_health.HealthDriver::write_sample(self.inner, sample)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn watch_steps(
  self,
  cb,
) {
  @caps_health.HealthDriver::watch_steps(self.inner, cb)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn watch_activity(
  self,
  cb,
) {
  @caps_health.HealthDriver::watch_activity(self.inner, cb)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  @caps_health.HealthDriver::watch_pressure(self.inner, cb)
}

///|
pub impl @caps_health.HealthDriver for IosHealthDriver with fn stop_watch(
  self,
  id,
) {
  @caps_health.HealthDriver::stop_watch(self.inner, id)
}
