///|
/// Platform implementation of `opraying/caps/Window` (WindowsWindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Windows secondary HWND + `enum_display_monitors` manager.
pub struct WindowsWindowManager {
  priv fallback_width : Double
  priv fallback_height : Double
  priv fallback_scale : Double
  priv mut mgr : @Winuser.WindowManager?
  priv windows : Map[String, @Winuser.Window]
  priv mut next_seq : Int32
  priv pointer_modes : Map[String, @caps_window.WindowPointerEvents]
  priv painted_rects : Map[String, Array[@caps_window.DisplayRect]]
  priv window_bounds : Map[String, @caps_window.DisplayRect]
  priv max_button_rects : Map[String, @caps_window.DisplayRect]
  priv titlebar_heights : Map[String, Double]
  priv state_store : @caps_window.WindowStateStore
  priv subs : Map[String, Array[@Win32Runtime.Subscription]]
}

///|
pub fn WindowsWindowManager::new(
  fallback_width~ : Double = 800.0,
  fallback_height~ : Double = 600.0,
  fallback_scale~ : Double = 1.0,
) -> WindowsWindowManager {
  {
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
    mgr: None,
    windows: Map([]),
    next_seq: 1,
    pointer_modes: Map([]),
    painted_rects: Map([]),
    window_bounds: Map([]),
    max_button_rects: Map([]),
    titlebar_heights: Map([]),
    state_store: @caps_window.WindowStateStore::in_memory(),
    subs: Map([]),
  }
}

