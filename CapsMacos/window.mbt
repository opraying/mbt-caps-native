///|
/// Platform implementation of `opraying/caps/Window` (MacosWindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Secondary `NSWindow` + `NSScreen` multi-monitor manager.
pub struct MacosWindowManager {
  priv headless : Bool
  priv fallback_width : Double
  priv fallback_height : Double
  priv fallback_scale : Double
  priv windows : Map[String, @AppKit.NSWindow]
  priv mut next_seq : Int32
  priv pointer_modes : Map[String, @caps_window.WindowPointerEvents]
  priv painted_rects : Map[String, Array[@caps_window.DisplayRect]]
  priv painted_timers : Map[String, @Foundation.NSTimer]
  priv state_store : @caps_window.WindowStateStore
}

///|
pub fn MacosWindowManager::new(
  headless~ : Bool = false,
  fallback_width~ : Double = 720.0,
  fallback_height~ : Double = 480.0,
  fallback_scale~ : Double = 1.0,
) -> MacosWindowManager {
  {
    headless,
    fallback_width: if fallback_width > 0.0 {
      fallback_width
    } else {
      720.0
    },
    fallback_height: if fallback_height > 0.0 {
      fallback_height
    } else {
      480.0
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
    painted_timers: Map([]),
    state_store: @caps_window.WindowStateStore::in_memory(),
  }
}

///|
pub fn MacosWindowManager::secondary_count(self : MacosWindowManager) -> Int32 {
  self.windows.length()
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn list_displays(
  self,
) {
  if self.headless {
    return [
      {
        id: "macos-headless-0",
        name: "macOS Headless Display",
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
  let screens = @AppKit.NSScreen::enumerate_screens()
  if screens.length() == 0 {
    return [
      {
        id: "macos-screen-0",
        name: "Primary Display",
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
  let out : Array[@caps_window.DisplayInfo] = Array(capacity=screens.length())
  for s in screens {
    let sc = if s.backing_scale_factor > 0.0 {
      s.backing_scale_factor
    } else {
      1.0
    }
    let name = if s.name == "" { "Display \{s.index}" } else { s.name }
    out.push({
      id: "macos-screen-\{s.index}",
      name,
      bounds: macos_rect_from_cg(s.frame),
      work_area: macos_rect_from_cg(s.visible_frame),
      scale_factor: sc,
      primary: s.is_primary,
      rotation_deg: 0,
    })
  }
  out
}

///|
fn find_ns_screen(screen_id : String?) -> @AppKit.NSScreen? {
  match screen_id {
    None | Some("") => None
    Some(sid) => {
      let screens = @AppKit.NSScreen::enumerate_screens()
      for s in screens {
        if "macos-screen-\{s.index}" == sid || s.name == sid {
          return Some(s.screen)
        }
      }
      None
    }
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn open_window(
  self,
  spec,
) {
  let eff_id = if spec.id == "" {
    let n = self.next_seq
    self.next_seq += 1
    "macos-win-\{n}"
  } else {
    spec.id
  }
  if self.windows.contains(eff_id) {
    return Err("window already open: \{eff_id}")
  }
  let target_screen = if self.headless {
    None
  } else {
    find_ns_screen(spec.screen_id)
  }
  let center = spec.x is None && spec.y is None
  let win = @AppKit.NSWindow::create_secondary(
    spec.width,
    spec.height,
    title=spec.title,
    x?=spec.x,
    y?=spec.y,
    screen?=target_screen,
    resizable=spec.resizable,
    closable=spec.closable,
    floating=spec.floating,
    center_on_screen=center,
  )
  let wants_chromeless = spec.window_chrome == Some("macos") ||
    spec.window_chrome.map(fn(s) { s.has_prefix("glass") }).unwrap_or(false) ||
    spec.titlebar_style == "hidden" ||
    spec.titlebar_style == "transparent" ||
    spec.transparent
  if wants_chromeless {
    win.configure_chromeless_titlebar(
      hidden_titlebar=spec.titlebar_style == "hidden",
      transparent=true,
      full_size_content=true,
    )
  }
  let wants_vibrancy = !(spec.window_material is None) ||
    spec.window_chrome.map(fn(s) { s.has_prefix("glass") }).unwrap_or(false)
  if wants_vibrancy {
    let mat = macos_vfx_material_code(
      spec.window_material.unwrap_or("under-window"),
    )
    ignore(@AppKit.install_vibrancy_view(win, material=mat))
  }
  if !self.headless && spec.visible {
    win.show_window(make_key=true)
  }
  self.windows.set(eff_id, win)
  Ok(eff_id)
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn close_window(
  self,
  id,
) {
  self.stop_painted_timer(id)
  ignore(self.pointer_modes.remove(id))
  ignore(self.painted_rects.remove(id))
  match self.windows.get(id) {
    Some(win) => {
      ignore(self.windows.remove(id))
      win.close_window()
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_window_bounds(
  self,
  id,
  x,
  y,
  w,
  h,
) {
  match self.windows.get(id) {
    Some(win) => {
      if w <= 0.0 || h <= 0.0 {
        return false
      }
      win.set_frame(
        @CoreFoundation.CGRect::new(x, y, w, h),
        display=!self.headless,
      )
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_window_title(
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
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn show_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      if !self.headless {
        win.show_window(make_key=false)
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn hide_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      win.hide_window()
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn focus_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      if !self.headless {
        win.show_window(make_key=true)
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn list_windows(
  self,
) {
  let out : Array[String] = []
  self.windows.each(fn(k, _v) { out.push(k) })
  out
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn close_all_secondary(
  self,
) {
  self.painted_timers.each(fn(_k, t) { t.invalidate() })
  self.painted_timers.clear()
  self.pointer_modes.clear()
  self.painted_rects.clear()
  self.windows.each(fn(_k, win) { win.close_window() })
  self.windows.clear()
}

///|
/// macOS `NSStatusBar` system tray driver over `AppKit::SystemTrayItem`.
