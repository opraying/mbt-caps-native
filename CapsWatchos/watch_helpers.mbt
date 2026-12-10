///|
/// Native watchOS OS capability drivers over `opraying/objc2`:
/// - `WatchOsDeviceDriver` (`WatchKit` `WKInterfaceDevice`, `DeviceFormFactor::Watch`,
///   wrist location, crown orientation, safe area insets, Always-On Display ambient
///   state, rotary crown & ambient listener hooks, volume capacity)
/// - `WatchOsHapticsDriver` (`WKInterfaceDevice::play_haptic`)
/// - `WatchOsPowerDriver` (`WKInterfaceDevice` battery + `NSProcessInfo` thermal/LPM
///   + `WKExtendedRuntimeSession` extended runtime sessions)
/// - `WatchOsHealthDriver` (`HealthKit` `HKHealthStore` availability, permissions,
///   `HKSampleQuery`, `HKQuantitySample` writes)
/// - `WatchOsLocationDriver` (`CoreLocation` `CLLocationManager`)
/// - `WatchOsBluetoothDriver` (`CoreBluetooth` `CBCentralManager` — Central-only)
/// - `WatchOsAuthDriver` (`AuthenticationServices` Sign in with Apple / OAuth)
/// - `WatchOsIapDriver` (`StoreKit` `SKPaymentQueue` / `SKProductsRequest`)
/// - `WatchOsPushDriver` (`UserNotifications` `UNUserNotificationCenter` +
///   `WKApplication::register_for_remote_notifications`)
/// - `WatchOsSpeechDriver` (`AVFAudio` `AVSpeechSynthesizer` TTS; honest STT unavailable)
/// - `WatchOsNowPlayingDriver` (`MediaPlayer` `MPNowPlayingInfoCenter` +
///   `MPRemoteCommandCenter`)
/// - `WatchOsBiometricsDriver` (`Security` Keychain secure store + honest biometrics unavailable)
/// - `WatchOsComplianceDriver` (`DeviceCheck` `DCAppAttestService` + honest ATT `NotApplicable`)
/// - `WatchOsAnalyticsDriver` (`NSUserDefaults` persisted GA4 consent + pure Measurement Protocol)
/// - `WatchOsImageEditDriver` (pure RGBA + PNG codec + `ImageIO` / `CoreGraphics` `CGImage`)
/// - `WatchOsWebViewDriver` & `WatchOsVideoDriver` (honest `DriverFailure` on watchOS)
/// - `WatchOsCryptoDriver`, `WatchOsNotificationDriver`, `WatchOsSqliteDriver`,
///   `WatchOsWindowManager`, `WatchOsBackgroundDriver`, `WatchOsCloudSyncDriver`,
///   `WatchOsDiagnosticsDriver`, `WatchOsPermissionsDriver`, plus honest unsupported
///   drivers for all watchOS-absent capabilities.
///
/// STRICT NATIVE-FIRST & HONEST-FEEDBACK: Zero `Memory*Driver` fallbacks anywhere
/// in this file.

///|

///|
/// True when `WatchKit` Objective-C classes are loaded in this process.
pub fn is_watchkit_available() -> Bool {
  @WatchKit.WKInterfaceDevice::static_class() is Some(_)
}

///|
/// True when `UIKit` classes (such as `UIImage`) are loaded in this process.
pub fn is_uikit_available() -> Bool {
  @UIKit.is_uikit_available()
}

///|
/// True when running inside a live watchOS host.
pub fn is_available() -> Bool {
  is_watchkit_available()
}

///|
let watchos_cap_seq : Ref[Int32] = { val: 0, }

///|
fn watchos_next_class_name(prefix : String) -> String {
  watchos_cap_seq.val += 1
  "\{prefix}_\{watchos_cap_seq.val}"
}

///|
fn watchos_now_ms() -> Int64 {
  (@Foundation.NSDate::date().time_interval_since1970() * 1000.0).to_int64()
}

///|
fn watchos_hex_encode(data : Bytes) -> String {
  @apple_common.apple_hex_encode(data)
}

///|
fn watchos_has_app_bundle() -> Bool {
  @apple_common.apple_has_app_bundle()
}

///|
fn watchos_volume_value(path : String, key : String?) -> Int64? {
  match key {
    None => None
    Some(k) =>
      match @Foundation.NSURL::file_path(path).resource_value(k) {
        Some(obj) =>
          match @Objc2Runtime.cast(obj) {
            Some(n) => Some((n : @Foundation.NSNumber).as_i64())
            None => None
          }
        None => None
      }
  }
}
