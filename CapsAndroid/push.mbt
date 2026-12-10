///|
/// Platform implementation of `opraying/caps/Push` (AndroidPushDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidPushDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_push.MemoryPushDriver
  priv mut cached_token : String?
  priv pending_token_cbs : Array[(Result[String, String]) -> Unit]
  priv listeners : Array[(@caps_push.PushMessage) -> Unit]
  priv mut next_notif_id : Int32
}

///|
pub fn AndroidPushDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidPushDriver {
  {
    headless,
    context,
    mem: @caps_push.MemoryPushDriver::new(supported=true),
    cached_token: None,
    pending_token_cbs: [],
    listeners: [],
    next_notif_id: 9000,
  }
}

///|
/// Called by the app's FCM / OEM push service shell hook when a push registration
/// token is minted or refreshed.
pub fn AndroidPushDriver::notify_push_token(
  self : AndroidPushDriver,
  token : Result[String, String],
) -> Unit {
  match token {
    Ok(t) => {
      self.cached_token = Some(t)
      self.mem.set_token(t)
    }
    Err(_) => ()
  }
  let cbs = self.pending_token_cbs.copy()
  self.pending_token_cbs.clear()
  for cb in cbs {
    cb(token)
  }
}

///|
/// Called by the app's FCM / OEM push service shell hook when a push payload arrives.
pub fn AndroidPushDriver::notify_push_message(
  self : AndroidPushDriver,
  msg : @caps_push.PushMessage,
) -> Unit {
  for cb in self.listeners {
    cb(msg)
  }
  self.mem.simulate_incoming(msg)
}

///|
fn AndroidPushDriver::notification_manager(
  self : AndroidPushDriver,
) -> @AndroidApp.NotificationManager? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  let ctx_opt = match self.context {
    Some(c) => Some(c)
    None => get_android_context()
  }
  match ctx_opt {
    Some(ctx) =>
      match
        ctx.get_system_service(@AndroidContent.Context_NOTIFICATION_SERVICE) {
        Some(svc) => @AndroidApp.NotificationManager::cast(svc)
        None => None
      }
    None => None
  }
}

///|
pub impl @caps_push.PushDriver for AndroidPushDriver with fn is_supported(self) {
  if self.headless {
    return @caps_push.PushDriver::is_supported(self.mem)
  }
  @JniRuntime.is_android() && self.notification_manager() is Some(_)
}

///|
pub impl @caps_push.PushDriver for AndroidPushDriver with fn register_channel(
  self,
  spec,
) {
  if self.headless {
    return @caps_push.PushDriver::register_channel(self.mem, spec)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.notification_manager() {
    Some(nm) => {
      let imp = match spec.importance {
        Low => @AndroidApp.NotificationManager_IMPORTANCE_LOW
        Default => @AndroidApp.NotificationManager_IMPORTANCE_DEFAULT
        High => @AndroidApp.NotificationManager_IMPORTANCE_HIGH
      }
      let ch = @AndroidApp.NotificationChannel::new(spec.id, spec.name, imp)
      nm.create_notification_channel(ch)
      @JniRuntime.check_jni() catch {
        _ => return false
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_push.PushDriver for AndroidPushDriver with fn request_token(
  self,
  on_token,
) {
  if self.headless {
    @caps_push.PushDriver::request_token(self.mem, on_token)
    return
  }
  if !@JniRuntime.is_android() {
    on_token(Err("Android push token requires Android JNI runtime"))
    return
  }
  match self.cached_token {
    Some(t) => on_token(Ok(t))
    None => self.pending_token_cbs.push(on_token)
  }
}

///|
pub impl @caps_push.PushDriver for AndroidPushDriver with fn on_message(
  self,
  cb,
) {
  if self.headless {
    @caps_push.PushDriver::on_message(self.mem, cb)
  } else {
    self.listeners.push(cb)
  }
}

///|
pub impl @caps_push.PushDriver for AndroidPushDriver with fn deliver_local(
  self,
  msg,
) {
  if self.headless {
    return @caps_push.PushDriver::deliver_local(self.mem, msg)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  let ctx_opt = match self.context {
    Some(c) => Some(c)
    None => get_android_context()
  }
  match (ctx_opt, self.notification_manager()) {
    (Some(ctx), Some(nm)) => {
      let builder = @AndroidApp.Notification_Builder::new_string(
        ctx,
        msg.channel_id,
      )
      ignore(builder.set_content_title(msg.title))
      ignore(builder.set_content_text(msg.body))
      ignore(builder.set_small_icon(17301659)) // android.R.drawable.ic_dialog_info
      let notif = builder.build()
      let id = self.next_notif_id
      self.next_notif_id += 1
      nm.notify(id, notif)
      @JniRuntime.check_jni() catch {
        _ => return false
      }
      true
    }
    _ => false
  }
}
