///|
/// macOS Window Model v2 host integration:
/// - `WindowKind::Panel` (`NSPanel` with `NSWindowStyleMask::nonactivating_panel`)
/// - `FlyoutSpec` work-area placement & `FitContent`
/// - `WindowPointerEvents::Painted` via 60Hz `NSTimer` + `ignoresMouseEvents`
/// - `NSGlassEffectView` fallback + inactive vibrancy (`NSVisualEffectState`).

///|
fn macos_vibrancy_state(
  active : Bool,
  follows_window : Bool,
) -> @AppKit.NSVisualEffectState {
  if !active {
    @AppKit.NSVisualEffectState::inactive()
  } else if follows_window {
    @AppKit.NSVisualEffectState::follows_window_active_state()
  } else {
    @AppKit.NSVisualEffectState::active()
  }
}

///|
/// Install `NSGlassEffectView` (macOS 26+) with `NSVisualEffectView` fallback
/// and explicit active/inactive vibrancy state support.
pub fn apply_macos_vibrancy_v2(
  win : @AppKit.NSWindow,
  material_name : String?,
  clear_glass~ : Bool = false,
  corner_radius~ : Double = 0.0,
  window_active~ : Bool = true,
  follows_window_active~ : Bool = true,
) -> Bool {
  match win.content_view() {
    Some(cv) => {
      let frame = cv.bounds()
      let mat = @AppKit.NSVisualEffectMaterial::from_raw(
        macos_vfx_material_code(material_name.unwrap_or("under-window")).to_int64(),
      )
      let (vfx, used_glass) = @AppKit.make_glass_or_visual_effect_view(
        frame,
        clear_glass~,
        corner_radius~,
        fallback_material=mat,
        passthrough_hit_test=true,
      )
      if !used_glass {
        match @AppKit.NSVisualEffectView::cast(vfx) {
          Some(vev) =>
            vev.set_state(
              macos_vibrancy_state(window_active, follows_window_active),
            )
          None => ()
        }
      }
      cv.add_subview_positioned(vfx, @AppKit.NSWindowOrderingMode::below())
      used_glass
    }
    None => false
  }
}

///|
fn MacosWindowManager::stop_painted_timer(
  self : MacosWindowManager,
  id : String,
) -> Unit {
  match self.painted_timers.get(id) {
    Some(t) => {
      t.invalidate()
      ignore(self.painted_timers.remove(id))
    }
    None => ()
  }
}

///|
fn MacosWindowManager::evaluate_painted_hit(
  self : MacosWindowManager,
  id : String,
  win : @AppKit.NSWindow,
) -> Unit {
  let rects = self.painted_rects.get(id).unwrap_or([])
  let f = win.frame()
  let pt = @AppKit.NSEvent::mouse_location()
  let lx = pt.x - f.origin.x
  // Convert AppKit bottom-up screen coordinate into top-down local coordinate.
  let ly = f.origin.y + f.size.height - pt.y
  let hit = @caps_window.rects_contain_point(rects, lx, ly)
  win.set_ignores_mouse_events(!hit)
}

///|
fn MacosWindowManager::ensure_painted_timer(
  self : MacosWindowManager,
  id : String,
  win : @AppKit.NSWindow,
) -> Unit {
  if self.headless || self.painted_timers.contains(id) {
    return
  }
  self.evaluate_painted_hit(id, win)
  let t = @Foundation.NSTimer::scheduled_timer_with_time_interval_repeats(
    1.0 / 60.0,
    true,
    block=fn(_timer) {
      match self.windows.get(id) {
        Some(w) =>
          if self.pointer_modes.get(id) ==
            Some(@caps_window.WindowPointerEvents::Painted) {
            self.evaluate_painted_hit(id, w)
          }
        None => self.stop_painted_timer(id)
      }
    },
  )
  self.painted_timers.set(id, t)
}

///|
fn macos_create_panel_window(
  spec : @caps_window.WindowSpecV2,
) -> @AppKit.NSWindow {
  let rect = @CoreFoundation.CGRect::new(0.0, 0.0, spec.width, spec.height)
  let mut mask = @AppKit.NSWindowStyleMask::nonactivating_panel()
  if spec.titlebar_style == @caps_window.TitleBarStyle::Frameless ||
    spec.transparent {
    mask = mask | @AppKit.NSWindowStyleMask::borderless()
  } else {
    mask = mask | @AppKit.NSWindowStyleMask::titled()
    if spec.closable {
      mask = mask | @AppKit.NSWindowStyleMask::closable()
    }
    if spec.resizable {
      mask = mask | @AppKit.NSWindowStyleMask::resizable()
    }
  }
  let win : @AppKit.NSWindow = if @Objc2Runtime.is_main_thread() {
    let raw_panel = @AppKit.NSPanel::alloc()
    let panel = @AppKit.NSPanel::from_object(
      raw_panel
      .as_nswindow()
      .init_with_content_rect(
        rect,
        style_mask=mask,
        backing=@AppKit.NSBackingStoreType::buffered(),
        defer_=true,
      )
      .as_object(),
    )
    panel.set_floating_panel(spec.floating)
    panel.set_becomes_key_only_if_needed(spec.non_activating)
    let ns_win = panel.as_nswindow()
    ns_win.set_hides_on_deactivate(spec.hide_on_blur)
    ns_win
  } else {
    @AppKit.NSWindow::create_secondary(
      spec.width,
      spec.height,
      title=spec.title,
      style_mask=mask,
      resizable=spec.resizable,
      closable=spec.closable,
      floating=spec.floating,
      center_on_screen=false,
    )
  }
  if spec.title != "" {
    win.set_title(spec.title)
  }
  win
}

