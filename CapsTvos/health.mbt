///|
/// Platform implementation of `opraying/caps/Health` (TvOsUnsupportedHealthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedHealthDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedHealthDriver::new() -> TvOsUnsupportedHealthDriver {
  { _pad: (), }
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn request_permissions(
  _self,
  _kinds,
  _mode,
) {
  Err("tvOS does not include HealthKit")
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn query_samples(
  _self,
  _kind,
  _s,
  _e,
) {
  Err("tvOS does not include HealthKit")
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn write_sample(
  _self,
  _sample,
) {
  Err("tvOS does not include HealthKit")
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn watch_steps(
  _self,
  _cb,
) {
  Err("tvOS does not include HealthKit")
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn watch_activity(
  _self,
  _cb,
) {
  Err("tvOS does not include HealthKit")
}

///|
pub impl @caps_health.HealthDriver for TvOsUnsupportedHealthDriver with fn watch_pressure(
  _self,
  _cb,
) {
  Err("tvOS does not include HealthKit")
}

///|
