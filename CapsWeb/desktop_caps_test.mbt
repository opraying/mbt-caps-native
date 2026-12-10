///|
test "WebWindowManager enumerates screen metrics and manages secondary windows safely in Node" {
  let wm = @caps.WebWindowManager::new(
    fallback_width=1024.0,
    fallback_height=768.0,
    fallback_scale=2.0,
  )
  let disps = @caps_window.WindowManagerDriver::list_displays(wm)
  assert_eq(disps.length(), 1)
  assert_eq(disps[0].scale_factor, 2.0)

  let spec = @caps_window.SecondaryWindowSpec::new(
    "web-sec",
    title="Web Tool",
    width=400.0,
    height=300.0,
  )
  assert_eq(
    @caps_window.WindowManagerDriver::open_window(wm, spec),
    Ok("web-sec"),
  )
  assert_eq(@caps_window.WindowManagerDriver::list_windows(wm), ["web-sec"])
  assert_true(
    @caps_window.WindowManagerDriver::set_window_bounds(
      wm, "web-sec", 10.0, 20.0, 480.0, 360.0,
    ),
  )
  assert_true(
    @caps_window.WindowManagerDriver::set_window_title(
      wm, "web-sec", "Web Tool 2",
    ),
  )
  assert_true(@caps_window.WindowManagerDriver::close_window(wm, "web-sec"))
  assert_eq(@caps_window.WindowManagerDriver::list_windows(wm).length(), 0)
}
