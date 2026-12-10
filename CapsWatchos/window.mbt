///|
/// Platform implementation of `opraying/caps/Window` (WatchOsWindowManager).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsWindowManager {
  device : WatchOsDeviceDriver
}

///|
pub fn WatchOsWindowManager::new(
  device : WatchOsDeviceDriver,
) -> WatchOsWindowManager {
  { device, }
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn list_displays(
  self,
) {
  let (w, h, sc) = self.device.screen_metrics()
  let bw = if w > 0.0 { w } else { 198.0 }
  let bh = if h > 0.0 { h } else { 242.0 }
  let scale = if sc > 0.0 { sc } else { 2.0 }
  [
    {
      id: "watchos-screen-0",
      name: "Apple Watch Display",
      bounds: { x: 0.0, y: 0.0, width: bw, height: bh, },
      work_area: { x: 0.0, y: 0.0, width: bw, height: bh, },
      scale_factor: scale,
      primary: true,
      rotation_deg: 0,
    },
  ]
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn open_window(
  _self,
  _spec,
) {
  Err("secondary windows are unsupported on watchOS")
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn close_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn set_window_bounds(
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
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn set_window_title(
  _self,
  _id,
  _title,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn show_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn hide_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn focus_window(
  _self,
  _id,
) {
  false
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn list_windows(
  _self,
) {
  []
}

///|
pub impl @caps_window.WindowManagerDriver for WatchOsWindowManager with fn close_all_secondary(
  _self,
) {
  ()
}

///|
