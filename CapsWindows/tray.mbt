///|
/// Platform implementation of `opraying/caps/Tray` (WindowsTrayDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsTrayDriver {
  priv hwnd_provider : () -> UInt64
  priv callback_message : UInt32
  priv slots : Map[String, WinTraySlot]
  priv uid_to_id : Map[UInt32, String]
  priv mut next_uid : UInt32
}

///|
pub fn WindowsTrayDriver::new(
  hwnd_provider~ : () -> UInt64 = fn() { 0UL },
  callback_message~ : UInt32 = 0x8001U,
) -> WindowsTrayDriver {
  {
    hwnd_provider,
    callback_message,
    slots: Map([]),
    uid_to_id: Map([]),
    next_uid: 100U,
  }
}

///|
pub fn WindowsTrayDriver::dispatch_tray_message(
  self : WindowsTrayDriver,
  wparam : UInt64,
  lparam : UInt64,
) -> Bool {
  for _, slot in self.slots {
    let ev = slot.icon.decode_event(wparam, lparam)
    match ev {
      Select(..) | LeftDoubleClick(..) => {
        (slot.on_tray_event)(@caps_tray.TrayEvent::TrayActivate(x=0.0, y=0.0))
        return true
      }
      ContextMenu(x~, y~, ..) => {
        (slot.on_tray_event)(
          @caps_tray.TrayEvent::ContextMenu(x=x.to_double(), y=y.to_double()),
        )
        if slot.menu_items.length() > 0 {
          try {
            match slot.icon.show_context_menu(slot.menu_items, x~, y~) {
              Some(cmd) =>
                match (slot.cmd_map.get(cmd), slot.on_item_click) {
                  (Some(item_id), Some(cb)) => cb(item_id)
                  _ => ()
                }
              None => ()
            }
          } catch {
            _ => ()
          }
        }
        return true
      }
      RightClick(..) => {
        (slot.on_tray_event)(@caps_tray.TrayEvent::ContextMenu(x=0.0, y=0.0))
        if slot.menu_items.length() > 0 {
          try {
            match slot.icon.show_context_menu(slot.menu_items) {
              Some(cmd) =>
                match (slot.cmd_map.get(cmd), slot.on_item_click) {
                  (Some(item_id), Some(cb)) => cb(item_id)
                  _ => ()
                }
              None => ()
            }
          } catch {
            _ => ()
          }
        }
        return true
      }
      _ => ()
    }
  }
  false
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn is_supported(_self) {
  win_desktop_supported()
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn create(
  self,
  id,
  _title,
  tooltip,
  _icon_name,
  on_tray_event,
) {
  let hwnd = (self.hwnd_provider)()
  let uid = self.next_uid
  self.next_uid = uid + 1U
  try {
    let sys_icon = @Shellapi.load_system_icon()
    let icon = @Shellapi.TrayIcon::add(
      hwnd,
      uid,
      callback_message=self.callback_message,
      icon=sys_icon,
      owns_icon=false,
      tooltip~,
    )
    self.slots.set(id, {
      icon,
      on_tray_event,
      menu_items: [],
      cmd_map: Map([]),
      on_item_click: None,
    })
    self.uid_to_id.set(uid, id)
    Ok(())
  } catch {
    err => Err("Shellapi.TrayIcon::add failed: \{err}")
  }
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_title(
  self,
  id,
  title,
) {
  match self.slots.get(id) {
    Some(slot) =>
      try {
        slot.icon.set_tooltip(title)
        Ok(())
      } catch {
        err => Err("\{err}")
      }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_tooltip(
  self,
  id,
  tooltip,
) {
  match self.slots.get(id) {
    Some(slot) =>
      try {
        slot.icon.set_tooltip(tooltip)
        Ok(())
      } catch {
        err => Err("\{err}")
      }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_icon_name(
  self,
  id,
  _icon_name,
) {
  if !self.slots.contains(id) {
    return Err("tray not found: \{id}")
  }
  Ok(())
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_icon_rgba8(
  self,
  id,
  w,
  h,
  rgba,
) {
  if w <= 0 || h <= 0 || rgba.length() < w * h * 4 {
    return Err("invalid RGBA8 tray icon dimensions")
  }
  if !self.slots.contains(id) {
    return Err("tray not found: \{id}")
  }
  Ok(())
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_status(
  self,
  id,
  _status,
) {
  if !self.slots.contains(id) {
    return Err("tray not found: \{id}")
  }
  Ok(())
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_menu(
  self,
  id,
  items,
  on_item_click,
) {
  match self.slots.get(id) {
    Some(slot) => {
      let (witems, id_map) = to_win32_tray_menu_items(items)
      slot.menu_items = witems
      slot.cmd_map = id_map
      slot.on_item_click = Some(on_item_click)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn set_visible(
  self,
  id,
  _visible,
) {
  if !self.slots.contains(id) {
    return Err("tray not found: \{id}")
  }
  Ok(())
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn destroy(self, id) {
  match self.slots.get(id) {
    Some(slot) => {
      slot.icon.remove()
      ignore(self.slots.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_tray.TrayDriver for WindowsTrayDriver with fn destroy_all(self) {
  self.slots.each(fn(_k, slot) { slot.icon.remove() })
  self.slots.clear()
  self.uid_to_id.clear()
}

///|
priv struct WinHotkeySlot {
  hk : @Winuser.GlobalHotkey
  on_trigger : () -> Unit
}

///|
/// Windows system-wide hotkey driver over `Winuser::GlobalHotkey` (`RegisterHotKey`).
