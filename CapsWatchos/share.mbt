///|
/// Platform implementation of `opraying/caps/Share` (WatchOsUnsupportedShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedShareDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedShareDriver::new() -> WatchOsUnsupportedShareDriver {
  { _unused: (), }
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn share(
  _self,
  _content,
) {
  @caps_share.ShareResult::Failed(
    "system share sheet is unsupported on watchOS",
  )
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn can_compose_mail(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn compose_mail(
  _self,
  _spec,
) {
  @caps_share.ComposeOutcome::Unavailable(
    "Mail compose is unsupported on watchOS",
  )
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn can_compose_message(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn compose_message(
  _self,
  _spec,
) {
  @caps_share.ComposeOutcome::Unavailable(
    "SMS compose is unsupported on watchOS",
  )
}

///|
pub impl @caps_share.ShareDriver for WatchOsUnsupportedShareDriver with fn open_in_app_browser(
  _self,
  _spec,
) {
  Err("SFSafariViewController in-app browser is unsupported on watchOS")
}

///|
