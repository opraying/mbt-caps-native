///|
/// Platform implementation of `opraying/caps/Window` (WindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Structural viewport metrics callback bundle decoupled from `UiKitToolkitDriver`.
pub(all) struct IosViewportMetrics {
  width : () -> Double
  height : () -> Double
  scale : () -> Double
  safe_area : () -> (Double, Double, Double, Double)
}

///|
/// Construct a static `IosViewportMetrics` defaulting to mobile viewport dimensions
/// (`390x844`, `scale=1.0`, zero safe-area insets).
pub fn IosViewportMetrics::new(
  width~ : Double = 390.0,
  height~ : Double = 844.0,
  scale~ : Double = 1.0,
  safe_area~ : (Double, Double, Double, Double) = (0.0, 0.0, 0.0, 0.0),
) -> IosViewportMetrics {
  {
    width: fn() { width },
    height: fn() { height },
    scale: fn() { scale },
    safe_area: fn() { safe_area },
  }
}

///|
/// iOS multi-display fallback over `IosViewportMetrics`.
pub struct IosWindowManager {
  priv viewport_metrics : IosViewportMetrics
}

///|
pub fn IosWindowManager::new(
  viewport_metrics~ : IosViewportMetrics = IosViewportMetrics::new(),
) -> IosWindowManager {
  { viewport_metrics, }
}

///|
pub fn IosWindowManager::safe_area_insets(
  self : IosWindowManager,
) -> (Double, Double, Double, Double) {
  (self.viewport_metrics.safe_area)()
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn list_displays(
  self,
) {
  let w = (self.viewport_metrics.width)()
  let h = (self.viewport_metrics.height)()
  let sc = (self.viewport_metrics.scale)()
  let bw = if w > 0.0 { w } else { 390.0 }
  let bh = if h > 0.0 { h } else { 844.0 }
  let scale = if sc > 0.0 { sc } else { 1.0 }
  let (top, right, bottom, left) = (self.viewport_metrics.safe_area)()
  let wa_w = (bw - left - right).max(0.0)
  let wa_h = (bh - top - bottom).max(0.0)
  [
    {
      id: "ios-screen-0",
      name: "iOS Main Screen",
      bounds: { x: 0.0, y: 0.0, width: bw, height: bh, },
      work_area: { x: left, y: top, width: wa_w, height: wa_h, },
      scale_factor: scale,
      primary: true,
      rotation_deg: 0,
    },
  ]
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn open_window(
  _self,
  _spec,
) {
  Err("secondary windows unsupported on iOS")
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn close_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn set_window_bounds(
  _self,
  _id,
  _x,
  _y,
  _w,
  _h,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn set_window_title(
  _self,
  _id,
  _title,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn show_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn hide_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn focus_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn list_windows(
  _self,
) {
  []
}

///|
pub impl @caps_window.WindowManagerDriver for IosWindowManager with fn close_all_secondary(
  _self,
) {
  ()
}
