///|
/// Platform implementation of `opraying/caps` (notification) (IosNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosNotificationDriver {
  active : Map[String, Bool]
}

///|
pub fn IosNotificationDriver::new() -> IosNotificationDriver {
  { active: Map([]), }
}

///|
pub extend IosNotificationDriver with @caps_desktop_io.NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl @caps_desktop_io.NotificationDriver for IosNotificationDriver with fn show(
  self,
  spec,
) {
  self.active.set(spec.id, true)
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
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
    None => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for IosNotificationDriver with fn close(
  self,
  id,
) {
  self.active.remove(id)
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
pub impl @caps_desktop_io.NotificationDriver for IosNotificationDriver with fn close_all(
  self,
) {
  self.active.clear()
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => center.remove_all_delivered_notifications()
    None => ()
  }
}

///|
/// Native iOS dialog driver backed by `UIAlertController` for message boxes,
/// with graceful `Cancelled` fallback for synchronous file open/save prompts.
