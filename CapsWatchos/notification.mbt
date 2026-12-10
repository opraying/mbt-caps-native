///|
/// Platform implementation of the notification capability (WatchOsNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsNotificationDriver {
  active : Map[String, Bool]
}

///|
pub fn WatchOsNotificationDriver::new() -> WatchOsNotificationDriver {
  { active: Map([]), }
}

///|
pub impl @caps_desktop_io.NotificationDriver for WatchOsNotificationDriver with fn show(
  self,
  spec,
) {
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      self.active.set(spec.id, true)
      let content = @UserNotifications.UNMutableNotificationContent::alloc().init()
      content.set_title(spec.title)
      content.set_body(spec.body)
      match spec.subtitle {
        Some(sub) => content.set_subtitle(sub)
        None => ()
      }
      let req = @UserNotifications.UNNotificationRequest::request_with_identifier(
        spec.id,
        content=content.as_unnotificationcontent(),
      )
      center.add_notification_request(req, fn(_err) { () })
    }
    None =>
      raise @caps_desktop_io.DesktopIoError::DriverError(
        "UNUserNotificationCenter requires a bundled watchOS app",
      )
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for WatchOsNotificationDriver with fn close(
  self,
  id,
) {
  ignore(self.active.remove(id))
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      let ns_id = @Foundation.ToNSString::to_nsstring(id).as_nsobject()
      let arr : @Foundation.NSArrayOf[@Foundation.NSString] = @Foundation.NSArrayOf::from_nsarray(
        @Foundation.NSArray::array_with_objects_count([ns_id]),
      )
      center.remove_delivered_notifications_with_identifiers(arr)
    }
    None => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for WatchOsNotificationDriver with fn close_all(
  self,
) {
  self.active.clear()
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => center.remove_all_delivered_notifications()
    None => ()
  }
}

///|
