///|
/// Pure-MoonBit Android ecosystem capability drivers over `opraying/jni`,
/// with deterministic host/headless `Memory*Driver` fallbacks:
/// - `AndroidLocationDriver` (`@AndroidLocation.LocationManager` + `Geocoder`)
/// - `AndroidAuthDriver` (`@AndroidxBrowserCustomtabs` + `@AndroidCredentials`)
/// - `AndroidBleDriver` (`@AndroidBluetooth` + `@AndroidBluetoothLe`)
/// - `AndroidNfcDriver` (`@AndroidNfc` 0.1.11 overlay: `is_nfc_enabled`, `make_ndef_message`)
/// - `AndroidPowerDriver` (`@AndroidOs.{BatteryManager, PowerManager}` + `@AndroidNet.ConnectivityManager` + `Activity::set_keep_screen_on`)
/// - `AndroidBackgroundDriver` (`@AndroidxWork.WorkManager`)
/// - `AndroidSpeechDriver` (`@AndroidSpeech` 0.1.11 overlay + `@AndroidSpeechTts.TextToSpeech`)
/// - `AndroidNowPlayingDriver` (`@AndroidMediaSession.MediaSession` + `@AndroidMedia.MediaMetadata_Builder`)
/// - `AndroidVisionDriver` (camera/image analysis bridge + deterministic fallback)
/// - `AndroidGamepadDriver` (`@AndroidView.InputDevice` gamepad/joystick enumeration)
/// - `AndroidCloudSyncDriver` (SharedPreferences / backup-backed KV + doc + share queue)
/// - `AndroidWindowManager::set_content_protection` (`Activity::set_screen_capture_protected` `FLAG_SECURE`)

///|
let android_window_activity : Ref[@AndroidApp.Activity?] = { val: None, }

///|
pub fn set_android_window_activity(activity : @AndroidApp.Activity?) -> Unit {
  android_window_activity.val = activity
}

///|
fn resolve_android_context(
  context : @AndroidContent.Context?,
  activity : @AndroidApp.Activity?,
) -> @AndroidContent.Context? {
  match context {
    Some(c) => Some(c)
    None =>
      match activity {
        Some(a) => Some(a.as_context())
        None => get_android_context()
      }
  }
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn set_content_protection(
  _self,
  _window_id,
  enabled,
) {
  if !@JniRuntime.is_android() {
    return false
  }
  match android_window_activity.val {
    Some(act) => act.set_screen_capture_protected(enabled)
    None => false
  }
}
