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
  priv wake : () -> Unit
  priv close_subs : Map[String, @Objc2Runtime.Subscription]
  priv close_listeners : Array[(String) -> Unit]
}

///|
pub fn MacosWindowManager::new(
  headless~ : Bool = false,
  fallback_width~ : Double = 720.0,
  fallback_height~ : Double = 480.0,
  fallback_scale~ : Double = 1.0,
  wake~ : () -> Unit = fn() { () },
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
    wake,
    close_subs: Map([]),
    close_listeners: [],
  }
}

///|
/// Keep `win` under `id` until it closes, whoever closes it.
fn MacosWindowManager::track(
  self : MacosWindowManager,
  id : String,
  win : @AppKit.NSWindow,
) -> Unit {
  self.windows.set(id, win)
  self.close_subs.set(
    id,
    @Foundation.NSNotificationCenter::default_center().on_notification(
      @AppKit.ns_window_will_close_notification().unwrap_or(
        "NSWindowWillCloseNotification",
      ),
      object=win.as_nsobject(),
      fn(_) {
        guard self.windows.contains(id) else { return }
        self.forget(id)
        for call in self.close_listeners.copy() {
          call(id)
        }
        (self.wake)()
      },
    ),
  )
}

///|
/// How far a window is put from the one it would cover.
const CASCADE_STEP : Double = 24.0

///|
/// Down and to the right until `win` does not start where another one does.
fn MacosWindowManager::cascade(
  self : MacosWindowManager,
  win : @AppKit.NSWindow,
) -> Unit {
  let top_left = fn(w : @AppKit.NSWindow) {
    let f = w.frame()
    (f.origin.x, f.origin.y + f.size.height)
  }
  let taken = self.windows.values().map(top_left).collect()
  let (x0, y0) = top_left(win)
  let mut step = 0.0
  while taken
        .iter()
        .any(fn(t) {
          (t.0 - x0 - step).abs() < 1.0 && (t.1 - y0 + step).abs() < 1.0
        }) {
    step += CASCADE_STEP
  }
  if step > 0.0 {
    let f = win.frame()
    win.set_frame(
      @CoreFoundation.CGRect::new(
        f.origin.x + step,
        f.origin.y - step,
        f.size.width,
        f.size.height,
      ),
      display=false,
    )
  }
}

///|
fn MacosWindowManager::forget(self : MacosWindowManager, id : String) -> Unit {
  self.stop_painted_timer(id)
  self.pointer_modes.remove(id)
  self.painted_rects.remove(id)
  self.windows.remove(id)
  if self.close_subs.get(id) is Some(sub) {
    sub.cancel()
    self.close_subs.remove(id)
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn on_window_closed(
  self,
  handler,
) {
  self.close_listeners.push(handler)
  () => self.close_listeners.retain(fn(h) { !physical_equal(h, handler) })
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
  // A window was asked for: "Prefer tabs" would make it a tab of the last one.
  win.set_tabbing_mode(@AppKit.NSWindowTabbingMode::disallowed())
  if center {
    self.cascade(win)
  }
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
  self.track(eff_id, win)
  Ok(eff_id)
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn close_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(win) => {
      self.forget(id)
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
  for id in self.windows.keys().collect() {
    ignore(@caps_window.WindowManagerDriver::close_window(self, id))
  }
}

///|
/// macOS `NSStatusBar` system tray driver over `AppKit::SystemTrayItem`.
