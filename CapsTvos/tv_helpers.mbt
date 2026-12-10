///|
/// Native tvOS capability drivers over `opraying/objc2` (`UIKit` dynamic check,
/// `AuthenticationServices`, `StoreKit`, `UserNotifications`, `CoreBluetooth`,
/// `CoreLocation`, `DeviceCheck`, `AppTrackingTransparency`, `Vision`,
/// `ImageIO`, `AVFAudio`, `AVFoundation`, `Foundation`, `Security`) plus
/// explicit honest unsupported drivers for all tvOS-absent capabilities.
///
/// Strict Native-First & Honest-Feedback Mandate:
/// - `Memory*Driver` is ONLY constructed/used when `headless == true`.
/// - When `headless == false`, every supported tvOS capability calls real
///   `opraying/objc2` bindings, and every tvOS-absent capability returns
///   explicit honest unsupported errors (`Unavailable` / `Err` / `false`).

///|

///|
/// True when `UIKit` Objective-C classes are loaded in this process.
pub fn is_uikit_available() -> Bool {
  @UIKit.is_uikit_available()
}

///|
/// True when `TVUIKit` Objective-C classes are loaded in this process.
pub fn is_tvuikit_available() -> Bool {
  @TVUIKit.TVLockupView::static_class() is Some(_)
}

///|
/// True when both `UIKit` and `TVUIKit` are active (tvOS device / simulator).
pub fn is_available() -> Bool {
  is_uikit_available() && is_tvuikit_available()
}

///|
let tvos_objc_class_seq : Ref[Int32] = { val: 0, }

///|
fn tvos_next_objc_class_name(prefix : String) -> String {
  tvos_objc_class_seq.val += 1
  "\{prefix}_\{tvos_objc_class_seq.val}"
}

///|
fn tvos_now_ms() -> Int64 {
  (@Foundation.monotonic_nanos() / 1_000_000UL).reinterpret_as_int64()
}

///|
fn tvos_hex_encode_bytes(data : Bytes) -> String {
  @apple_common.apple_hex_encode(data)
}

// ============================================================================
// 1. TvOsDeviceDriver (DeviceFormFactor::Tv, 10-foot 60/90pt overscan safe area)
// ============================================================================

///|
/// Apple TV HIG 10-foot overscan safe area insets (60pt top/bottom, 90pt left/right).
pub fn tvos_overscan_safe_area_insets() -> @caps_device.SafeAreaInsets {
  @caps_device.SafeAreaInsets::new(
    top=60.0,
    right=90.0,
    bottom=60.0,
    left=90.0,
    is_round_display=false,
  )
}
