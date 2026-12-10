///|
/// Platform implementation of `opraying/caps/Push` (MacosPushDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosPushDriver {
  headless : Bool
  fallback : @caps_push.MemoryPushDriver
  mut apns_token : String?
  pending_token_callbacks : Array[(Result[String, String]) -> Unit]
  listeners : Array[(@caps_push.PushMessage) -> Unit]
  categories : Array[@UserNotifications.UNNotificationCategory]
}

///|
pub fn MacosPushDriver::new(headless~ : Bool = false) -> MacosPushDriver {
  {
    headless,
    fallback: @caps_push.MemoryPushDriver::new(),
    apns_token: None,
    pending_token_callbacks: [],
    listeners: [],
    categories: [],
  }
}

///|
/// Bridge callback invoked from `NSApplicationDelegate` when APNs returns a device token.
pub fn MacosPushDriver::notify_push_token(
  self : MacosPushDriver,
  token : String,
) -> Unit {
  self.apns_token = Some(token)
  self.fallback.set_token(token)
  let cbs = self.pending_token_callbacks.copy()
  self.pending_token_callbacks.clear()
  for cb in cbs {
    cb(Ok(token))
  }
}

///|
/// Bridge callback converting raw APNs `NSData` device token bytes into hex.
pub fn MacosPushDriver::notify_push_token_data(
  self : MacosPushDriver,
  data : @Foundation.NSData,
) -> Unit {
  self.notify_push_token(macos_hex_encode_bytes(data.to_bytes()))
}

///|
/// Bridge callback invoked when APNs registration fails.
pub fn MacosPushDriver::notify_push_token_error(
  self : MacosPushDriver,
  err : String,
) -> Unit {
  let cbs = self.pending_token_callbacks.copy()
  self.pending_token_callbacks.clear()
  for cb in cbs {
    cb(Err(err))
  }
}

///|
/// Bridge callback delivering an incoming APNs/UNUserNotificationCenter push payload.
pub fn MacosPushDriver::notify_push_message(
  self : MacosPushDriver,
  msg : @caps_push.PushMessage,
) -> Unit {
  for cb in self.listeners {
    cb(msg)
  }
}

///|
pub impl @caps_push.PushDriver for MacosPushDriver with fn is_supported(self) {
  if self.headless {
    @caps_push.PushDriver::is_supported(self.fallback)
  } else {
    @UserNotifications.UNUserNotificationCenter::current_checked() is Some(_)
  }
}

///|
pub impl @caps_push.PushDriver for MacosPushDriver with fn register_channel(
  self,
  spec,
) {
  if self.headless {
    return @caps_push.PushDriver::register_channel(self.fallback, spec)
  }
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      let cat = @UserNotifications.UNNotificationCategory::category_with_identifier(
        spec.id,
        actions=@Foundation.NSArrayOf::empty(),
        intent_identifiers=@Foundation.NSArrayOf::empty(),
      )
      self.categories.push(cat)
      center.set_notification_categories(
        @Foundation.NSSetOf::from_array(self.categories[:]),
      )
      true
    }
    None => false
  }
}

///|
pub impl @caps_push.PushDriver for MacosPushDriver with fn request_token(
  self,
  on_token,
) {
  if self.headless {
    @caps_push.PushDriver::request_token(self.fallback, on_token)
    return
  }
  match self.apns_token {
    Some(tok) if tok != "" => {
      on_token(Ok(tok))
      return
    }
    _ => ()
  }
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      self.pending_token_callbacks.push(on_token)
      let opts = @UserNotifications.UNAuthorizationOptions::alert() |
        @UserNotifications.UNAuthorizationOptions::badge() |
        @UserNotifications.UNAuthorizationOptions::sound()
      center.request_authorization_with_options(opts, fn(granted, err_opt) {
        match err_opt {
          Some(err) => self.notify_push_token_error(err.to_string())
          None =>
            if granted {
              @AppKit.NSApplication::shared_application().register_for_remote_notifications()
            } else {
              self.notify_push_token_error(
                "user denied macOS notification authorization",
              )
            }
        }
      })
    }
    None =>
      on_token(
        Err("UNUserNotificationCenter requires a signed macOS app bundle"),
      )
  }
}

///|
pub impl @caps_push.PushDriver for MacosPushDriver with fn on_message(self, cb) {
  self.listeners.push(cb)
}

///|
pub impl @caps_push.PushDriver for MacosPushDriver with fn deliver_local(
  self,
  msg,
) {
  if self.headless {
    return @caps_push.PushDriver::deliver_local(self.fallback, msg)
  }
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      let content = @UserNotifications.UNMutableNotificationContent::alloc().init()
      content.set_title(msg.title)
      content.set_body(msg.body)
      if msg.channel_id != "" {
        content.set_category_identifier(msg.channel_id)
      }
      content.set_sound(
        Some(@UserNotifications.UNNotificationSound::default_sound()),
      )
      let req = @UserNotifications.UNNotificationRequest::request_with_identifier(
        msg.id,
        content=content.as_unnotificationcontent(),
      )
      center.add_notification_request(req, fn(_err) { () })
      true
    }
    None => false
  }
}
