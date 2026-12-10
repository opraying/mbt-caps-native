///|
/// Platform implementation of `opraying/caps/Health` (`WatchOsHealthDriver`) backed
/// by shared `@apple_common.AppleHealthDriver` (`HKHealthStore` + `CoreMotion`,
/// shared with iOS).

///|
pub struct WatchOsHealthDriver {
  inner : @apple_common.AppleHealthDriver
}

///|
pub fn WatchOsHealthDriver::new() -> WatchOsHealthDriver {
  { inner: @apple_common.AppleHealthDriver::new(headless=false), }
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn is_available(
  self,
) {
  @caps_health.HealthDriver::is_available(self.inner)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  @caps_health.HealthDriver::request_permissions(self.inner, kinds, mode)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn query_samples(
  self,
  kind,
  from_ms,
  to_ms,
) {
  @caps_health.HealthDriver::query_samples(self.inner, kind, from_ms, to_ms)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn write_sample(
  self,
  sample,
) {
  @caps_health.HealthDriver::write_sample(self.inner, sample)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn watch_steps(
  self,
  cb,
) {
  @caps_health.HealthDriver::watch_steps(self.inner, cb)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn watch_activity(
  self,
  cb,
) {
  @caps_health.HealthDriver::watch_activity(self.inner, cb)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  @caps_health.HealthDriver::watch_pressure(self.inner, cb)
}

///|
pub impl @caps_health.HealthDriver for WatchOsHealthDriver with fn stop_watch(
  self,
  id,
) {
  @caps_health.HealthDriver::stop_watch(self.inner, id)
}

///|
fn watchos_coords_from_cl(
  loc : @CoreLocation.CLLocation,
) -> @caps_location.Coordinates {
  @apple_common.apple_coords_from_cl(loc)
}
