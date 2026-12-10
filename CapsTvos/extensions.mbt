///|
/// Platform implementation of `opraying/caps/Extensions` (TvOsUnsupportedExtensionsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsUnsupportedExtensionsDriver {
  _pad : Unit
}

///|
pub fn TvOsUnsupportedExtensionsDriver::new() -> TvOsUnsupportedExtensionsDriver {
  { _pad: (), }
}

///|
const TVOS_NO_EXTENSIONS_MSG : String = "tvOS does not support widgets, Live Activities, or Watch complications"

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn update_widget_timeline(
  _self,
  _kind,
  _family,
  _entries,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn reload_widgets(
  _self,
  _kind,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn start_live_activity(
  _self,
  _id,
  _type,
  _payload,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn update_live_activity(
  _self,
  _id,
  _payload,
  _title,
  _body,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn end_live_activity(
  _self,
  _id,
  _payload,
  _policy,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn set_shortcuts(
  _self,
  _items,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn is_watch_complications_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn is_wear_tiles_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn is_watch_extensions_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn set_watch_complications(
  _self,
  _entries,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn clear_watch_complications(
  _self,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for TvOsUnsupportedExtensionsDriver with fn set_wear_tile(
  _self,
  _spec,
) {
  Err(TVOS_NO_EXTENSIONS_MSG)
}

///|
