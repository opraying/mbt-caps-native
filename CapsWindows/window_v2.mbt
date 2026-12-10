///|
/// Windows Window Model v2 host integration:
/// - `WindowKind::Panel` (`WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW`)
/// - `FlyoutSpec` work-area placement & `FitContent`
/// - `WindowPointerEvents::Painted` via `WM_NCHITTEST` (`HTTRANSPARENT` vs `HTCLIENT`)
/// - Windows 11 Titleband Snap Layout (`HTMAXBUTTON` on maximize-button rect).

///|
pub const WS_EX_TOPMOST : UInt32 = 0x00000008U

///|
pub const WS_EX_TOOLWINDOW : UInt32 = 0x00000080U

///|
pub const WS_EX_NOACTIVATE : UInt32 = 0x08000000U

///|
pub const WS_POPUP_WINDOW : UInt32 = 0x80000000U

///|
pub const HTTRANSPARENT : Int64 = -1L

///|
pub const HTCLIENT : Int64 = 1L

///|
pub const HTCAPTION : Int64 = 2L

///|
pub const HTMAXBUTTON : Int64 = 9L

///|
fn sign_extend_16(v : UInt64) -> Int32 {
  let raw = (v & 0xFFFFUL).to_int()
  if raw >= 0x8000 {
    raw - 0x10000
  } else {
    raw
  }
}

///|
/// Compute `WM_NCHITTEST` return code for client-relative `(lx, ly)`:
/// - `WindowPointerEvents::None` -> `HTTRANSPARENT`
/// - `WindowPointerEvents::Painted` outside `painted_rects` -> `HTTRANSPARENT`
/// - inside `max_button_rect` -> `HTMAXBUTTON` (Windows 11 Snap Layout)
/// - inside `titlebar_height` strip -> `HTCAPTION`
/// - otherwise -> `HTCLIENT`.
pub fn win32_titleband_hit_test(
  lx : Double,
  ly : Double,
  mode : @caps_window.WindowPointerEvents,
  painted_rects : Array[@caps_window.DisplayRect],
  titlebar_height~ : Double = 0.0,
  max_button_rect~ : @caps_window.DisplayRect? = None,
) -> Int64 {
  match mode {
    None => return HTTRANSPARENT
    Painted =>
      if !@caps_window.rects_contain_point(painted_rects, lx, ly) {
        return HTTRANSPARENT
      }
    Auto => ()
  }
  match max_button_rect {
    Some(r) if r.width > 0.0 &&
      r.height > 0.0 &&
      lx >= r.x &&
      lx < r.x + r.width &&
      ly >= r.y &&
      ly < r.y + r.height => return HTMAXBUTTON
    _ => ()
  }
  if titlebar_height > 0.0 && ly >= 0.0 && ly < titlebar_height {
    return HTCAPTION
  }
  HTCLIENT
}

///|
/// Configure Windows 11 Titleband Snap Layout maximize-button rect and custom
/// caption strip height on a managed secondary window.
pub fn WindowsWindowManager::set_snap_layout_band(
  self : WindowsWindowManager,
  id : String,
  titlebar_height : Double,
  max_button_rect : @caps_window.DisplayRect?,
) -> Bool {
  if !self.windows.contains(id) {
    return false
  }
  self.titlebar_heights.set(id, titlebar_height)
  match max_button_rect {
    Some(r) => self.max_button_rects.set(id, r)
    None => ignore(self.max_button_rects.remove(id))
  }
  true
}