///|
pub impl @caps_window.WindowV2Driver for MacosWindowManager with fn open_window_v2(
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
  let displays = @caps_window.WindowManagerDriver::list_displays(self)
  let bounds = spec.resolve_bounds(displays, state_store=Some(self.state_store))
  let resolved_spec = {
    ..spec,
    id: eff_id,
    x: Some(bounds.x),
    y: Some(bounds.y),
    width: bounds.width,
    height: bounds.height,
  }
  let win = if spec.kind == @caps_window.WindowKind::Panel ||
    spec.non_activating {
    let p = macos_create_panel_window(resolved_spec)
    p.set_frame(
      @CoreFoundation.CGRect::new(
        bounds.x,
        bounds.y,
        bounds.width,
        bounds.height,
      ),
      display=!self.headless,
    )
    p
  } else {
    let target_screen = if self.headless {
      None
    } else {
      find_ns_screen(spec.screen_id)
    }
    let w = @AppKit.NSWindow::create_secondary(
      bounds.width,
      bounds.height,
      title=spec.title,
      x=bounds.x,
      y=bounds.y,
      screen?=target_screen,
      resizable=spec.resizable,
      closable=spec.closable,
      floating=spec.floating,
      center_on_screen=false,
    )
    w
  }
  win.set_tabbing_mode(@AppKit.NSWindowTabbingMode::disallowed())
  let wants_chromeless = spec.window_chrome == Some("macos") ||
    spec.window_chrome.map(fn(s) { s.has_prefix("glass") }).unwrap_or(false) ||
    spec.titlebar_style == @caps_window.TitleBarStyle::Hidden ||
    spec.titlebar_style == @caps_window.TitleBarStyle::Frameless ||
    spec.transparent
  if wants_chromeless {
    win.configure_chromeless_titlebar(
      hidden_titlebar=spec.titlebar_style == @caps_window.TitleBarStyle::Hidden,
      transparent=true,
      full_size_content=true,
    )
  }
  if !(spec.window_material is None) ||
    spec.window_chrome.map(fn(s) { s.has_prefix("glass") }).unwrap_or(false) {
    ignore(apply_macos_vibrancy_v2(win, spec.window_material))
  }
  self.track(eff_id, win)
  ignore(
    @caps_window.WindowV2Driver::set_window_pointer_events(
      self,
      eff_id,
      spec.pointer_events,
    ),
  )
  if !self.headless && spec.visible {
    if spec.non_activating {
      win.show_window(make_key=false)
    } else {
      win.show_window(make_key=true)
    }
  }
  Ok(eff_id)
}

