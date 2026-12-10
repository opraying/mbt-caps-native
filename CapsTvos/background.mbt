///|
/// Platform implementation of `opraying/caps/Background` (TvOsUnsupportedBackgroundDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedBackgroundDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedBackgroundDriver::new() -> TvOsUnsupportedBackgroundDriver {
  { _pad: (), }
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn begin_short_task(
  _self,
  _name,
) {
  Err("tvOS does not support arbitrary background tasks")
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn end_short_task(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn start_foreground_task(
  _self,
  _spec,
) {
  Err("tvOS does not support foreground service tasks")
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn update_foreground_progress(
  _self,
  _id,
  _progress,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn stop_foreground_task(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn schedule_periodic(
  _self,
  _spec,
) {
  Err("tvOS does not support periodic background scheduling")
}

///|
pub impl @caps_background.BackgroundDriver for TvOsUnsupportedBackgroundDriver with fn cancel_periodic(
  _self,
  _id,
) {
  false
}

///|
