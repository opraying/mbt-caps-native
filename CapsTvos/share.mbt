///|
/// Platform implementation of `opraying/caps/Share` (TvOsUnsupportedShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedShareDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedShareDriver::new() -> TvOsUnsupportedShareDriver {
  { _pad: (), }
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn share(
  _self,
  _content,
) {
  @caps_share.ShareResult::Failed(
    "tvOS does not support Share sheets / UIActivityViewController",
  )
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn can_compose_mail(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn compose_mail(
  _self,
  _spec,
) {
  @caps_share.ComposeOutcome::Unavailable(
    "tvOS does not support Mail composition",
  )
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn can_compose_message(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn compose_message(
  _self,
  _spec,
) {
  @caps_share.ComposeOutcome::Unavailable(
    "tvOS does not support SMS / Message composition",
  )
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn open_in_app_browser(
  _self,
  _spec,
) {
  Err("tvOS does not support in-app browsers / SFSafariViewController")
}

///|
pub impl @caps_share.ShareDriver for TvOsUnsupportedShareDriver with fn close_in_app_browser(
  _self,
) {
  false
}

///|