///|
pub impl @caps_window.WindowV2Driver for MacosWindowManager with fn set_window_pointer_events(
  self,
  id,
  mode,
) {
  match self.windows.get(id) {
    Some(win) => {
      self.pointer_modes.set(id, mode)
      match mode {
        @caps_window.WindowPointerEvents::Auto => {
          self.stop_painted_timer(id)
          win.set_ignores_mouse_events(false)
        }
        @caps_window.WindowPointerEvents::None => {
          self.stop_painted_timer(id)
          win.set_ignores_mouse_events(true)
        }
        @caps_window.WindowPointerEvents::Painted =>
          self.ensure_painted_timer(id, win)
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowV2Driver for MacosWindowManager with fn update_painted_rects(
  self,
  id,
  rects,
) {
  match self.windows.get(id) {
    Some(win) => {
      self.painted_rects.set(id, rects.copy())
      if self.pointer_modes.get(id) ==
        Some(@caps_window.WindowPointerEvents::Painted) &&
        !self.headless {
        self.evaluate_painted_hit(id, win)
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowV2Driver for MacosWindowManager with fn fit_window_content(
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
      let cur = win.frame()
      let next_y = cur.origin.y + cur.size.height - content_h
      win.set_frame(
        @CoreFoundation.CGRect::new(cur.origin.x, next_y, content_w, content_h),
        display=!self.headless,
      )
      true
    }
    None => false
  }
}

///|
pub extend MacosWindowManager with @caps_window.WindowV2Driver::{
  open_window_v2,
  set_window_pointer_events,
  update_painted_rects,
  fit_window_content,
}

///|
fn MacosWindowManager::resolve_ns_window_by_id(
  self : MacosWindowManager,
  win_id : Int32,
) -> @AppKit.NSWindow? {
  match self.windows.get("\{win_id}") {
    Some(win) => return Some(win)
    None => ()
  }
  match self.windows.get("macos-win-\{win_id}") {
    Some(win) => return Some(win)
    None => ()
  }
  let target_num = win_id.to_int64()
  let mut found : @AppKit.NSWindow? = None
  self.windows.each(fn(_k, w) {
    if found is None && w.window_number() == target_num {
      found = Some(w)
    }
  })
  if !(found is None) || self.headless {
    return found
  }
  let app = @AppKit.NSApplication::shared_application()
  if win_id <= 0 {
    match app.main_window() {
      Some(w) => Some(w)
      None =>
        match app.key_window() {
          Some(w) => Some(w)
          None => {
            let wins = app.windows().to_array()
            if wins.length() > 0 {
              Some(wins[0])
            } else {
              None
            }
          }
        }
    }
  } else {
    app.window_with_window_number(target_num)
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_content_protection(
  self,
  win_id,
  enabled,
) {
  match self.resolve_ns_window_by_id(win_id) {
    Some(win) => {
      let sharing = if enabled {
        @AppKit.NSWindowSharingType::none()
      } else {
        @AppKit.NSWindowSharingType::read_only()
      }
      win.set_sharing_type(sharing)
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_click_through(
  self,
  win_id,
  enabled,
) {
  match self.resolve_ns_window_by_id(win_id) {
    Some(win) => {
      win.set_ignores_mouse_events(enabled)
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_app_badge(
  self,
  label,
) {
  if self.headless {
    return false
  }
  let badge_opt : @Foundation.NSString? = if label == "" {
    None
  } else {
    Some(@Foundation.NSString::of(label))
  }
  @AppKit.NSApplication::shared_application()
  .dock_tile()
  .set_badge_label(badge_opt)
  true
}

///|
/// The app's first window, not one opened through this driver, a popover or a
/// panel. A window in the Dock counts.
fn MacosWindowManager::own_main_window(
  self : MacosWindowManager,
) -> @AppKit.NSWindow? {
  let further = self.windows.values().map(fn(w) { w.window_number() }).collect()
  for w in @AppKit.NSApplication::shared_application().windows().to_array() {
    if (w.is_miniaturized() || w.can_become_main_window()) &&
      !further.contains(w.window_number()) {
      return Some(w)
    }
  }
  None
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn activate_app(
  self,
) {
  if self.headless {
    return false
  }
  let app = @AppKit.NSApplication::shared_application()
  app.unhide()
  if self.own_main_window() is Some(win) {
    if win.is_miniaturized() {
      win.deminiaturize()
    }
    win.make_key_and_order_front()
  }
  app.activate_ignoring_other_apps(true)
  true
}

///|
let macos_panel_specs : Map[String, @caps_window.PanelSpec] = Map([])

///|
let macos_hit_test_modes : Map[String, @caps_window.HitTestMode] = Map([])

///|
let macos_quit_interceptor : Ref[
  ((@caps_window.QuitReason) -> @caps_window.QuitDecision)?,
] = { val: None, }

///|
/// Map portable `PanelLayer` to AppKit `NSWindowLevel` (`Int64`).
pub fn macos_panel_window_level(layer : @caps_window.PanelLayer) -> Int64 {
  match layer {
    @caps_window.PanelLayer::Normal => @AppKit.NS_WINDOW_LEVEL_NORMAL
    @caps_window.PanelLayer::Floating => @AppKit.NS_WINDOW_LEVEL_FLOATING
    @caps_window.PanelLayer::StatusBar => @AppKit.NS_WINDOW_LEVEL_STATUS
    @caps_window.PanelLayer::PopUpMenu => @AppKit.NS_WINDOW_LEVEL_POP_UP_MENU
    @caps_window.PanelLayer::ScreenSaver => 1000L
  }
}

///|
fn MacosWindowManager::resolve_ns_window_by_str(
  self : MacosWindowManager,
  id : String,
) -> @AppKit.NSWindow? {
  match self.windows.get(id) {
    Some(win) => return Some(win)
    None => ()
  }
  if self.headless {
    return None
  }
  if id == "" || id == "main" {
    let app = @AppKit.NSApplication::shared_application()
    match app.main_window() {
      Some(w) => return Some(w)
      None =>
        match app.key_window() {
          Some(w) => return Some(w)
          None => {
            let wins = app.windows().to_array()
            if wins.length() > 0 {
              return Some(wins[0])
            }
          }
        }
    }
  }
  None
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn configure_panel(
  self,
  window_id,
  spec,
) {
  if window_id == "" {
    return false
  }
  macos_panel_specs.set(window_id, spec)
  match self.resolve_ns_window_by_str(window_id) {
    Some(win) => {
      win.set_level(macos_panel_window_level(spec.layer))
      win.set_hides_on_deactivate(spec.hide_on_blur)
      let cur_behavior = win.collection_behavior()
      let join_all = @AppKit.NSWindowCollectionBehavior::can_join_all_spaces()
      if spec.all_workspaces {
        win.set_collection_behavior(cur_behavior | join_all)
      } else {
        win.set_collection_behavior(
          @Objc2Runtime.Bitflags::from_bits(
            cur_behavior.bits() & join_all.bits().lnot(),
          ),
        )
      }
      match @AppKit.NSPanel::cast(win) {
        Some(panel) => {
          panel.set_floating_panel(
            spec.layer != @caps_window.PanelLayer::Normal,
          )
          panel.set_becomes_key_only_if_needed(spec.non_activating)
        }
        None => ()
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_hit_test_mode(
  self,
  window_id,
  mode,
) {
  if window_id == "" {
    return false
  }
  match self.resolve_ns_window_by_str(window_id) {
    Some(win) => {
      let stored = match mode {
        @caps_window.HitTestMode::InteractiveRects(rects) =>
          @caps_window.HitTestMode::InteractiveRects(rects.copy())
        _ => mode
      }
      macos_hit_test_modes.set(window_id, stored)
      match stored {
        @caps_window.HitTestMode::All => {
          self.stop_painted_timer(window_id)
          self.pointer_modes.set(
            window_id,
            @caps_window.WindowPointerEvents::Auto,
          )
          win.set_ignores_mouse_events(false)
        }
        @caps_window.HitTestMode::PassThrough => {
          self.stop_painted_timer(window_id)
          self.pointer_modes.set(
            window_id,
            @caps_window.WindowPointerEvents::None,
          )
          win.set_ignores_mouse_events(true)
        }
        @caps_window.HitTestMode::InteractiveRects(rects) => {
          self.painted_rects.set(window_id, rects.copy())
          self.pointer_modes.set(
            window_id,
            @caps_window.WindowPointerEvents::Painted,
          )
          self.ensure_painted_timer(window_id, win)
        }
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn set_quit_interceptor(
  _self,
  handler,
) {
  macos_quit_interceptor.val = handler
  true
}

///|
pub impl @caps_window.WindowManagerDriver for MacosWindowManager with fn request_quit(
  _self,
  reason,
) {
  @caps_window.evaluate_quit_request(macos_quit_interceptor.val, reason)
}

///|
pub fn MacosWindowManager::panel_spec(
  _self : MacosWindowManager,
  window_id : String,
) -> @caps_window.PanelSpec? {
  macos_panel_specs.get(window_id)
}

///|
pub fn MacosWindowManager::hit_test_mode(
  _self : MacosWindowManager,
  window_id : String,
) -> @caps_window.HitTestMode {
  macos_hit_test_modes.get(window_id).unwrap_or(@caps_window.HitTestMode::All)
}

///|
/// Update an `NSWindow`'s represented file proxy icon (`setRepresentedFilename:` /
/// `setRepresentedURL:`) and edited indicator dot (`setDocumentEdited:`).
pub fn macos_set_window_document_state(
  win : @AppKit.NSWindow,
  represented_filename : String?,
  edited : Bool,
) -> Unit {
  match represented_filename {
    Some(path) if path != "" => {
      win.set_represented_filename(path)
      win.set_represented_url(Some(@Foundation.NSURL::file_url_with_path(path)))
    }
    _ => {
      win.set_represented_filename("")
      win.set_represented_url(None)
    }
  }
  win.set_document_edited(edited)
}

///|
/// Set represented filename (proxy icon) and edited dot on a managed macOS window.
pub fn MacosWindowManager::set_document_chrome(
  self : MacosWindowManager,
  window_id : String,
  represented_filename : String?,
  edited : Bool,
) -> Bool {
  match self.resolve_ns_window_by_str(window_id) {
    Some(win) => {
      macos_set_window_document_state(win, represented_filename, edited)
      true
    }
    None => false
  }
}

///|
/// Apply a `DocumentManager` chrome update (`represented_path` + `edited`) to a
/// managed macOS `NSWindow`.
pub fn MacosWindowManager::apply_document_chrome_update(
  self : MacosWindowManager,
  window_id : String,
  update : @caps_desktop_io.DocumentChromeUpdate,
) -> Bool {
  self.set_document_chrome(window_id, update.represented_path, update.edited)
}
