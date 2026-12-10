///|
/// Explicit honest unsupported / sandboxed capability drivers for visionOS.
/// Zero `Memory*Driver` fallbacks in non-headless production mode.

///|
pub struct VisionOsUnsupportedNfcDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedNfcDriver::new() -> VisionOsUnsupportedNfcDriver {
  { _pad: (), }
}

///|
pub impl @caps_nfc.NfcDriver for VisionOsUnsupportedNfcDriver with fn is_available(
  _self,
) {
  false
}

///|
pub impl @caps_nfc.NfcDriver for VisionOsUnsupportedNfcDriver with fn start_session(
  _self,
  _alert_msg,
  _on_tag,
) {
  false
}

///|
pub impl @caps_nfc.NfcDriver for VisionOsUnsupportedNfcDriver with fn stop_session(
  _self,
) {
  ()
}

///|
pub impl @caps_nfc.NfcDriver for VisionOsUnsupportedNfcDriver with fn write_ndef(
  _self,
  _uid,
  _records,
  on_result,
) {
  on_result(Err("CoreNFC is unsupported on visionOS"))
}

///|
pub impl @caps_nfc.NfcDriver for VisionOsUnsupportedNfcDriver with fn transceive_apdu(
  _self,
  _uid,
  _apdu,
  on_result,
) {
  on_result(Err("CoreNFC is unsupported on visionOS"))
}

///|
pub struct VisionOsUnsupportedPtyDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedPtyDriver::new() -> VisionOsUnsupportedPtyDriver {
  { _pad: (), }
}

///|
pub impl @caps_terminal.PtyDriver for VisionOsUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_terminal.PtyDriver for VisionOsUnsupportedPtyDriver with fn backend_name(
  _self,
) {
  "visionos-unsupported"
}

///|
pub impl @caps_terminal.PtyDriver for VisionOsUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY terminal sessions are unsupported on visionOS")
}

///|
pub struct VisionOsUnsupportedProcessDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedProcessDriver::new() -> VisionOsUnsupportedProcessDriver {
  { _pad: (), }
}

///|
pub impl @caps_process.ProcessDriver for VisionOsUnsupportedProcessDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_process.ProcessDriver for VisionOsUnsupportedProcessDriver with fn run(
  _self,
  _spec,
) {
  Err("visionOS sandbox prohibits spawning subprocesses")
}

///|
pub impl @caps_process.ProcessDriver for VisionOsUnsupportedProcessDriver with fn spawn(
  _self,
  _spec,
) {
  Err("visionOS sandbox prohibits spawning subprocesses")
}

///|
pub struct VisionOsUnsupportedCameraDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedCameraDriver::new() -> VisionOsUnsupportedCameraDriver {
  { _pad: (), }
}

///|
pub impl @caps_camera.CameraDriver for VisionOsUnsupportedCameraDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_camera.CameraDriver for VisionOsUnsupportedCameraDriver with fn create_preview(
  _self,
  _node_id,
  _cfg,
) {
  Err(
    "visionOS physical passthrough camera access requires enterprise entitlement",
  )
}

///|
pub impl @caps_camera.CameraDriver for VisionOsUnsupportedCameraDriver with fn destroy_preview(
  _self,
  _handle,
) {
  ()
}

///|
pub impl @caps_camera.CameraDriver for VisionOsUnsupportedCameraDriver with fn take_photo(
  _self,
  _handle,
) {
  Err(
    "visionOS physical passthrough camera access requires enterprise entitlement",
  )
}

///|
pub impl @caps_camera.CameraDriver for VisionOsUnsupportedCameraDriver with fn scan_barcodes(
  _self,
  _handle,
) {
  []
}

///|
pub impl @caps_camera.CameraDriver for VisionOsUnsupportedCameraDriver with fn pick_photos(
  _self,
  _max_count,
) {
  []
}

