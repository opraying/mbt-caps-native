///|
/// Platform implementation of `opraying/caps` (notification) (AndroidNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidNotificationDriver {
  channel_id : String
  channel_name : String
  active : Map[String, Int32]
  mut next_notif_id : Int32
}

///|
pub fn AndroidNotificationDriver::new(
  channel_id~ : String = "caps_notifications",
  channel_name~ : String = "Notifications",
) -> AndroidNotificationDriver {
  { channel_id, channel_name, active: Map([]), next_notif_id: 1001, }
}

///|
pub fn AndroidNotificationDriver::active_count(
  self : AndroidNotificationDriver,
) -> Int32 {
  self.active.length()
}

///|
fn android_notification_manager(
  ctx : @AndroidContent.Context,
) -> @AndroidApp.NotificationManager? {
  match ctx.get_system_service("notification") {
    Some(obj) =>
      Some(@AndroidApp.NotificationManager::from_jobject(obj.as_jobject()))
    None => None
  }
}

///|
fn ensure_android_notification_channel(
  mgr : @AndroidApp.NotificationManager,
  channel_id : String,
  channel_name : String,
) -> Unit {
  if @AndroidOs.Build_VERSION::get_sdk_int() >= 26 {
    let ch = @AndroidApp.NotificationChannel::new(
      channel_id,
      channel_name,
      @AndroidApp.NotificationManager_IMPORTANCE_DEFAULT,
    )
    mgr.create_notification_channel(ch)
  }
}

///|
pub extend AndroidNotificationDriver with @caps_desktop_io.NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl @caps_desktop_io.NotificationDriver for AndroidNotificationDriver with fn show(
  self,
  spec,
) {
  let nid = match self.active.get(spec.id) {
    Some(existing) => existing
    None => {
      let allocated = self.next_notif_id
      self.next_notif_id += 1
      allocated
    }
  }
  self.active.set(spec.id, nid)
  if !@JniRuntime.is_android() {
    return
  }
  match get_android_context() {
    Some(ctx) =>
      match android_notification_manager(ctx) {
        Some(mgr) => {
          ensure_android_notification_channel(
            mgr,
            self.channel_id,
            self.channel_name,
          )
          let builder = if @AndroidOs.Build_VERSION::get_sdk_int() >= 26 {
            @AndroidApp.Notification_Builder::new_string(ctx, self.channel_id)
          } else {
            @AndroidApp.Notification_Builder::new(ctx)
          }
          let _ = builder
            .set_content_title(spec.title)
            .set_content_text(spec.body)
            .set_small_icon(17301659) // android.R.drawable.ic_dialog_info
          let note = builder.build()
          mgr.notify_string_int_notification(spec.id, nid, note)
        }
        None => ()
      }
    None => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for AndroidNotificationDriver with fn close(
  self,
  id,
) {
  let nid_opt = self.active.get(id)
  self.active.remove(id)
  if !@JniRuntime.is_android() {
    return
  }
  match (get_android_context(), nid_opt) {
    (Some(ctx), Some(nid)) =>
      match android_notification_manager(ctx) {
        Some(mgr) => mgr.cancel_string_int(Some(id), nid)
        None => ()
      }
    _ => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for AndroidNotificationDriver with fn close_all(
  self,
) {
  self.active.clear()
  if !@JniRuntime.is_android() {
    return
  }
  match get_android_context() {
    Some(ctx) =>
      match android_notification_manager(ctx) {
        Some(mgr) => mgr.cancel_all()
        None => ()
      }
    None => ()
  }
}

///|
/// Native Android dialog driver backed by `AlertDialog.Builder` for message
/// boxes, with graceful `Cancelled` fallback for async `OPEN_DOCUMENT` /
/// `CREATE_DOCUMENT` file pickers.
