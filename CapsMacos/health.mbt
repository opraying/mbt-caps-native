///|
/// Platform implementation of `opraying/caps/Health` (MacosHealthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosHealthDriver {
  headless : Bool
  mem : @caps_health.MemoryHealthDriver
  fb : &@caps_health.HealthDriver
}

///|
pub fn MacosHealthDriver::new(headless~ : Bool = false) -> MacosHealthDriver {
  let mem = @caps_health.MemoryHealthDriver::new(available=true)
  { headless, mem, fb: mem, }
}

///|
pub fn MacosHealthDriver::fallback(
  self : MacosHealthDriver,
) -> @caps_health.MemoryHealthDriver {
  self.mem
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn is_available(
  self,
) {
  if self.headless {
    return self.fb.is_available()
  }
  false
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn request_permissions(
  self,
  kinds,
  mode,
) {
  if self.headless {
    return self.fb.request_permissions(kinds, mode)
  }
  ignore(kinds)
  ignore(mode)
  Err("HealthKit is unavailable on macOS")
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn query_samples(
  self,
  kind,
  from_ms,
  to_ms,
) {
  if self.headless {
    return self.fb.query_samples(kind, from_ms, to_ms)
  }
  ignore(kind)
  ignore(from_ms)
  ignore(to_ms)
  Err("HealthKit is unavailable on macOS")
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn write_sample(
  self,
  sample,
) {
  if self.headless {
    return self.fb.write_sample(sample)
  }
  ignore(sample)
  Err("HealthKit is unavailable on macOS")
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn watch_steps(
  self,
  cb,
) {
  if self.headless {
    return self.fb.watch_steps(cb)
  }
  ignore(cb)
  Err("HealthKit step watching is unavailable on macOS")
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn watch_activity(
  self,
  cb,
) {
  if self.headless {
    return self.fb.watch_activity(cb)
  }
  ignore(cb)
  Err("HealthKit activity watching is unavailable on macOS")
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn watch_pressure(
  self,
  cb,
) {
  if self.headless {
    return self.fb.watch_pressure(cb)
  }
  ignore(cb)
  Err("HealthKit pressure watching is unavailable on macOS")
}

///|
pub impl @caps_health.HealthDriver for MacosHealthDriver with fn stop_watch(
  self,
  id,
) {
  if self.headless {
    return self.fb.stop_watch(id)
  }
  ignore(id)
  false
}

// ============================================================================
// 3. Device (`UIApplication` / `UIScreen` / `UIDevice` / volume capacity)
// ============================================================================

///|