///|
pub struct VisionOsUnsupportedShareDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedShareDriver::new() -> VisionOsUnsupportedShareDriver {
  { _pad: (), }
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn share(
  _self,
  _content,
) {
  @caps_share.ShareResult::Failed(
    "visionOS share sheet requires active UIWindowScene",
  )
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn can_compose_mail(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn compose_mail(
  _self,
  _spec,
) {
  @caps_share.ComposeOutcome::Unavailable("visionOS mail composer unavailable")
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn can_compose_message(
  _self,
) {
  false
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn compose_message(
  _self,
  _spec,
) {
  @caps_share.ComposeOutcome::Unavailable(
    "visionOS message composer unavailable",
  )
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn open_in_app_browser(
  _self,
  _spec,
) {
  Err("visionOS in-app browser requires active UIWindowScene")
}

///|
pub impl @caps_share.ShareDriver for VisionOsUnsupportedShareDriver with fn close_in_app_browser(
  _self,
) {
  false
}

///|
pub struct VisionOsUnsupportedDiscoveryDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedDiscoveryDriver::new() -> VisionOsUnsupportedDiscoveryDriver {
  { _pad: (), }
}

///|
pub impl @caps_discovery.DiscoveryDriver for VisionOsUnsupportedDiscoveryDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for VisionOsUnsupportedDiscoveryDriver with fn publish(
  _self,
  _rec,
) {
  Err("visionOS Bonjour discovery requires local-network entitlement")
}

///|
pub impl @caps_discovery.DiscoveryDriver for VisionOsUnsupportedDiscoveryDriver with fn unpublish(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for VisionOsUnsupportedDiscoveryDriver with fn start_browse(
  _self,
  _svc,
) {
  Err("visionOS Bonjour discovery requires local-network entitlement")
}

///|
pub impl @caps_discovery.DiscoveryDriver for VisionOsUnsupportedDiscoveryDriver with fn stop_browse(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_discovery.DiscoveryDriver for VisionOsUnsupportedDiscoveryDriver with fn poll_events(
  _self,
) {
  []
}

///|
pub struct VisionOsUnsupportedBackgroundDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedBackgroundDriver::new() -> VisionOsUnsupportedBackgroundDriver {
  { _pad: (), }
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn is_supported(
  _self,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn begin_short_task(
  _self,
  _name,
) {
  Err("visionOS background task requires visionOS UIKit runtime")
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn end_short_task(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn start_foreground_task(
  _self,
  _spec,
) {
  Err("visionOS does not support foreground service tasks")
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn update_foreground_progress(
  _self,
  _id,
  _progress,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn stop_foreground_task(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn schedule_periodic(
  _self,
  _spec,
) {
  Err("visionOS periodic background scheduling requires BGTaskScheduler")
}

///|
pub impl @caps_background.BackgroundDriver for VisionOsUnsupportedBackgroundDriver with fn cancel_periodic(
  _self,
  _id,
) {
  false
}

///|
pub struct VisionOsUnsupportedExtensionsDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedExtensionsDriver::new() -> VisionOsUnsupportedExtensionsDriver {
  { _pad: (), }
}

///|
const VISIONOS_NO_EXT_MSG : String = "visionOS does not support Watch complications, Wear tiles, or iOS Live Activities"

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn update_widget_timeline(
  _self,
  _kind,
  _family,
  _entries,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn reload_widgets(
  _self,
  _kind,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn start_live_activity(
  _self,
  _id,
  _type,
  _payload,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn update_live_activity(
  _self,
  _id,
  _payload,
  _title,
  _body,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn end_live_activity(
  _self,
  _id,
  _payload,
  _policy,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn set_shortcuts(
  _self,
  _items,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn is_watch_complications_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn is_wear_tiles_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn is_watch_extensions_supported(
  _self,
) {
  false
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn set_watch_complications(
  _self,
  _entries,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn clear_watch_complications(
  _self,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub impl @caps_extensions.ExtensionsDriver for VisionOsUnsupportedExtensionsDriver with fn set_wear_tile(
  _self,
  _spec,
) {
  Err(VISIONOS_NO_EXT_MSG)
}

///|
pub struct VisionOsUnsupportedRecorderDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsUnsupportedRecorderDriver::new() -> VisionOsUnsupportedRecorderDriver {
  { _pad: (), }
}

///|
pub impl @caps_recorder.RecorderDriver for VisionOsUnsupportedRecorderDriver with fn start_audio_recording(
  _self,
  _spec,
) {
  Err("visionOS audio recording requires visionOS AVFoundation runtime")
}

///|
pub impl @caps_recorder.RecorderDriver for VisionOsUnsupportedRecorderDriver with fn stop_audio_recording(
  _self,
) {
  Err("visionOS audio recording requires visionOS AVFoundation runtime")
}

///|
pub impl @caps_recorder.RecorderDriver for VisionOsUnsupportedRecorderDriver with fn begin_video_export(
  _self,
  _spec,
) {
  Err("visionOS video export requires visionOS AVFoundation runtime")
}
