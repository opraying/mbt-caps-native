///|
/// Platform implementation of `opraying/caps` (notification) (MacosNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
///
/// The system only shows notifications of an app bundle the user has allowed to
/// send them: `show` asks the first time, and reports a refusal as `Failed`.
pub struct MacosNotificationDriver {
  headless : Bool
  active : Map[String, Bool]
  priv wake : () -> Unit
  priv listeners : Array[(@caps_desktop_io.NotificationEvent) -> Unit]
  priv delegate : Ref[@UserNotifications.UNUserNotificationCenterDelegate?]
}

///|
pub fn MacosNotificationDriver::new(
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
) -> MacosNotificationDriver {
  { headless, active: Map([]), wake, listeners: [], delegate: Ref(None), }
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
  on_event,
}

///|
/// Categories live in one set per app: setting it replaces those of the others.
let macos_notification_categories : Map[
  String,
  @UserNotifications.UNNotificationCategory,
] = Map([])

///|
fn macos_add_notification_category(
  center : @UserNotifications.UNUserNotificationCenter,
  id : String,
  category : @UserNotifications.UNNotificationCategory,
) -> Unit {
  macos_notification_categories.set(id, category)
  center.set_notification_categories(
    @Foundation.NSSetOf::from_array(
      macos_notification_categories.values().collect()[:],
    ),
  )
}

///|
fn MacosNotificationDriver::report(
  self : MacosNotificationDriver,
  ev : @caps_desktop_io.NotificationEvent,
) -> Unit {
  if !(ev is (Action(..) | Shown(..))) {
    self.active.remove(ev.id())
  }
  for call in self.listeners.copy() {
    call(ev)
  }
  (self.wake)()
}

///|
/// Show notifications while the app is in front too, and hear what the user does
/// with them.
fn MacosNotificationDriver::attach(
  self : MacosNotificationDriver,
  center : @UserNotifications.UNUserNotificationCenter,
) -> Unit {
  guard self.delegate.val is None else { return }
  let delegate = @UserNotifications.UNUserNotificationCenterDelegate::implement(fn(
      decl,
    ) {
      decl
      |> @UserNotifications.UNUserNotificationCenterDelegate::on_will_present_notification(fn(
          _me,
          _center,
          _note,
          done,
        ) {
          done(
            @UserNotifications.UNNotificationPresentationOptions::banner() |
            @UserNotifications.UNNotificationPresentationOptions::list() |
            @UserNotifications.UNNotificationPresentationOptions::sound(),
          )
        },
      )
      |> @UserNotifications.UNUserNotificationCenterDelegate::on_did_receive_notification_response(fn(
          _me,
          _center,
          response,
          done,
        ) {
          let id = response.notification().request().identifier()
          let action = response.action_identifier()
          self.report(
            if Some(action) ==
              @UserNotifications.un_notification_default_action_identifier() {
              Clicked(id~)
            } else if Some(action) ==
              @UserNotifications.un_notification_dismiss_action_identifier() {
              Closed(id~, reason="dismissed")
            } else {
              Action(id~, action_id=action)
            },
          )
          done()
        },
      )
    },
  )
  // The center does not keep its delegate alive.
  self.delegate.val = Some(delegate)
  center.set_delegate(Some(delegate))
}

///|
pub impl @caps_desktop_io.NotificationDriver for MacosNotificationDriver with fn on_event(
  self,
  handler,
) {
  self.listeners.push(handler)
  if !self.headless &&
    @UserNotifications.UNUserNotificationCenter::current_checked()
    is Some(center) {
    self.attach(center)
  }
  () => self.listeners.retain(fn(h) { !physical_equal(h, handler) })
}

///|
pub impl @caps_desktop_io.NotificationDriver for MacosNotificationDriver with fn show(
  self,
  spec,
) {
  if self.headless {
    self.active.set(spec.id, true)
    return
  }
  guard @UserNotifications.UNUserNotificationCenter::current_checked()
    is Some(center) else {
    raise @caps_desktop_io.DesktopIoError::DriverError(
      "macOS shows notifications of an app bundle only",
    )
  }
  self.attach(center)
  self.active.set(spec.id, true)
  let content = @UserNotifications.UNMutableNotificationContent::alloc().init()
  content.set_title(spec.title)
  content.set_body(spec.body)
  if spec.subtitle is Some(sub) {
    content.set_subtitle(sub)
  }
  if !spec.silent {
    content.set_sound(
      Some(@UserNotifications.UNNotificationSound::default_sound()),
    )
  }
  // A category carries the action buttons, and makes a dismissal known.
  let category = "caps:" +
    spec.actions.map(a => "\{a.id}=\{a.label}").join("\n")
  if !macos_notification_categories.contains(category) {
    macos_add_notification_category(
      center,
      category,
      @UserNotifications.UNNotificationCategory::category_with_identifier(
        category,
        actions=@Foundation.NSArrayOf::from_array(
          spec.actions.map(a => {
            @UserNotifications.UNNotificationAction::action_with_identifier_title_options(
              a.id,
              a.label,
            )
          })[:],
        ),
        intent_identifiers=@Foundation.NSArrayOf::empty(),
        options=@UserNotifications.UNNotificationCategoryOptions::custom_dismiss_action(),
      ),
    )
  }
  content.set_category_identifier(category)
  let id = spec.id
  let request = @UserNotifications.UNNotificationRequest::request_with_identifier(
    id,
    content=content.as_unnotificationcontent(),
  )
  // Asks the user the first time only.
  center.request_authorization_with_options(
    @UserNotifications.UNAuthorizationOptions::alert() |
    @UserNotifications.UNAuthorizationOptions::sound() |
    @UserNotifications.UNAuthorizationOptions::badge(),
    fn(granted, _err) {
      guard self.active.contains(id) else { return }
      if !granted {
        self.report(
          Failed(
            id~,
            reason="Notifications are turned off for this app in System Settings",
          ),
        )
        return
      }
      center.add_notification_request(request, fn(err) {
        self.report(
          match err {
            Some(err) =>
              Failed(id~, reason=@apple_common.apple_error_message(err))
            None => Shown(id~)
          },
        )
      })
    },
  )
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
  if @UserNotifications.UNUserNotificationCenter::current_checked()
    is Some(center) {
    let ns_id = @Foundation.ToNSString::to_nsstring(id).as_nsobject()
    let arr : @Foundation.NSArrayOf[@Foundation.NSString] = @Foundation.NSArrayOf::from_nsarray(
      @Foundation.NSArray::array_with_objects_count([ns_id]),
    )
    center.remove_delivered_notifications_with_identifiers(arr)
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
  if @UserNotifications.UNUserNotificationCenter::current_checked()
    is Some(center) {
    center.remove_all_delivered_notifications()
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
