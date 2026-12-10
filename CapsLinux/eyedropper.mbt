///|
/// Platform implementation of `opraying/caps` (eyedropper) (LinuxEyedropperProvider).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxEyedropperProvider {
  priv headless : Bool
  priv fallback : @caps_desktop_io.MemoryEyedropperProvider
}

///|
pub fn LinuxEyedropperProvider::new(
  headless~ : Bool = false,
) -> LinuxEyedropperProvider {
  {
    headless,
    fallback: @caps_desktop_io.MemoryEyedropperProvider::new(supported=false),
  }
}

///|
pub extend LinuxEyedropperProvider with @caps_desktop_io.EyedropperProvider::{
  is_supported,
  pick_color,
  cancel,
}

///|
pub impl @caps_desktop_io.EyedropperProvider for LinuxEyedropperProvider with fn is_supported(
  self,
) {
  if self.headless {
    @caps_desktop_io.EyedropperProvider::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_desktop_io.EyedropperProvider for LinuxEyedropperProvider with fn pick_color(
  self,
) {
  if self.headless {
    return @caps_desktop_io.EyedropperProvider::pick_color(self.fallback)
  }
  @caps_desktop_io.EyedropperResult::Unavailable(
    "Linux XDG Desktop Portal PickColor eyedropper is not yet bound",
  )
}

///|
pub impl @caps_desktop_io.EyedropperProvider for LinuxEyedropperProvider with fn cancel(
  self,
) {
  if self.headless {
    @caps_desktop_io.EyedropperProvider::cancel(self.fallback)
  }
}

///|
fn linux_verify_staged_binary(
  exe_path : String,
) -> Unit raise @caps_updater.UpdaterError {
  let bytes = match linux_fs_read_all(exe_path) {
    Ok(b) => b
    Err(msg) =>
      raise @caps_updater.UpdaterError::SignatureError(
        "staged Linux executable unreadable: \{msg}",
      )
  }
  @caps_updater.verify_executable_magic(
    @caps_updater.InstallPlatform::Linux,
    bytes,
  )
}

///|
/// Linux native updater bridge (`caps/updater` `NativeUpdaterDriver` with `InstallPlatform::Linux`).
pub fn linux_updater_driver(
  headless~ : Bool = false,
) -> @caps_updater.NativeUpdaterDriver {
  @caps_updater.NativeUpdaterDriver::new(
    platform=@caps_updater.InstallPlatform::Linux,
    headless~,
    codesign_check=linux_verify_staged_binary,
  )
}
