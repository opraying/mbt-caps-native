///|
/// Platform implementation of `opraying/caps/Window` (WindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Structural viewport metrics callback for `AndroidWindowManager` (decoupled from UI `JniToolkitDriver`).
pub(all) struct AndroidViewportMetrics {
  metrics : () -> (Double, Double, Double)
}

///|
pub fn AndroidViewportMetrics::fixed(
  width~ : Double = 412.0,
  height~ : Double = 915.0,
  scale~ : Double = 1.0,
) -> AndroidViewportMetrics {
  { metrics: fn() { (width, height, scale) }, }
}

///|
pub fn AndroidViewportMetrics::default() -> AndroidViewportMetrics {
  AndroidViewportMetrics::fixed()
}

///|
/// Android display metrics provider over `AndroidViewportMetrics`.
pub struct AndroidWindowManager {
  priv viewport_metrics : AndroidViewportMetrics
}

///|
pub fn AndroidWindowManager::new(
  viewport_metrics~ : AndroidViewportMetrics? = None,
) -> AndroidWindowManager {
  {
    viewport_metrics: viewport_metrics.unwrap_or_else(
      AndroidViewportMetrics::default,
    ),
  }
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn list_displays(
  self,
) {
  let (w, h, sc) = (self.viewport_metrics.metrics)()
  let bw = if w > 0.0 { w } else { 412.0 }
  let bh = if h > 0.0 { h } else { 915.0 }
  let scale = if sc > 0.0 { sc } else { 1.0 }
  [
    {
      id: "android-display-0",
      name: "Android Primary Display",
      bounds: { x: 0.0, y: 0.0, width: bw, height: bh, },
      work_area: { x: 0.0, y: 0.0, width: bw, height: bh, },
      scale_factor: scale,
      primary: true,
      rotation_deg: 0,
    },
  ]
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn open_window(
  _self,
  _spec,
) {
  Err("secondary windows unsupported on Android")
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn close_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn set_window_bounds(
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
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn set_window_title(
  _self,
  _id,
  _title,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn show_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn hide_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn focus_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn list_windows(
  _self,
) {
  []
}

///|
pub impl @caps_window.WindowManagerDriver for AndroidWindowManager with fn close_all_secondary(
  _self,
) {
  ()
}
