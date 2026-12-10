///|
/// Platform implementation of `holt/caps/dialog` (WatchOsUnsupportedDialogDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedDialogDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedDialogDriver::new() -> WatchOsUnsupportedDialogDriver {
  { _unused: (), }
}

///|
pub impl @caps_desktop_io.DialogDriver for WatchOsUnsupportedDialogDriver with fn show_dialog(
  _self,
  _spec,
) {
  @caps_desktop_io.DialogResult::Cancelled
}

///|
