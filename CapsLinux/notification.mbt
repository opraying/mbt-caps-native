///|
/// Platform implementation of `opraying/caps` (notification) (LinuxNotificationDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxNotificationDriver {
  app_name : String
  active : Map[String, @Notify.Notification]
}

///|
pub fn LinuxNotificationDriver::new(
  app_name~ : String = "app",
) -> LinuxNotificationDriver {
  { app_name, active: Map([]), }
}

///|
pub fn LinuxNotificationDriver::active_count(
  self : LinuxNotificationDriver,
) -> Int32 {
  self.active.length()
}

///|
pub extend LinuxNotificationDriver with @caps_desktop_io.NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl @caps_desktop_io.NotificationDriver for LinuxNotificationDriver with fn show(
  self,
  spec,
) {
  if !@Notify.is_initted() {
    ignore(@Notify.init_(self.app_name))
  }
  let note = @Notify.Notification::new(spec.title, body=spec.body)
  self.active.set(spec.id, note)
  ignore(note.show()) catch {
    _ => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for LinuxNotificationDriver with fn close(
  self,
  id,
) {
  match self.active.get(id) {
    Some(note) => {
      ignore(note.close()) catch {
        _ => ()
      }
      self.active.remove(id)
    }
    None => ()
  }
}

///|
pub impl @caps_desktop_io.NotificationDriver for LinuxNotificationDriver with fn close_all(
  self,
) {
  let keys : Array[String] = []
  self.active.each(fn(k, _v) { keys.push(k) })
  for k in keys {
    @caps_desktop_io.NotificationDriver::close(self, k)
  }
}

///|
/// Attach a GTK4 `@Gtk.DropTarget` accepting `GdkFileList` onto `widget`.
pub fn attach_gtk_drop_target(
  widget : &@Gtk.IsWidget,
  on_drop : (@caps_desktop_io.FileDropEvent) -> Unit,
) -> @Gtk.DropTarget {
  let target = @Gtk.DropTarget::new(
    @Gdk.FileList::static_gtype(),
    actions=@Gdk.DragAction::copy(),
  )
  ignore(
    target.connect_enter(fn(_t, x, y) {
      on_drop({
        kind: @caps_desktop_io.FileDropEventKind::Enter,
        x,
        y,
        paths: [],
        mime_types: ["text/uri-list"],
      })
      @Gdk.DragAction::copy()
    }),
  )
  ignore(
    target.connect_motion(fn(_t, x, y) {
      on_drop({
        kind: @caps_desktop_io.FileDropEventKind::Over,
        x,
        y,
        paths: [],
        mime_types: ["text/uri-list"],
      })
      @Gdk.DragAction::copy()
    }),
  )
  ignore(
    target.connect_leave(fn(_t) {
      on_drop({
        kind: @caps_desktop_io.FileDropEventKind::Leave,
        x: 0.0,
        y: 0.0,
        paths: [],
        mime_types: [],
      })
    }),
  )
  ignore(
    target.connect_drop(fn(_t, val, x, y) {
      let paths : Array[String] = match val.dup_string() {
        Some(s) if s != "" => [s]
        _ => []
      }
      on_drop({
        kind: @caps_desktop_io.FileDropEventKind::Drop,
        x,
        y,
        paths,
        mime_types: ["text/uri-list"],
      })
      true
    }),
  )
  widget.add_controller(target)
  target
}
