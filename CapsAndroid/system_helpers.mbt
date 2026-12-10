///|
/// Pure-MoonBit Android system capability drivers over `opraying/jni@0.1.9`:
/// - `AndroidPermissionDriver` (`@caps_permissions.PermissionDriver`)
/// - `AndroidHapticsDriver` (`@caps_haptics.HapticsDriver`)
/// - `AndroidShareDriver` (`@caps_share.ShareDriver`)
/// - `AndroidProxyResolverDriver` (`@caps_netproxy.ProxyResolverDriver`)
/// - `AndroidCameraDriver` (`@caps_camera.CameraDriver`)

///|
fn android_permission_name(kind : @caps_permissions.PermissionKind) -> String? {
  match kind {
    Camera => Some("android.permission.CAMERA")
    Microphone => Some("android.permission.RECORD_AUDIO")
    Location => Some("android.permission.ACCESS_FINE_LOCATION")
    Notifications => Some("android.permission.POST_NOTIFICATIONS")
    Photos => Some("android.permission.READ_MEDIA_IMAGES")
    Contacts => Some("android.permission.READ_CONTACTS")
    ScreenRecording | Accessibility => None
  }
}
