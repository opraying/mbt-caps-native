///|
/// Platform implementation of `opraying/caps/Permissions` (MacosPermissionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosPermissionDriver {
  headless : Bool
  fallback : @caps_permissions.MemoryPermissionDriver
  mut guide_panel : @AppKit.NSWindow?
  priv wake : () -> Unit
  /// The system tells about notifications by callback only: the last answer.
  priv mut notifications : @caps_permissions.PermissionStatus
}

///|
pub fn MacosPermissionDriver::new(
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
) -> MacosPermissionDriver {
  {
    headless,
    fallback: @caps_permissions.MemoryPermissionDriver::new(),
    guide_panel: None,
    wake,
    notifications: NotDetermined,
  }
}

///|
fn macos_privacy_settings_url(
  kind : @caps_permissions.PermissionKind,
) -> String {
  if kind is Notifications {
    let pane = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
    return match @Foundation.NSBundle::main_bundle().bundle_identifier() {
      Some(id) => "\{pane}?id=\{id}"
      None => pane
    }
  }
  let pane = match kind {
    Camera => "Privacy_Camera"
    Microphone => "Privacy_Microphone"
    ScreenRecording => "Privacy_ScreenCapture"
    Accessibility => "Privacy_Accessibility"
    Notifications => ""
    Location => "Privacy_LocationServices"
    Photos => "Privacy_Photos"
    Contacts => "Privacy_Contacts"
  }
  "x-apple.systempreferences:com.apple.preference.security?" + pane
}

///|
/// The numbers mean the same for the camera, the microphone, photos, contacts
/// and the location; from 3 on the user has allowed it, at least in part.
fn macos_permission_status(code : Int64) -> @caps_permissions.PermissionStatus {
  match code {
    0L => NotDetermined
    1L => Restricted
    2L => Denied
    _ => Granted
  }
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn check_status(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::check_status(self.fallback, kind)
  }
  match kind {
    ScreenRecording =>
      if @CoreGraphics.cg_preflight_screen_capture_access() {
        Granted
      } else {
        Denied
      }
    Accessibility =>
      if @ApplicationServices.ax_is_process_trusted() {
        Granted
      } else {
        Denied
      }
    Camera =>
      macos_permission_status(
        @AVFoundation.AVCaptureDevice::video_authorization_status().to_raw(),
      )
    Microphone =>
      macos_permission_status(
        @AVFoundation.AVCaptureDevice::audio_authorization_status().to_raw(),
      )
    Photos =>
      macos_permission_status(
        @Photos.PHPhotoLibrary::authorization_status_for_access_level(
          @Photos.PHAccessLevel::read_write(),
        ).to_raw(),
      )
    Contacts =>
      macos_permission_status(
        @Contacts.CNContactStore::authorization_status_for_entity_type(
          @Contacts.CNEntityType::contacts(),
        ).to_raw(),
      )
    Location =>
      macos_permission_status(
        @CoreLocation.CLLocationManager::new().authorization_status().to_raw(),
      )
    Notifications => {
      self.ask_notifications(_ => ())
      self.notifications
    }
  }
}

///|
/// Hear from the system whether the app may send notifications.
fn MacosPermissionDriver::ask_notifications(
  self : MacosPermissionDriver,
  on_result : (@caps_permissions.PermissionStatus) -> Unit,
) -> Unit {
  guard @UserNotifications.UNUserNotificationCenter::current_checked()
    is Some(center) else {
    self.notifications = Restricted
    on_result(Restricted)
    return
  }
  center.get_notification_settings(fn(settings) {
    let status = settings.authorization_status()
    self.notifications = if status ==
      @UserNotifications.UNAuthorizationStatus::not_determined() {
      NotDetermined
    } else if status == @UserNotifications.UNAuthorizationStatus::denied() {
      Denied
    } else {
      Granted
    }
    on_result(self.notifications)
  })
}

///|
/// Never waits: while the user is being asked the answer is `NotDetermined`.
/// `request_permission_async` tells what they chose.
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::request_permission(
      self.fallback,
      kind,
    )
  }
  @caps_permissions.PermissionDriver::request_permission_async(self, kind, _ => {
    ()
  })
  @caps_permissions.PermissionDriver::check_status(self, kind)
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn request_permission_async(
  self,
  kind,
  on_result,
) {
  if self.headless {
    on_result(
      @caps_permissions.PermissionDriver::request_permission(
        self.fallback,
        kind,
      ),
    )
    return
  }
  if kind is Notifications {
    match @UserNotifications.UNUserNotificationCenter::current_checked() {
      Some(center) =>
        center.request_authorization_with_options(
          @UserNotifications.UNAuthorizationOptions::alert() |
          @UserNotifications.UNAuthorizationOptions::sound() |
          @UserNotifications.UNAuthorizationOptions::badge(),
          (_, _) => {
            self.ask_notifications(fn(status) {
              on_result(status)
              (self.wake)()
            })
          },
        )
      None => on_result(Restricted)
    }
    return
  }
  let now = @caps_permissions.PermissionDriver::check_status(self, kind)
  if !(now is NotDetermined) {
    on_result(now)
    return
  }
  // Asking without this ends the process.
  let usage = match kind {
    Camera => "NSCameraUsageDescription"
    Microphone => "NSMicrophoneUsageDescription"
    Photos => "NSPhotoLibraryUsageDescription"
    Contacts => "NSContactsUsageDescription"
    // Asked for by the location driver when it starts.
    _ => {
      on_result(now)
      return
    }
  }
  if !@apple_common.apple_info_has(usage) {
    on_result(Restricted)
    return
  }
  let tell = fn() {
    on_result(@caps_permissions.PermissionDriver::check_status(self, kind))
    (self.wake)()
  }
  match kind {
    Camera =>
      @AVFoundation.AVCaptureDevice::request_access_for_media_type(
        @AVFoundation.av_media_type_video().unwrap_or("vide"),
        _ => tell(),
      )
    Microphone =>
      @AVFoundation.AVCaptureDevice::request_access_for_media_type(
        @AVFoundation.av_media_type_audio().unwrap_or("soun"),
        _ => tell(),
      )
    Photos =>
      @Photos.PHPhotoLibrary::request_authorization_for_access_level(
        @Photos.PHAccessLevel::read_write(),
        handler=_ => tell(),
      )
    _ =>
      @Contacts.CNContactStore::new().request_access_for_entity_type(
        @Contacts.CNEntityType::contacts(),
        (_, _) => tell(),
      )
  }
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::open_system_settings(
      self.fallback,
      kind,
    )
  }
  match @Foundation.NSURL::url_with_string(macos_privacy_settings_url(kind)) {
    Some(url) => @AppKit.NSWorkspace::shared_workspace().open_url(url)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::show_guide_panel(
      self.fallback,
      spec,
    )
  }
  let (x, y, w, h) = spec.settings_pane_rect.unwrap_or(
    (120.0, 120.0, 360.0, 180.0),
  )
  let win = @AppKit.NSWindow::create_secondary(
    w,
    h,
    title=spec.app_name + " Permission Guide",
    x~,
    y~,
    resizable=false,
    closable=true,
    floating=true,
    center_on_screen=false,
  )
  win.show_window(make_key=false)
  self.guide_panel = Some(win)
  true
}

///|
pub impl @caps_permissions.PermissionDriver for MacosPermissionDriver with fn hide_guide_panel(
  self,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::hide_guide_panel(self.fallback)
    return
  }
  match self.guide_panel {
    Some(w) => {
      w.close_window()
      self.guide_panel = None
    }
    None => ()
  }
}