///|
pub impl @caps_window.WindowV2Driver for WindowsWindowManager with fn open_window_v2(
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
  let displays = @caps_window.WindowManagerDriver::list_displays(self)
  let bounds = spec.resolve_bounds(displays, state_store=Some(self.state_store))
  let rx = bounds.x.to_int()
  let ry = bounds.y.to_int()
  let rw = bounds.width.to_int().max(64)
  let rh = bounds.height.to_int().max(64)
  let rect = @Win32Runtime.Rect::new(rx, ry, rx + rw, ry + rh)
  let is_panel = spec.kind == @caps_window.WindowKind::Panel ||
    spec.kind == @caps_window.WindowKind::Popup ||
    spec.kind == @caps_window.WindowKind::Overlay ||
    spec.non_activating
  let mut ex_style = if is_panel {
    WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
  } else if spec.skip_taskbar {
    WS_EX_TOOLWINDOW
  } else {
    0U
  }
  if spec.floating {
    ex_style = ex_style | WS_EX_TOPMOST
  }
  if spec.pointer_events == @caps_window.WindowPointerEvents::None {
    ex_style = ex_style | WS_EX_TRANSPARENT
  }
  let style = if is_panel ||
    spec.titlebar_style == @caps_window.TitleBarStyle::Frameless ||
    spec.transparent {
    WS_POPUP_WINDOW
  } else {
    @Winuser.WS_OVERLAPPEDWINDOW
  }
  try {
    let win = mgr.create_window(
      spec.title,
      rect~,
      centered=false,
      style~,
      ex_style~,
      visible=spec.visible,
    )
    let sec = spec.to_secondary_spec()
    apply_win_secondary_chrome(win.hwnd(), sec)
    self.windows.set(eff_id, win)
    self.pointer_modes.set(eff_id, spec.pointer_events)
    self.window_bounds.set(eff_id, bounds)
    let hit_sub = win.on_message(@Winuser.WM_NCHITTEST, fn(_wp, lp) {
      let sx = sign_extend_16(lp)
      let sy = sign_extend_16(lp >> 16)
      let wb : @caps_window.DisplayRect = try {
        let r = win.bounds()
        {
          x: r.left.to_double(),
          y: r.top.to_double(),
          width: r.width().to_double(),
          height: r.height().to_double(),
        }
      } catch {
        _ => self.window_bounds.get(eff_id).unwrap_or(bounds)
      }
      let lx = sx.to_double() - wb.x
      let ly = sy.to_double() - wb.y
      let mode = self.pointer_modes
        .get(eff_id)
        .unwrap_or(@caps_window.WindowPointerEvents::Auto)
      let rects = self.painted_rects.get(eff_id).unwrap_or([])
      let tb_h = self.titlebar_heights.get(eff_id).unwrap_or(0.0)
      let max_r = self.max_button_rects.get(eff_id)
      let code = win32_titleband_hit_test(
        lx,
        ly,
        mode,
        rects,
        titlebar_height=tb_h,
        max_button_rect=max_r,
      )
      Some(code)
    })
    let sub_list = self.subs.get(eff_id).unwrap_or([])
    sub_list.push(hit_sub)
    self.subs.set(eff_id, sub_list)
    Ok(eff_id)
  } catch {
    err => Err("create_window_v2 failed: \{err}")
  }
}

///|
pub impl @caps_window.WindowV2Driver for WindowsWindowManager with fn set_window_pointer_events(
  self,
  id,
  mode,
) {
  if !self.windows.contains(id) {
    return false
  }
  self.pointer_modes.set(id, mode)
  true
}

///|
pub impl @caps_window.WindowV2Driver for WindowsWindowManager with fn update_painted_rects(
  self,
  id,
  rects,
) {
  if !self.windows.contains(id) {
    return false
  }
  self.painted_rects.set(id, rects.copy())
  true
}

///|
pub impl @caps_window.WindowV2Driver for WindowsWindowManager with fn fit_window_content(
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
      let cur = self.window_bounds
        .get(id)
        .unwrap_or({ x: 80.0, y: 80.0, width: content_w, height: content_h, })
      let next : @caps_window.DisplayRect = {
        x: cur.x,
        y: cur.y,
        width: content_w,
        height: content_h,
      }
      self.window_bounds.set(id, next)
      try {
        win.set_bounds(
          @Win32Runtime.Rect::new(
            next.x.to_int(),
            next.y.to_int(),
            (next.x + next.width).to_int(),
            (next.y + next.height).to_int(),
          ),
        )
        true
      } catch {
        _ => false
      }
    }
    None => false
  }
}

///|
pub extend WindowsWindowManager with @caps_window.WindowV2Driver::{
  open_window_v2,
  set_window_pointer_events,
  update_painted_rects,
  fit_window_content,
}

///|
let win_panel_specs : Map[String, @caps_window.PanelSpec] = Map([])

///|
let win_hit_test_modes : Map[String, @caps_window.HitTestMode] = Map([])

///|
let win_quit_interceptor : Ref[
  ((@caps_window.QuitReason) -> @caps_window.QuitDecision)?,
] = { val: None, }

