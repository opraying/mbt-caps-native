///|
/// Platform implementation of `opraying/caps/Push` (WatchOsPushDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsPushDriver {
  mut apns_token : String?
  pending_token_callbacks : Array[(Result[String, String]) -> Unit]
  listeners : Array[(@caps_push.PushMessage) -> Unit]
  categories : Array[@UserNotifications.UNNotificationCategory]
  scheduled : Map[String, @caps_push.ScheduledNotificationSpec]
}

///|
pub fn WatchOsPushDriver::new() -> WatchOsPushDriver {
  {
    apns_token: None,
    pending_token_callbacks: [],
    listeners: [],
    categories: [],
    scheduled: Map([]),
  }
}

///|
pub fn WatchOsPushDriver::notify_push_token(
  self : WatchOsPushDriver,
  token : String,
) -> Unit {
  self.apns_token = Some(token)
  let cbs = self.pending_token_callbacks.copy()
  self.pending_token_callbacks.clear()
  for cb in cbs {
    cb(Ok(token))
  }
}

///|
pub fn WatchOsPushDriver::notify_push_token_data(
  self : WatchOsPushDriver,
  data : @Foundation.NSData,
) -> Unit {
  self.notify_push_token(watchos_hex_encode(data.to_bytes()))
}

///|
pub fn WatchOsPushDriver::notify_push_token_error(
  self : WatchOsPushDriver,
  err : String,
) -> Unit {
  let cbs = self.pending_token_callbacks.copy()
  self.pending_token_callbacks.clear()
  for cb in cbs {
    cb(Err(err))
  }
}

///|
pub fn WatchOsPushDriver::notify_push_message(
  self : WatchOsPushDriver,
  msg : @caps_push.PushMessage,
) -> Unit {
  for cb in self.listeners {
    cb(msg)
  }
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn is_supported(_self) {
  @UserNotifications.UNUserNotificationCenter::current_checked() is Some(_)
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn register_channel(
  self,
  spec,
) {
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
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn request_token(
  self,
  on_token,
) {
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
              if is_watchkit_available() &&
                @WatchKit.WKApplication::static_class() is Some(_) {
                match @WatchKit.WKApplication::shared_application() {
                  Some(app) => app.register_for_remote_notifications()
                  None =>
                    self.notify_push_token_error(
                      "WKApplication::shared_application unavailable on host",
                    )
                }
              } else {
                self.notify_push_token_error(
                  "WKApplication::shared_application unavailable on host",
                )
              }
            } else {
              self.notify_push_token_error(
                "user denied watchOS notification authorization",
              )
            }
        }
      })
    }
    None =>
      on_token(
        Err("UNUserNotificationCenter requires a bundled watchOS application"),
      )
  }
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn on_message(
  self,
  cb,
) {
  self.listeners.push(cb)
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn deliver_local(
  _self,
  msg,
) {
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

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn schedule_local(
  self,
  spec,
) {
  match spec.trigger.validate() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    None =>
      Err("UNUserNotificationCenter requires a bundled watchOS application")
    Some(center) => {
      let content = @UserNotifications.UNMutableNotificationContent::alloc().init()
      content.set_title(spec.title)
      content.set_body(spec.body)
      content.set_sound(
        Some(@UserNotifications.UNNotificationSound::default_sound()),
      )
      let trigger_opt : @UserNotifications.UNNotificationTrigger? = match
        spec.trigger {
        AfterSeconds(secs, repeats) =>
          Some(
            @UserNotifications.UNTimeIntervalNotificationTrigger::trigger_with_time_interval(
              secs.to_double(),
              repeats~,
            ).as_unnotificationtrigger(),
          )
        CalendarMatch(_, _, _, _, _, _, _) => None
      }
      let req = match trigger_opt {
        Some(t) =>
          @UserNotifications.UNNotificationRequest::request_with_identifier(
            spec.id,
            content=content.as_unnotificationcontent(),
            trigger=t,
          )
        None =>
          @UserNotifications.UNNotificationRequest::request_with_identifier(
            spec.id,
            content=content.as_unnotificationcontent(),
          )
      }
      center.add_notification_request(req, fn(_err) { () })
      self.scheduled.set(spec.id, spec)
      Ok(())
    }
  }
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn cancel_scheduled(
  self,
  id,
) {
  let had = self.scheduled.contains(id)
  ignore(self.scheduled.remove(id))
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      let ns_id = @Foundation.NSString::of(id).as_nsobject()
      let arr : @Foundation.NSArrayOf[@Foundation.NSString] = @Foundation.NSArrayOf::from_nsarray(
        @Foundation.NSArray::array_with_objects_count([ns_id]),
      )
      center.remove_pending_notification_requests_with_identifiers(arr)
      had
    }
    None => false
  }
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn cancel_all_scheduled(
  self,
) {
  let count = self.scheduled.length()
  self.scheduled.clear()
  match @UserNotifications.UNUserNotificationCenter::current_checked() {
    Some(center) => {
      center.remove_all_pending_notification_requests()
      count
    }
    None => 0
  }
}

///|
pub impl @caps_push.PushDriver for WatchOsPushDriver with fn list_pending_scheduled(
  self,
) {
  let out : Array[@caps_push.ScheduledNotificationSpec] = []
  self.scheduled.each(fn(_id, spec) { out.push(spec) })
  out
}

// ============================================================================
// 10. Speech (`AVFAudio` `AVSpeechSynthesizer` TTS; honest STT unavailable)
// ============================================================================

///|
