///|
/// Platform implementation of `opraying/caps/Permissions` (`IosPermissionDriver`)
/// querying AVFoundation (`Camera`/`Microphone`), Photos (`Photos`),
/// CoreLocation (`Location`), UserNotifications (`Notifications`), and opening
/// `UIApplicationOpenSettingsURLString`.

///|
pub struct IosPermissionDriver {
  priv mem : @caps_permissions.MemoryPermissionDriver?
}

///|
pub fn IosPermissionDriver::new(
  headless~ : Bool = false,
) -> IosPermissionDriver {
  let mem = if headless {
    Some(@caps_permissions.MemoryPermissionDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
fn ios_map_av_status(code : Int64) -> @caps_permissions.PermissionStatus {
  match code {
    0L => NotDetermined
    1L => Restricted
    2L => Denied
    3L => Granted
    _ => NotDetermined
  }
}

///|
fn ios_map_ph_status(code : Int64) -> @caps_permissions.PermissionStatus {
  match code {
    0L => NotDetermined
    1L => Restricted
    2L => Denied
    3L | 4L => Granted
    _ => NotDetermined
  }
}

///|
fn ios_map_cl_status(code : Int32) -> @caps_permissions.PermissionStatus {
  match code {
    0 => NotDetermined
    1 => Restricted
    2 => Denied
    3 | 4 => Granted
    _ => NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for IosPermissionDriver with fn check_status(
  self,
  kind,
) {
  match self.mem {
    Some(m) => return @caps_permissions.PermissionDriver::check_status(m, kind)
    None => ()
  }
  if !@apple_common.apple_has_app_bundle() {
    return match kind {
      Accessibility | ScreenRecording => Restricted
      _ => NotDetermined
    }
  }
  match kind {
    Camera =>
      ios_map_av_status(
        @AVFoundation.AVCaptureDevice::video_authorization_status().to_raw(),
      )
    Microphone =>
      ios_map_av_status(
        @AVFoundation.AVCaptureDevice::audio_authorization_status().to_raw(),
      )
    Photos =>
      match @Photos.PHPhotoLibrary::static_class() {
        Some(_) => {
          let st = @Photos.PHPhotoLibrary::authorization_status_for_access_level(
            @Objc2Runtime.enum_from_i64(1L),
          )
          ios_map_ph_status(@Objc2Runtime.enum_to_i64(st))
        }
        None => Restricted
      }
    Location =>
      ios_map_cl_status(
        @CoreLocation.CLLocationManager::current_authorization_status()
        .to_raw()
        .to_int(),
      )
    Notifications => NotDetermined
    Accessibility | ScreenRecording => Restricted
    _ => NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for IosPermissionDriver with fn request_permission(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::request_permission(m, kind)
    None => @caps_permissions.PermissionDriver::check_status(self, kind)
  }
}

///|
pub impl @caps_permissions.PermissionDriver for IosPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  match self.mem {
    Some(m) =>
      return @caps_permissions.PermissionDriver::open_system_settings(m, kind)
    None => ()
  }
  if !@UIKit.is_uikit_available() {
    return false
  }
  match @UIKit.UIApplication::shared_application() {
    Some(app) => app.open_settings()
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for IosPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::show_guide_panel(m, spec)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for IosPermissionDriver with fn hide_guide_panel(
  self,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::hide_guide_panel(m)
    None => ()
  }
}
