///|
/// Platform implementation of `opraying/caps/Window` (WebWindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Web `WindowManagerDriver` over `@Window.screen()` / `window.open()` with
/// Node / headless safe fallback.

///|
extern "js" fn js_has_window_screen() -> Bool =
  #| () => typeof window !== "undefined" && window !== null && typeof window.screen === "object" && window.screen !== null

///|
extern "js" fn js_has_window_open() -> Bool =
  #| () => typeof window !== "undefined" && window !== null && typeof window.open === "function"

///|
extern "js" fn js_try_open_popup(
  id : String,
  title : String,
  features : String,
) -> @JsRuntime.Any =
  #| (id, title, features) => {
  #|   try {
  #|     const w = window.open("", id, features);
  #|     if (w && title && w.document) w.document.title = title;
  #|     return w || null;
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
extern "js" fn js_popup_close(w : @JsRuntime.Any) -> Unit =
  #| (w) => { try { if (w && typeof w.close === "function") w.close(); } catch {} }

///|
extern "js" fn js_popup_focus(w : @JsRuntime.Any) -> Unit =
  #| (w) => { try { if (w && typeof w.focus === "function") w.focus(); } catch {} }

///|
extern "js" fn js_popup_set_title(w : @JsRuntime.Any, title : String) -> Unit =
  #| (w, title) => { try { if (w && w.document) w.document.title = title; } catch {} }

///|
priv struct WebSecondaryEntry {
  mut spec : @caps_window.SecondaryWindowSpec
  popup : @JsRuntime.Any?
}

///|
pub struct WebWindowManager {
  priv fallback_width : Double
  priv fallback_height : Double
  priv fallback_scale : Double
  priv headless : Bool
  priv windows : Map[String, WebSecondaryEntry]
  priv mut next_seq : Int32
}

///|
pub fn WebWindowManager::new(
  fallback_width~ : Double = 800.0,
  fallback_height~ : Double = 600.0,
  fallback_scale~ : Double = 1.0,
  headless~ : Bool = !js_has_window_screen(),
) -> WebWindowManager {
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
    headless,
    windows: Map([]),
    next_seq: 1,
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn list_displays(
  self,
) {
  if js_has_window_screen() {
    let scr : @Window.Screen? = Some(@Window.screen()) catch { _ => None }
    let dpr = @Window.device_pixel_ratio()
    let sc = if dpr > 0.0 && !dpr.is_nan() && !dpr.is_inf() {
      dpr
    } else {
      self.fallback_scale
    }
    match scr {
      Some(s) => {
        let w = s.width().to_double()
        let h = s.height().to_double()
        let aw = s.avail_width().to_double()
        let ah = s.avail_height().to_double()
        return [
          {
            id: "web-screen-0",
            name: "Web Screen",
            bounds: {
              x: 0.0,
              y: 0.0,
              width: if w > 0.0 {
                w
              } else {
                self.fallback_width
              },
              height: if h > 0.0 {
                h
              } else {
                self.fallback_height
              },
            },
            work_area: {
              x: 0.0,
              y: 0.0,
              width: if aw > 0.0 {
                aw
              } else {
                self.fallback_width
              },
              height: if ah > 0.0 {
                ah
              } else {
                self.fallback_height
              },
            },
            scale_factor: sc,
            primary: true,
            rotation_deg: 0,
          },
        ]
      }
      None => ()
    }
  }
  [
    {
      id: "web-screen-0",
      name: "Web Screen",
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
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn open_window(
  self,
  spec,
) {
  let eff_id = if spec.id == "" {
    let n = self.next_seq
    self.next_seq += 1
    "web-win-\{n}"
  } else {
    spec.id
  }
  if self.windows.contains(eff_id) {
    return Err("window already open: \{eff_id}")
  }
  let popup : @JsRuntime.Any? = if js_has_window_open() {
    let left = spec.x.unwrap_or(40.0).to_int()
    let top = spec.y.unwrap_or(40.0).to_int()
    let w = spec.width.to_int().max(100)
    let h = spec.height.to_int().max(100)
    let feats = "popup=yes,width=\{w},height=\{h},left=\{left},top=\{top}"
    let raw = js_try_open_popup(eff_id, spec.title, feats)
    if @JsRuntime.is_object(raw) {
      Some(raw)
    } else {
      None
    }
  } else {
    None
  }
  if !self.headless && popup is None {
    return Err(
      "caps-web: secondary popup window blocked or unavailable in browser",
    )
  }
  self.windows.set(eff_id, { spec: { ..spec, id: eff_id, }, popup, })
  Ok(eff_id)
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn close_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(entry) => {
      match entry.popup {
        Some(p) => js_popup_close(p)
        None => ()
      }
      ignore(self.windows.remove(id))
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn set_window_bounds(
  self,
  id,
  x,
  y,
  w,
  h,
) {
  match self.windows.get(id) {
    Some(entry) => {
      if !self.headless && entry.popup is None {
        return false
      }
      entry.spec = {
        ..entry.spec,
        x: Some(x),
        y: Some(y),
        width: if w > 0.0 {
          w
        } else {
          entry.spec.width
        },
        height: if h > 0.0 {
          h
        } else {
          entry.spec.height
        },
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn set_window_title(
  self,
  id,
  title,
) {
  match self.windows.get(id) {
    Some(entry) => {
      entry.spec = { ..entry.spec, title, }
      match entry.popup {
        Some(p) => js_popup_set_title(p, title)
        None => ()
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn show_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(entry) => {
      if !self.headless && entry.popup is None {
        return false
      }
      entry.spec = { ..entry.spec, visible: true, }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn hide_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(entry) => {
      if !self.headless && entry.popup is None {
        return false
      }
      entry.spec = { ..entry.spec, visible: false, }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn focus_window(
  self,
  id,
) {
  match self.windows.get(id) {
    Some(entry) => {
      match entry.popup {
        Some(p) => js_popup_focus(p)
        None => ()
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn list_windows(
  self,
) {
  let out : Array[String] = []
  self.windows.each(fn(k, _v) { out.push(k) })
  out
}

///|
pub impl @caps_window.WindowManagerDriver for WebWindowManager with fn close_all_secondary(
  self,
) {
  self.windows.each(fn(_k, entry) {
    match entry.popup {
      Some(p) => js_popup_close(p)
      None => ()
    }
  })
  self.windows.clear()
}
