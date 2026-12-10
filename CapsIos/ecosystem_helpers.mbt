///|
/// iOS-specific ecosystem helpers. Shared mappings live in
/// `opraying/caps-native/CapsApple`.

///|
fn ios_next_eco_class_name(prefix : String) -> String {
  @apple_common.apple_next_class_name(prefix)
}

///|
fn ios_native_active(headless : Bool) -> Bool {
  !headless && @UIKit.is_uikit_available()
}