///|
fn WindowsWindowManager::ensure_manager(
  self : WindowsWindowManager,
) -> Result[@Winuser.WindowManager, String] {
  match self.mgr {
    Some(m) => Ok(m)
    None =>
      try {
        let m = @Winuser.WindowManager::new(
          "CapsSecondaryWindow",
          quit_when_empty=false,
        )
        self.mgr = Some(m)
        Ok(m)
      } catch {
        err => Err("Winuser.WindowManager::new failed: \{err}")
      }
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn list_displays(
  self,
) {
  try {
    let mons = @Winuser.enum_display_monitors()
    if mons.length() == 0 {
      return [
        {
          id: "win-display-0",
          name: "Windows Primary Display",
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
    let out : Array[@caps_window.DisplayInfo] = Array(capacity=mons.length())
    for i, m in mons {
      let sc = if m.scale_factor > 0.0 { m.scale_factor } else { 1.0 }
      let name = if m.device_name == "" {
        "Monitor \{i}"
      } else {
        m.device_name
      }
      out.push({
        id: "win-monitor-\{i}",
        name,
        bounds: win_rect_to_display(m.bounds),
        work_area: win_rect_to_display(m.work_area),
        scale_factor: sc,
        primary: m.is_primary,
        rotation_deg: 0,
      })
    }
    out
  } catch {
    _ =>
      [
        {
          id: "win-fallback-0",
          name: "Windows Primary Display",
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
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn open_window(
  self,
  spec,
) {
  let eff_id = if spec.id == "" {
    let n = self.next_seq
    self.next_seq += 1
    "win-\{n}"
  } else {
    spec.id
  }
  if self.windows.contains(eff_id) {
    return Err("window already open: \{eff_id}")
  }
  let mgr = match self.ensure_manager() {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let target_mon : @Winuser.DisplayMonitorInfo? = match spec.screen_id {
    Some(sid) if sid != "" =>
      try {
        let mons = @Winuser.enum_display_monitors()
        let mut found : @Winuser.DisplayMonitorInfo? = None
        for i, m in mons {
          if "win-monitor-\{i}" == sid || m.device_name == sid {
            found = Some(m)
            break
          }
        }
        found
      } catch {
        _ => None
      }
    _ => None
  }
  let rx = spec.x.unwrap_or(80.0).to_int()
  let ry = spec.y.unwrap_or(80.0).to_int()
  let rw = spec.width.to_int().max(64)
  let rh = spec.height.to_int().max(64)
  let rect = @Win32Runtime.Rect::new(rx, ry, rx + rw, ry + rh)
  try {
    let win = mgr.create_window(
      spec.title,
      rect~,
      monitor?=target_mon,
      centered=spec.x is None && spec.y is None,
      visible=spec.visible,
    )
    apply_win_secondary_chrome(win.hwnd(), spec)
    self.windows.set(eff_id, win)
    Ok(eff_id)
  } catch {
    err => Err("create_window failed: \{err}")
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn close_window(
  self,
  id,
) {
  match self.subs.get(id) {
    Some(arr) => {
      for s in arr {
        s.cancel()
      }
      ignore(self.subs.remove(id))
    }
    None => ()
  }
  ignore(self.pointer_modes.remove(id))
  ignore(self.painted_rects.remove(id))
  ignore(self.window_bounds.remove(id))
  ignore(self.max_button_rects.remove(id))
  ignore(self.titlebar_heights.remove(id))
  match self.windows.get(id) {
    Some(win) => {
      ignore(self.windows.remove(id))
      win.close() catch {
        _ => ()
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn set_window_bounds(
  self,
  id,
  x,
  y,
  w,
  h,
) {
  match self.windows.get(id) {
    Some(win) =>
      try {
        win.set_bounds(
          @Win32Runtime.Rect::new(
            x.to_int(),
            y.to_int(),
            (x + w).to_int(),
            (y + h).to_int(),
          ),
        )
        true
      } catch {
        _ => false
      }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn set_window_title(
  self,
  id,
  title,
) {
  match self.windows.get(id) {
    Some(win) =>
      try {
        win.set_title(title)
        true
      } catch {
        _ => false
      }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn show_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) =>
      try {
        ignore(win.show(cmd=@Winuser.SW_SHOW))
        true
      } catch {
        _ => false
      }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn hide_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) =>
      try {
        ignore(win.show(cmd=@Winuser.SW_HIDE))
        true
      } catch {
        _ => false
      }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn focus_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => @Winuser.set_foreground_window(win.hwnd())
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn list_windows(
  self,
) {
  let out : Array[String] = []
  self.windows.each(fn(k, _v) { out.push(k) })
  out
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn close_all_secondary(
  self,
) {
  self.subs.each(fn(_k, arr) {
    for s in arr {
      s.cancel()
    }
  })
  self.subs.clear()
  self.pointer_modes.clear()
  self.painted_rects.clear()
  self.window_bounds.clear()
  self.max_button_rects.clear()
  self.titlebar_heights.clear()
  self.windows.each(fn(_k, w) { w.close() catch { _ => () } })
  self.windows.clear()
  match self.mgr {
    Some(m) => m.dispose()
    None => ()
  }
  self.mgr = None
}

///|
/// Convert hierarchical declarative `@caps_tray.TrayMenuItem` tree into flat
/// Win32 `@Shellapi.TrayMenuItem` entries and a `UInt32 -> item_id` lookup map.
pub fn to_win32_tray_menu_items(
  items : Array[@caps_tray.TrayMenuItem],
) -> (Array[@Shellapi.TrayMenuItem], Map[UInt32, String]) {
  let out : Array[@Shellapi.TrayMenuItem] = []
  let id_map : Map[UInt32, String] = Map([])
  let next_id : Ref[UInt32] = { val: 1U, }
  fn append_level(prefix : String, level : Array[@caps_tray.TrayMenuItem]) {
    for item in level {
      match item.kind {
        Separator => out.push(@Shellapi.TrayMenuItem::Separator)
        Submenu(children~) => {
          let sub_prefix = if prefix == "" {
            item.label
          } else {
            "\{prefix} / \{item.label}"
          }
          append_level(sub_prefix, children)
        }
        Checkbox(checked~) | Radio(checked~, ..) => {
          let cmd = next_id.val
          next_id.val = cmd + 1U
          id_map.set(cmd, item.id)
          let label = if prefix == "" {
            item.label
          } else {
            "\{prefix}: \{item.label}"
          }
          out.push(
            @Shellapi.TrayMenuItem::action(
              cmd,
              label,
              enabled=item.enabled,
              checked~,
            ),
          )
        }
        Normal => {
          let cmd = next_id.val
          next_id.val = cmd + 1U
          id_map.set(cmd, item.id)
          let label = if prefix == "" {
            item.label
          } else {
            "\{prefix}: \{item.label}"
          }
          out.push(
            @Shellapi.TrayMenuItem::action(
              cmd,
              label,
              enabled=item.enabled,
              checked=false,
            ),
          )
        }
      }
    }
  }
  append_level("", items)
  (out, id_map)
}

///|
priv struct WinTraySlot {
  icon : @Shellapi.TrayIcon
  on_tray_event : (@caps_tray.TrayEvent) -> Unit
  mut menu_items : Array[@Shellapi.TrayMenuItem]
  mut cmd_map : Map[UInt32, String]
  mut on_item_click : ((String) -> Unit)?
}

///|
/// Windows system tray driver over `Shellapi::TrayIcon` + popup `HMENU`.
