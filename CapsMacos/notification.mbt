///|
/// Platform implementation of `opraying/caps` (notification) (MacosNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosNotificationDriver {
  headless : Bool
  active : Map[String, Bool]
}

///|
pub fn MacosNotificationDriver::new(
  headless~ : Bool = false,
) -> MacosNotificationDriver {
  { headless, active: Map([]), }
}

///|
pub fn MacosNotificationDriver::active_count(
  self : MacosNotificationDriver,
) -> Int32 {
  self.active.length()
}

///|
pub extend MacosNotificationDriver with @caps_desktop_io.NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl @caps_desktop_io.NotificationDriver for MacosNotificationDriver with fn show(
  self,
  spec,
) {
  self.active.set(spec.id, true)
  if self.headless {
    return
  }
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
pub impl @caps_desktop_io.NotificationDriver for MacosNotificationDriver with fn close(
  self,
  id,
) {
  self.active.remove(id)
  if self.headless {
    return
  }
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
pub impl @caps_desktop_io.NotificationDriver for MacosNotificationDriver with fn close_all(
  self,
) {
  self.active.clear()
  if self.headless {
    return
  }
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => center.remove_all_delivered_notifications()
    None => ()
  }
}

///|
fn macos_basename_without_app_suffix(path : String) -> String {
  let mut last_slash = -1
  let chars : Array[Char] = []
  for i, c in path {
    chars.push(c)
    if c == '/' {
      last_slash = i
    }
  }
  let start = last_slash + 1
  let mut end = chars.length()
  if end >= start + 4 &&
    chars[end - 4] == '.' &&
    chars[end - 3] == 'a' &&
    chars[end - 2] == 'p' &&
    chars[end - 1] == 'p' {
    end -= 4
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Native macOS application launcher backed by `NSWorkspace`
/// (`frontmostApplication`, `URLForApplicationWithBundleIdentifier:`,
/// `openApplicationAtURL:configuration:completionHandler:`) and
/// `NSFileManager` / `NSBundle` scanning of `/Applications` and
/// `/System/Applications`.
