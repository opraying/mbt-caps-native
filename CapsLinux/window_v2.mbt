///|
/// Linux Window Model v2 host integration + `Adw.StyleManager`:
/// - `WindowKind::Panel` / `FlyoutSpec` work-area placement & `FitContent`
/// - `WindowPointerEvents::Painted` via `@Cairo.Region` + `@Gdk.Surface::set_input_region`
/// - `Adw.StyleManager` dark/light state helpers.

///|
/// Query `@Adw.StyleManager::get_default().is_dark()` safely when a Gdk display is attached.
pub fn linux_adw_is_dark() -> Bool {
  if @Gdk.Display::get_default() is None {
    return false
  }
  @Adw.StyleManager::get_default().is_dark()
}

///|
/// Set `@Adw.StyleManager::get_default()` preferred dark/light color scheme.
pub fn linux_adw_set_prefer_dark(dark : Bool) -> Unit {
  if @Gdk.Display::get_default() is None {
    return
  }
  @Adw.StyleManager::get_default().set_prefer_dark(dark)
}

///|
fn LinuxWindowManager::apply_input_region(
  self : LinuxWindowManager,
  id : String,
  win : @Gtk.Window,
) -> Unit {
  match win.surface() {
    Some(surf) => {
      let mode = self.pointer_modes
        .get(id)
        .unwrap_or(@caps_window.WindowPointerEvents::Auto)
      match mode {
        @caps_window.WindowPointerEvents::Auto => surf.set_input_region(None)
        @caps_window.WindowPointerEvents::None =>
          surf.set_input_region(Some(@Cairo.Region::create()))
        @caps_window.WindowPointerEvents::Painted => {
          let region = @Cairo.Region::create()
          for r in self.painted_rects.get(id).unwrap_or([]) {
            let w = r.width.to_int()
            let h = r.height.to_int()
            if w > 0 && h > 0 {
              region.union_rectangle(
                @Cairo.RectangleInt::new(
                  x=r.x.to_int(),
                  y=r.y.to_int(),
                  width=w,
                  height=h,
                ),
              )
            }
          }
          surf.set_input_region(Some(region))
        }
      }
    }
    None => ()
  }
}

///|
pub impl @caps_window.WindowV2Driver for LinuxWindowManager with fn open_window_v2(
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
  let displays = @caps_window.WindowManagerDriver::list_displays(self)
  let bounds = spec.resolve_bounds(displays, state_store=Some(self.state_store))
  let decorated = !(spec.titlebar_style == @caps_window.TitleBarStyle::Hidden ||
    spec.titlebar_style == @caps_window.TitleBarStyle::Frameless ||
    spec.transparent ||
    spec.kind == @caps_window.WindowKind::Panel ||
    spec.kind == @caps_window.WindowKind::Popup ||
    spec.kind == @caps_window.WindowKind::Overlay)
  let w = bounds.width.to_int().max(64)
  let h = bounds.height.to_int().max(64)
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
  self.windows.set(eff_id, win)
  self.pointer_modes.set(eff_id, spec.pointer_events)
  if spec.visible {
    win.present()
  }
  self.apply_input_region(eff_id, win)
  Ok(eff_id)
}

///|
pub impl @caps_window.WindowV2Driver for LinuxWindowManager with fn set_window_pointer_events(
  self,
  id,
  mode,
) {
  match self.windows.get(id) {
    Some(win) => {
      self.pointer_modes.set(id, mode)
      self.apply_input_region(id, win)
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowV2Driver for LinuxWindowManager with fn update_painted_rects(
  self,
  id,
  rects,
) {
  match self.windows.get(id) {
    Some(win) => {
      self.painted_rects.set(id, rects.copy())
      self.apply_input_region(id, win)
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowV2Driver for LinuxWindowManager with fn fit_window_content(
  self,
  id,
  content_w,
  content_h,
) {
  if content_w <= 0.0 || content_h <= 0.0 {
    return false
  }
  match self.windows.get(id) {
    Some(win) => {
      win.set_default_size(
        content_w.round().to_int().max(1),
        content_h.round().to_int().max(1),
      )
      true
    }
    None => false
  }
}

///|
pub extend LinuxWindowManager with @caps_window.WindowV2Driver::{
  open_window_v2,
  set_window_pointer_events,
  update_painted_rects,
  fit_window_content,
}
