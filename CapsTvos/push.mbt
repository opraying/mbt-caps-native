///|
/// Platform implementation of `opraying/caps/Push` (TvOsPushDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsPushDriver {
  priv mem : @caps_push.MemoryPushDriver?
  priv mut apns_token : String?
  priv pending_token_callbacks : Array[(Result[String, String]) -> Unit]
  priv listeners : Array[(@caps_push.PushMessage) -> Unit]
  priv categories : Array[@UserNotifications.UNNotificationCategory]
}

///|
pub fn TvOsPushDriver::new(headless~ : Bool = false) -> TvOsPushDriver {
  let mem = if headless {
    Some(@caps_push.MemoryPushDriver::new())
  } else {
    None
  }
  {
    mem,
    apns_token: None,
    pending_token_callbacks: [],
    listeners: [],
    categories: [],
  }
}

///|
pub fn TvOsPushDriver::notify_push_token(
  self : TvOsPushDriver,
  token : String,
) -> Unit {
  self.apns_token = Some(token)
  match self.mem {
    Some(m) => m.set_token(token)
    None => ()
  }
  let cbs = self.pending_token_callbacks.copy()
  self.pending_token_callbacks.clear()
  for cb in cbs {
    cb(Ok(token))
  }
}

///|
pub fn TvOsPushDriver::notify_push_token_data(
  self : TvOsPushDriver,
  data : @Foundation.NSData,
) -> Unit {
  self.notify_push_token(tvos_hex_encode_bytes(data.to_bytes()))
}

///|
pub fn TvOsPushDriver::notify_push_token_error(
  self : TvOsPushDriver,
  err : String,
) -> Unit {
  let cbs = self.pending_token_callbacks.copy()
  self.pending_token_callbacks.clear()
  for cb in cbs {
    cb(Err(err))
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn is_supported(self) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::is_supported(m)
    None =>
      @UserNotifications.UNUserNotificationCenter::static_class() is Some(_)
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn register_channel(
  self,
  spec,
) {
  match self.mem {
    Some(m) => return @caps_push.PushDriver::register_channel(m, spec)
    None => ()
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
pub impl @caps_push.PushDriver for TvOsPushDriver with fn request_token(
  self,
  on_token,
) {
  match self.mem {
    Some(m) => {
      @caps_push.PushDriver::request_token(m, on_token)
      return
    }
    None => ()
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
      // tvOS supports badge-only UserNotifications authorization (no alert banners).
      let opts = @UserNotifications.UNAuthorizationOptions::badge()
      center.request_authorization_with_options(opts, fn(granted, err_opt) {
        match err_opt {
          Some(err) => self.notify_push_token_error(err.to_string())
          None =>
            if granted {
              if is_uikit_available() {
                match @UIKit.UIApplication::shared_application() {
                  Some(app) => app.register_for_remote_notifications()
                  None =>
                    self.notify_push_token_error(
                      "UIApplication::shared_application unavailable",
                    )
                }
              } else {
                self.notify_push_token_error(
                  "tvOS UIApplication unavailable for APNs registration",
                )
              }
            } else {
              self.notify_push_token_error(
                "user denied tvOS badge notification authorization",
              )
            }
        }
      })
    }
    None =>
      on_token(Err("UNUserNotificationCenter unavailable on non-bundled host"))
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn on_message(self, cb) {
  self.listeners.push(cb)
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn deliver_local(
  self,
  msg,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::deliver_local(m, msg)
    None =>
      // tvOS does not present local alert/banner notifications (badge-only).
      false
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn schedule_local(
  self,
  spec,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::schedule_local(m, spec)
    None =>
      Err(
        "tvOS UserNotifications supports badge-only notifications; alert/banner local scheduling is unavailable",
      )
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn cancel_scheduled(
  self,
  id,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::cancel_scheduled(m, id)
    None => {
      match @UserNotifications.UNUserNotificationCenter::current_checked() {
        Some(center) => {
          let arr = @Foundation.NSArrayOf::from_array(
            [@Foundation.NSString::of(id)][:],
          )
          center.remove_pending_notification_requests_with_identifiers(arr)
        }
        None => ()
      }
      false
    }
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn cancel_all_scheduled(
  self,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::cancel_all_scheduled(m)
    None => {
      match @UserNotifications.UNUserNotificationCenter::current_checked() {
        Some(center) => center.remove_all_pending_notification_requests()
        None => ()
      }
      0
    }
  }
}

///|
pub impl @caps_push.PushDriver for TvOsPushDriver with fn list_pending_scheduled(
  self,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::list_pending_scheduled(m)
    None => []
  }
}

// ============================================================================
// 5. TvOsBluetoothDriver (Central-only `CoreBluetooth`; peripheral -> Err)
// ============================================================================

///|
const TVOS_BLE_CENTRAL_ONLY_MSG : String = "tvOS CoreBluetooth is Central-only; peripheral advertising is unavailable"

///|
