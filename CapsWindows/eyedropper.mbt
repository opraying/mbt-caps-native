///|
/// Platform implementation of `opraying/caps` (eyedropper) (WindowsEyedropperProvider).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsEyedropperProvider {
  priv headless : Bool
  priv fallback : @caps_desktop_io.MemoryEyedropperProvider
}

///|
pub fn WindowsEyedropperProvider::new(
  headless~ : Bool = false,
) -> WindowsEyedropperProvider {
  {
    headless,
    fallback: @caps_desktop_io.MemoryEyedropperProvider::new(supported=false),
  }
}

///|
pub extend WindowsEyedropperProvider with @caps_desktop_io.EyedropperProvider::{
  is_supported,
  pick_color,
  cancel,
}

///|
pub impl @caps_desktop_io.EyedropperProvider for WindowsEyedropperProvider with fn is_supported(
  self,
) {
  if self.headless {
    @caps_desktop_io.EyedropperProvider::is_supported(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_desktop_io.EyedropperProvider for WindowsEyedropperProvider with fn pick_color(
  self,
) {
  if self.headless {
    return @caps_desktop_io.EyedropperProvider::pick_color(self.fallback)
  }
  @caps_desktop_io.EyedropperResult::Unavailable(
    "Windows screen color picker eyedropper is not yet bound",
  )
}

///|
pub impl @caps_desktop_io.EyedropperProvider for WindowsEyedropperProvider with fn cancel(
  self,
) {
  if self.headless {
    @caps_desktop_io.EyedropperProvider::cancel(self.fallback)
  }
}

///|
fn windows_verify_staged_binary(
  exe_path : String,
) -> Unit raise @caps_updater.UpdaterError {
  let bytes = match win_fs_read_all(exe_path) {
    Ok(b) => b
    Err(msg) =>
      raise @caps_updater.UpdaterError::SignatureError(
        "staged Windows executable unreadable: \{msg}",
      )
  }
  @caps_updater.verify_executable_magic(
    @caps_updater.InstallPlatform::Windows,
    bytes,
  )
}

///|
/// Windows native updater bridge (`caps/updater` `NativeUpdaterDriver` with `InstallPlatform::Windows`).
pub fn windows_updater_driver(
  headless~ : Bool = false,
) -> @caps_updater.NativeUpdaterDriver {
  @caps_updater.NativeUpdaterDriver::new(
    platform=@caps_updater.InstallPlatform::Windows,
    headless~,
    codesign_check=windows_verify_staged_binary,
  )
}