///|
/// Compute Win32 extended window style flags (`WS_EX_TOOLWINDOW`,
/// `WS_EX_NOACTIVATE`, `WS_EX_TOPMOST`, `WS_EX_TRANSPARENT`) for a `PanelSpec`
/// and optional `HitTestMode`.
pub fn win32_panel_ex_style(
  spec : @caps_window.PanelSpec,
  hit_test_mode~ : @caps_window.HitTestMode = @caps_window.HitTestMode::All,
) -> UInt32 {
  let mut flags = WS_EX_TOOLWINDOW
  if spec.non_activating {
    flags = flags | WS_EX_NOACTIVATE
  }
  if spec.layer != @caps_window.PanelLayer::Normal {
    flags = flags | WS_EX_TOPMOST
  }
  if hit_test_mode == @caps_window.HitTestMode::PassThrough {
    flags = flags | WS_EX_TRANSPARENT
  }
  flags
}

///|
/// Evaluate `WM_NCHITTEST` return code for a portable `HitTestMode` combined
/// with optional titleband/maximize-button regions.
pub fn win32_hit_test_mode_result(
  lx : Double,
  ly : Double,
  mode : @caps_window.HitTestMode,
  titlebar_height~ : Double = 0.0,
  max_button_rect~ : @caps_window.DisplayRect? = None,
) -> Int64 {
  match mode {
    @caps_window.HitTestMode::All =>
      win32_titleband_hit_test(
        lx,
        ly,
        @caps_window.WindowPointerEvents::Auto,
        [],
        titlebar_height~,
        max_button_rect~,
      )
    @caps_window.HitTestMode::PassThrough => HTTRANSPARENT
    @caps_window.HitTestMode::InteractiveRects(rects) =>
      win32_titleband_hit_test(
        lx,
        ly,
        @caps_window.WindowPointerEvents::Painted,
        rects,
        titlebar_height~,
        max_button_rect~,
      )
  }
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn configure_panel(
  self,
  window_id,
  spec,
) {
  if window_id == "" {
    return false
  }
  win_panel_specs.set(window_id, spec)
  self.windows.contains(window_id)
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn set_hit_test_mode(
  self,
  window_id,
  mode,
) {
  if window_id == "" || !self.windows.contains(window_id) {
    return false
  }
  let stored = match mode {
    @caps_window.HitTestMode::InteractiveRects(rects) =>
      @caps_window.HitTestMode::InteractiveRects(rects.copy())
    _ => mode
  }
  win_hit_test_modes.set(window_id, stored)
  match stored {
    @caps_window.HitTestMode::All =>
      self.pointer_modes.set(window_id, @caps_window.WindowPointerEvents::Auto)
    @caps_window.HitTestMode::PassThrough =>
      self.pointer_modes.set(window_id, @caps_window.WindowPointerEvents::None)
    @caps_window.HitTestMode::InteractiveRects(rects) => {
      self.pointer_modes.set(
        window_id,
        @caps_window.WindowPointerEvents::Painted,
      )
      self.painted_rects.set(window_id, rects.copy())
    }
  }
  true
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn set_quit_interceptor(
  _self,
  handler,
) {
  win_quit_interceptor.val = handler
  true
}

///|
pub impl @caps_window.WindowManagerDriver for WindowsWindowManager with fn request_quit(
  _self,
  reason,
) {
  @caps_window.evaluate_quit_request(win_quit_interceptor.val, reason)
}

///|
pub fn WindowsWindowManager::panel_spec(
  _self : WindowsWindowManager,
  window_id : String,
) -> @caps_window.PanelSpec? {
  win_panel_specs.get(window_id)
}

///|
pub fn WindowsWindowManager::hit_test_mode(
  _self : WindowsWindowManager,
  window_id : String,
) -> @caps_window.HitTestMode {
  win_hit_test_modes.get(window_id).unwrap_or(@caps_window.HitTestMode::All)
}

///|
/// Evaluate the installed quit interceptor and post `WM_QUIT` on Windows when
/// `QuitDecision::Allow` is returned.
pub fn WindowsWindowManager::perform_quit_if_allowed(
  self : WindowsWindowManager,
  reason : @caps_window.QuitReason,
  exit_code~ : Int32 = 0,
) -> @caps_window.QuitDecision {
  let decision = @caps_window.WindowManagerDriver::request_quit(self, reason)
  if decision.allows_immediate_quit() && win_desktop_supported() {
    @Winuser.post_quit(exit_code)
  }
  decision
}
