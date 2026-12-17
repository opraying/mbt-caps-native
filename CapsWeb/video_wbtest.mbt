///|
/// Host-less (Node/SSR) behavior of the browser video driver:
/// without a DOM `HTMLVideoElement` the driver reports its backend
/// name, rejects sources, and answers transport queries with
/// neutral values. In a real browser `is_supported()` is true and
/// these assertions are skipped.
test "WebVideoDriver: no DOM video element rejects sources" {
  let drv = WebVideoDriver::new()
  let d : &@caps_video.VideoDriver = drv
  if !d.is_supported() {
    assert_eq(d.backend_name(), "htmlvideo")
    assert_eq(
      d.open_source(
        @caps_video.VideoSource::Bytes(
          Bytes::from_array([0, 0, 0, 24, 102, 116, 121, 112]),
        ),
      ),
      -1,
    )
    assert_true(d.last_error().length() > 0)
    assert_true(!d.play(99))
    assert_true(!d.pause(99))
    assert_true(!d.close_source(99))
    assert_true(d.info(99) is None)
    assert_true(d.frame_rgba(99) is None)
    assert_eq(d.current_time(99), 0.0)
    assert_true(!d.is_playing(99))
    assert_true(!d.is_ended(99))
  }
}
