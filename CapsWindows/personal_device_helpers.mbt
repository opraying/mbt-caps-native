///|
/// Wave 4 personal-device Windows drivers (`PimDriver`, `HealthDriver`,
/// `DeviceDriver`, `PrintPdfDriver`, `GameServicesDriver`, `WebRtcDriver`,
/// `MapsDriver`) over `opraying/win32` (`Fileapi::disk_free` =
/// `GetDiskFreeSpaceExW`, `Shellapi::shell_execute` = `ms-settings:` launcher
/// and the `print` shell verb) with deterministic host-safe in-process
/// fallbacks when headless or running on a non-Windows host.

///|
fn win_u64_to_i64_saturating(v : UInt64) -> Int64 {
  if v > 9223372036854775807UL {
    9223372036854775807L
  } else {
    v.reinterpret_as_int64()
  }
}
