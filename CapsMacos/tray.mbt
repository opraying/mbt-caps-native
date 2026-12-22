///|
/// Platform implementation of `opraying/caps/Tray` (MacosTrayDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosTrayDriver {
  priv headless : Bool
  priv wake : () -> Unit
  priv items : Map[String, @AppKit.SystemTrayItem]
  priv menu_subs : Map[String, Array[@Objc2Runtime.Subscription]]
}

///|
pub fn MacosTrayDriver::new(
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
) -> MacosTrayDriver {
  { headless, wake, items: Map([]), menu_subs: Map([]), }
}

///|
fn macos_populate_tray_items(
  menu : @AppKit.NSMenu,
  items : Array[@caps_tray.TrayMenuItem],
  on_item_click : (String) -> Unit,
  subs : Array[@Objc2Runtime.Subscription],
) -> Unit {
  for item in items {
    let checked = match item.kind {
      Separator => {
        menu.add_separator()
        continue
      }
      Submenu(children~) => {
        macos_populate_tray_items(
          macos_add_submenu(menu, item.label, enabled=item.enabled),
          children,
          on_item_click,
          subs,
        )
        continue
      }
      Checkbox(checked~) | Radio(checked~, ..) => checked
      Normal => false
    }
    let id = item.id
    subs.push(
      macos_add_menu_item(
        menu,
        item.label,
        fn() { on_item_click(id) },
        accelerator=item.accelerator,
        enabled=item.enabled,
        checked~,
      ),
    )
  }
}

///|
fn MacosTrayDriver::forget_menu(self : MacosTrayDriver, id : String) -> Unit {
  if self.menu_subs.get(id) is Some(subs) {
    for sub in subs {
      sub.cancel()
    }
    self.menu_subs.remove(id)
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
      self.forget_menu(id)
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
      let wake = self.wake
      let menu = @AppKit.NSMenu::new_popup()
      let subs : Array[@Objc2Runtime.Subscription] = []
      macos_populate_tray_items(
        menu,
        items,
        fn(chosen) {
          on_item_click(chosen)
          wake()
        },
        subs,
      )
      self.forget_menu(id)
      self.menu_subs.set(id, subs)
      tray.set_menu(if items.is_empty() { None } else { Some(menu) })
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
      self.forget_menu(id)
      ignore(self.items.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_tray.TrayDriver for MacosTrayDriver with fn destroy_all(self) {
  for id, tray in self.items {
    tray.remove()
    self.forget_menu(id)
  }
  self.items.clear()
}

///|
/// macOS system-wide global hotkey driver over Carbon `GlobalHotKey::register`.
