///|
test "WindowsAudioOutputDriver WASAPI / mock fallback push, clock, suspend/resume, close" {
  let drv = WindowsAudioOutputDriver::new(allow_mock_fallback=true)
  assert_eq(@caps_audio.AudioOutputDriver::is_supported(drv), true)
  assert_eq(@caps_audio.AudioOutputDriver::backend_name(drv), "wasapi")

  let host = @caps_audio.AudioHost::new(drv)
  let ctx = host.create_context(48000.0, 2, 0)
  assert_true(ctx > 0)
  assert_eq(host.active_stream_count(), 1)
  let osc = host.create_node(ctx, 2, 440.0, 0.0, "sine")
  assert_eq(host.connect_node(ctx, osc, host.destination_node_id(ctx), 0, 0), 0)
  assert_eq(host.start_node(ctx, osc, 0.0, 0.0, -1.0), 0)

  let pumped = host.pump_running_streams(max_quanta_per_stream=4)
  assert_true(pumped >= 512)
  assert_eq(host.set_state(ctx, 0), 0)
  assert_eq(host.set_state(ctx, 1), 0)
  host.close_all()
  assert_eq(host.active_stream_count(), 0)
}
