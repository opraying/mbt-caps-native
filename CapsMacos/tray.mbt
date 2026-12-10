///|
/// Platform implementation of `opraying/caps/Tray` (MacosTrayDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosTrayDriver {
  priv headless : Bool
  priv wake : () -> Unit
  priv items : Map[String, @AppKit.SystemTrayItem]
}

///|
pub fn MacosTrayDriver::new(
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
) -> MacosTrayDriver {
  { headless, wake, items: Map([]), }
}

///|
fn macos_populate_tray_items(
  tray : @AppKit.SystemTrayItem,
  prefix : String,
  items : Array[@caps_tray.TrayMenuItem],
  on_item_click : (String) -> Unit,
  wake : () -> Unit,
) -> Unit {
  for item in items {
    match item.kind {
      Separator => tray.add_separator()
      Submenu(children~) => {
        let sub_prefix = if prefix == "" {
          item.label
        } else {
          "\{prefix} › \{item.label}"
        }
        macos_populate_tray_items(
          tray, sub_prefix, children, on_item_click, wake,
        )
      }
      Checkbox(checked~) | Radio(checked~, ..) => {
        let title = if prefix == "" {
          item.label
        } else {
          "\{prefix}: \{item.label}"
        }
        let id = item.id
        ignore(
          tray.add_menu_item(
            title,
            fn(_mi) {
              on_item_click(id)
              wake()
            },
            enabled=item.enabled,
            checked~,
          ),
        )
      }
      Normal => {
        let title = if prefix == "" {
          item.label
        } else {
          "\{prefix}: \{item.label}"
        }
        let id = item.id
        ignore(
          tray.add_menu_item(
            title,
            fn(_mi) {
              on_item_click(id)
              wake()
            },
            enabled=item.enabled,
            checked=false,
          ),
        )
      }
    }
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn is_supported(self) {
  !self.headless
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn create(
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
  match self.items.get(id) {
    Some(prev) => {
      prev.remove()
      ignore(self.items.remove(id))
    }
    None => ()
  }
  let tip_opt = if tooltip == "" { None } else { Some(tooltip) }
  let tray = @AppKit.SystemTrayItem::new(
    title~,
    sf_symbol?=icon_name,
    tooltip?=tip_opt,
  )
  let wake = self.wake
  ignore(
    tray.on_click(fn() {
      on_tray_event(@caps_tray.TrayEvent::TrayActivate(x=0.0, y=0.0))
      wake()
    }),
  )
  self.items.set(id, tray)
  Ok(())
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_title(
  self,
  id,
  title,
) {
  match self.items.get(id) {
    Some(tray) => {
      tray.set_title(title)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_tooltip(
  self,
  id,
  tooltip,
) {
  match self.items.get(id) {
    Some(tray) => {
      tray.set_tooltip(if tooltip == "" { None } else { Some(tooltip) })
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_icon_name(
  self,
  id,
  icon_name,
) {
  match self.items.get(id) {
    Some(tray) => {
      match icon_name {
        Some(sym) if sym != "" => ignore(tray.set_sf_symbol(sym))
        _ => tray.set_icon(None)
      }
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_icon_rgba8(
  self,
  id,
  w,
  h,
  rgba,
) {
  if w <= 0 || h <= 0 || rgba.length() < w * h * 4 {
    return Err("invalid RGBA8 tray icon dimensions")
  }
  match self.items.get(id) {
    Some(tray) =>
      if tray.set_icon_rgba8(w, h, rgba) {
        Ok(())
      } else {
        Err("failed to upload RGBA8 tray icon")
      }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_status(
  self,
  id,
  _status,
) {
  if !self.items.contains(id) {
    return Err("tray not found: \{id}")
  }
  Ok(())
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_menu(
  self,
  id,
  items,
  on_item_click,
) {
  match self.items.get(id) {
    Some(tray) => {
      tray.clear_menu()
      macos_populate_tray_items(tray, "", items, on_item_click, self.wake)
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn set_visible(
  self,
  id,
  visible,
) {
  match self.items.get(id) {
    Some(tray) => {
      if visible {
        tray.show()
      } else {
        tray.hide()
      }
      Ok(())
    }
    None => Err("tray not found: \{id}")
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn destroy(self, id) {
  match self.items.get(id) {
    Some(tray) => {
      tray.remove()
      ignore(self.items.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn destroy_all(self) {
  self.items.each(fn(_k, tray) { tray.remove() })
  self.items.clear()
}

///|
/// macOS system-wide global hotkey driver over Carbon `GlobalHotKey::register`.
