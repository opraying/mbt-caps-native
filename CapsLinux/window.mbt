///|
/// Platform implementation of `opraying/caps/Window` (LinuxWindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit Linux GTK4/Gdk multi-display & secondary windows, Gio D-Bus
/// `org.kde.StatusNotifierItem` System Tray, and XDG Portal `GlobalShortcuts`
/// adapters isolated in `CapsLinux` (never imported by
/// the UI driver or headless shells).

///|
/// GTK4/GDK4 multi-monitor & secondary `Gtk::Window` manager.
pub struct LinuxWindowManager {
  priv parent_provider : () -> @Gtk.Window?
  priv fallback_width : Double
  priv fallback_height : Double
  priv fallback_scale : Double
  priv windows : Map[String, @Gtk.Window]
  priv mut next_seq : Int32
  priv pointer_modes : Map[String, @caps_window.WindowPointerEvents]
  priv painted_rects : Map[String, Array[@caps_window.DisplayRect]]
  priv state_store : @caps_window.WindowStateStore
}

///|
pub fn LinuxWindowManager::new(
  parent_provider~ : () -> @Gtk.Window? = fn() { None },
  fallback_width~ : Double = 800.0,
  fallback_height~ : Double = 600.0,
  fallback_scale~ : Double = 1.0,
) -> LinuxWindowManager {
  {
    parent_provider,
    fallback_width: if fallback_width > 0.0 {
      fallback_width
    } else {
      800.0
    },
    fallback_height: if fallback_height > 0.0 {
      fallback_height
    } else {
      600.0
    },
    fallback_scale: if fallback_scale > 0.0 {
      fallback_scale
    } else {
      1.0
    },
    windows: Map([]),
    next_seq: 1,
    pointer_modes: Map([]),
    painted_rects: Map([]),
    state_store: @caps_window.WindowStateStore::in_memory(),
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn list_displays(
  self,
) {
  match @Gdk.Display::get_default() {
    Some(disp) => {
      let infos = disp.monitor_infos()
      if infos.length() > 0 {
        let out : Array[@caps_window.DisplayInfo] = Array(
          capacity=infos.length(),
        )
        for m in infos {
          let w = if m.width > 0 {
            m.width.to_double()
          } else {
            self.fallback_width
          }
          let h = if m.height > 0 {
            m.height.to_double()
          } else {
            self.fallback_height
          }
          let sc = if m.scale > 0.0 {
            m.scale
          } else if m.scale_factor > 0 {
            m.scale_factor.to_double()
          } else {
            1.0
          }
          let name = match m.description {
            Some(d) if d != "" => d
            _ =>
              match m.connector {
                Some(c) if c != "" => c
                _ => "Monitor \{m.index}"
              }
          }
          let rect : @caps_window.DisplayRect = {
            x: m.x.to_double(),
            y: m.y.to_double(),
            width: w,
            height: h,
          }
          out.push({
            id: "linux-monitor-\{m.index}",
            name,
            bounds: rect,
            work_area: rect,
            scale_factor: sc,
            primary: m.index == 0,
            rotation_deg: 0,
          })
        }
        return out
      }
    }
    None => ()
  }
  [
    {
      id: "linux-display-0",
      name: "Linux Primary Display",
      bounds: {
        x: 0.0,
        y: 0.0,
        width: self.fallback_width,
        height: self.fallback_height,
      },
      work_area: {
        x: 0.0,
        y: 0.0,
        width: self.fallback_width,
        height: self.fallback_height,
      },
      scale_factor: self.fallback_scale,
      primary: true,
      rotation_deg: 0,
    },
  ]
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn open_window(
  self,
  spec,
) {
  let eff_id = if spec.id == "" {
    let n = self.next_seq
    self.next_seq += 1
    "linux-win-\{n}"
  } else {
    spec.id
  }
  if self.windows.contains(eff_id) {
    return Err("window already open: \{eff_id}")
  }
  if @Gdk.Display::get_default() is None {
    return Err("no Gdk display available for secondary GTK4 window")
  }
  let decorated = !(spec.titlebar_style == "hidden" ||
    spec.titlebar_style == "transparent")
  let w = spec.width.to_int().max(64)
  let h = spec.height.to_int().max(64)
  let win = match (self.parent_provider)() {
    Some(parent) =>
      @Gtk.Window::new_secondary(
        parent~,
        title=spec.title,
        width=w,
        height=h,
        resizable=spec.resizable,
        decorated~,
      )
    None =>
      @Gtk.Window::new_secondary(
        title=spec.title,
        width=w,
        height=h,
        resizable=spec.resizable,
        decorated~,
      )
  }
  if !decorated {
    win.configure_chromeless(decorated=false)
  }
  if spec.visible {
    win.present()
  }
  self.windows.set(eff_id, win)
  Ok(eff_id)
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn close_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      ignore(self.windows.remove(id))
      win.close()
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn set_window_bounds(
  self,
  id,
  _x,
  _y,
  w,
  h,
) {
  match self.windows.get(id) {
    Some(win) => {
      if w <= 0.0 || h <= 0.0 {
        return false
      }
      win.set_default_size(w.to_int().max(1), h.to_int().max(1))
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn set_window_title(
  self,
  id,
  title,
) {
  match self.windows.get(id) {
    Some(win) => {
      win.set_title(title)
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn show_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      win.set_visible(true)
      win.present()
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn hide_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      win.set_visible(false)
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn focus_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      win.present()
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn list_windows(
  self,
) {
  let out : Array[String] = []
  self.windows.each(fn(k, _v) { out.push(k) })
  out
}

///|
pub impl @caps_window.WindowManagerDriver for LinuxWindowManager with fn close_all_secondary(
  self,
) {
  self.windows.each(fn(_k, win) { win.close() })
  self.windows.clear()
}

///|
/// Convert `@caps_tray.TrayMenuItem` hierarchy into `@Gio.TrayMenuItem` tree and `Int -> id` map.
pub fn to_linux_sni_menu_items(
  items : Array[@caps_tray.TrayMenuItem],
) -> (Array[@Gio.TrayMenuItem], Map[Int32, String]) {
  let id_map : Map[Int32, String] = Map([])
  let next_id : Ref[Int32] = { val: 1, }
  fn convert_level(
    level : Array[@caps_tray.TrayMenuItem],
  ) -> Array[@Gio.TrayMenuItem] {
    let out : Array[@Gio.TrayMenuItem] = []
    for item in level {
      let cmd = next_id.val
      next_id.val = cmd + 1
      match item.kind {
        Separator => out.push(@Gio.TrayMenuItem::separator(cmd))
        Submenu(children~) => {
          id_map.set(cmd, item.id)
          let converted = convert_level(children)
          out.push(
            @Gio.TrayMenuItem::new(
              cmd,
              item.label,
              enabled=item.enabled,
              children=converted,
            ),
          )
        }
        Checkbox(checked~) | Radio(checked~, ..) => {
          id_map.set(cmd, item.id)
          out.push(
            @Gio.TrayMenuItem::checkbox(
              cmd,
              item.label,
              checked,
              enabled=item.enabled,
            ),
          )
        }
        Normal => {
          id_map.set(cmd, item.id)
          out.push(
            @Gio.TrayMenuItem::new(cmd, item.label, enabled=item.enabled),
          )
        }
      }
    }
    out
  }
  (convert_level(items), id_map)
}

///|
fn sanitize_dbus_segment(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    let c = ch.to_int()
    let ok = (c >= 48 && c <= 57) ||
      (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      ch == '_'
    sb.write_char(if ok { ch } else { '_' })
  }
  let out = sb.to_string()
  if out == "" {
    "default"
  } else {
    out
  }
}

///|
priv struct LinuxTraySlot {
  sni : @Gio.StatusNotifierItem
  mut cmd_map : Map[Int32, String]
  mut on_item_click : ((String) -> Unit)?
}

///|
/// Linux System Tray driver exporting `org.kde.StatusNotifierItem` +
/// `com.canonical.dbusmenu` over `Gio::DBusConnection`.
