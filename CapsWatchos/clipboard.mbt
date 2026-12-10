///|
/// Platform implementation of `opraying/caps/Clipboard` (WatchOsUnsupportedClipboardDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsUnsupportedClipboardDriver {
  _unused : Unit
}

///|
pub fn WatchOsUnsupportedClipboardDriver::new() -> WatchOsUnsupportedClipboardDriver {
  { _unused: (), }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn has_text(
  _self,
) {
  false
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn has_image(
  _self,
) {
  false
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn has_html(
  _self,
) {
  false
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn has_files(
  _self,
) {
  false
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn read_text(
  _self,
) {
  ""
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn write_text(
  _self,
  _text,
) {
  ()
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn read_html(
  _self,
) {
  None
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn write_item(
  _self,
  _text,
  html~,
) {
  ignore(html)
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn read_image_rgba(
  _self,
) {
  None
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn write_image_rgba(
  _self,
  _img,
) {
  Err("watchOS does not provide a system clipboard")
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn read_files(
  _self,
) {
  []
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn write_files(
  _self,
  _files,
) {
  ()
}

///|
pub impl @caps_clipboard.ClipboardDriver for WatchOsUnsupportedClipboardDriver with fn write_concealed_text(
  _self,
  _text,
) {
  false
}

///|
