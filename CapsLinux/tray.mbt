///|
/// Platform implementation of `opraying/caps/Tray` (LinuxTrayDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxTrayDriver {
  priv headless : Bool
  priv conn_provider : () -> @Gio.DBusConnection?
  priv scope_provider : () -> @LinuxRuntime.AsyncScope?
  priv wake : () -> Unit
  priv slots : Map[String, LinuxTraySlot]
}

///|
pub fn LinuxTrayDriver::default_session_bus() -> @Gio.DBusConnection? {
  Some(@Gio.bus_get_sync(@Gio.BusType::Session)) catch {
    _ => None
  }
}

///|
pub fn LinuxTrayDriver::new(
  headless~ : Bool = false,
  conn_provider~ : () -> @Gio.DBusConnection? = LinuxTrayDriver::default_session_bus,
  scope_provider~ : () -> @LinuxRuntime.AsyncScope? = fn() { None },
  wake~ : () -> Unit = fn() { () },
) -> LinuxTrayDriver {
  { headless, conn_provider, scope_provider, wake, slots: Map([]), }
}

///|
pub fn LinuxTrayDriver::object_path_for(
  self : LinuxTrayDriver,
  id : String,
) -> String? {
  self.slots.get(id).map(fn(s) { s.sni.object_path() })
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn create(
  self,
  id,
  title,
  tooltip,
  icon_name,
  on_tray_event,
) {
  if self.headless {
    return Err("system tray disabled in headless mode")
  }
  let conn = match (self.conn_provider)() {
    Some(c) => c
    None => return Err("D-Bus session bus unavailable for StatusNotifierItem")
  }
  @caps_tray.TrayDriver::destroy(self, id)
  let seg = sanitize_dbus_segment(id)
  let obj_path = "/org/opraying/caps/Tray/\{seg}"
  let menu_path = "/org/opraying/caps/Tray/\{seg}/MenuBar"
  let slots_ref = self.slots
  let wake = self.wake
  try {
    let sni = @Gio.StatusNotifierItem::export_on(
      conn,
      id="app-\{seg}",
      title~,
      icon_name=icon_name.unwrap_or(""),
      tooltip_title=tooltip,
      object_path=obj_path,
      menu_path~,
      on_activate=fn(x, y) {
        on_tray_event(
          @caps_tray.TrayEvent::TrayActivate(x=x.to_double(), y=y.to_double()),
        )
        wake()
      },
      on_secondary_activate=fn(x, y) {
        on_tray_event(
          @caps_tray.TrayEvent::TraySecondaryActivate(
            x=x.to_double(),
            y=y.to_double(),
          ),
        )
        wake()
      },
      on_context_menu=fn(x, y) {
        on_tray_event(
          @caps_tray.TrayEvent::ContextMenu(x=x.to_double(), y=y.to_double()),
        )
        wake()
      },
      on_menu_click=fn(cmd_id) {
        match slots_ref.get(id) {
          Some(slot) =>
            match (slot.cmd_map.get(cmd_id), slot.on_item_click) {
              (Some(item_id), Some(cb)) => {
                cb(item_id)
                wake()
              }
              _ => ()
            }
          None => ()
        }
      },
    )
    self.slots.set(id, { sni, cmd_map: Map([]), on_item_click: None, })
    match (self.scope_provider)() {
      Some(scope) =>
        scope.spawn_bg(async fn() { ignore(sni.register_with_watcher_async()) })
      None => ()
    }
    Ok(())
  } catch {
    err => Err("StatusNotifierItem::export_on failed: \{err}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_title(
  self,
  id,
  title,
) {
  match self.slots.get(id) {
    Some(slot) => {
      slot.sni.set_title(title)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_tooltip(
  self,
  id,
  tooltip,
) {
  match self.slots.get(id) {
    Some(slot) => {
      slot.sni.set_tooltip(tooltip)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_icon_name(
  self,
  id,
  icon_name,
) {
  match self.slots.get(id) {
    Some(slot) => {
      slot.sni.set_icon_name(icon_name.unwrap_or(""))
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_icon_rgba8(
  self,
  id,
  w,
  h,
  rgba,
) {
  if w <= 0 || h <= 0 || rgba.length() < w * h * 4 {
    return Err("invalid RGBA8 tray icon dimensions")
  }
  match self.slots.get(id) {
    Some(slot) => {
      let pix = @Gio.TrayPixmap::from_rgba8(w, h, rgba)
      slot.sni.set_icon_pixmap(Some(pix))
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_status(
  self,
  id,
  status,
) {
  match self.slots.get(id) {
    Some(slot) => {
      let s : @Gio.TrayStatus = match status {
        Active => Active
        Attention => NeedsAttention
        Passive => Passive
      }
      slot.sni.set_status(s)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_menu(
  self,
  id,
  items,
  on_item_click,
) {
  match self.slots.get(id) {
    Some(slot) => {
      let (gitems, id_map) = to_linux_sni_menu_items(items)
      slot.cmd_map = id_map
      slot.on_item_click = Some(on_item_click)
      slot.sni.set_menu_items(gitems)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn set_visible(
  self,
  id,
  visible,
) {
  match self.slots.get(id) {
    Some(slot) => {
      slot.sni.set_status(if visible { Active } else { Passive })
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn destroy(self, id) {
  match self.slots.get(id) {
    Some(slot) => {
      slot.sni.unregister()
      ignore(self.slots.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_tray.TrayDriver for LinuxTrayDriver with fn destroy_all(self) {
  self.slots.each(fn(_k, slot) { slot.sni.unregister() })
  self.slots.clear()
}

///|
priv struct LinuxHotkeySlot {
  id : String
  trigger : String
  on_trigger : () -> Unit
  sub : @LinuxRuntime.Subscription?
}

///|
/// Linux XDG Desktop Portal `GlobalShortcuts` hotkey driver with graceful CI/headless fallback.
