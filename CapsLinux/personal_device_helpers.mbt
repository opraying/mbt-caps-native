///|
/// Wave 4 personal-device Linux drivers (`PimDriver`, `HealthDriver`,
/// `DeviceDriver`, `PrintPdfDriver`, `GameServicesDriver`, `WebRtcDriver`,
/// `MapsDriver`) over `opraying/linux` (`GLib`, `Gio`, `Portal`) with
/// deterministic host-safe in-process fallbacks when headless.

///|
fn lin_u64_to_i64_saturating(v : UInt64) -> Int64 {
  if v > 9223372036854775807UL {
    9223372036854775807L
  } else {
    v.reinterpret_as_int64()
  }
}
