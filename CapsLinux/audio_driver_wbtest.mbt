///|
test "LinuxAudioOutputDriver NullSink live push, clock advance, and 128-frame DSP benchmark" {
  let drv = LinuxAudioOutputDriver::new()
  assert_eq(@caps_audio.AudioOutputDriver::is_supported(drv), true)
  let stream = @caps_audio.AudioOutputDriver::open_stream(drv, 48000.0, 2, 256)
  stream.start()

  let host = @caps_audio.AudioHost::new(
    @caps_audio.NullAudioOutputDriver::new(),
  )
  let ctx = host.create_context(48000.0, 2, 0)
  assert_true(ctx > 0)
  let osc = host.create_node(ctx, 2, 440.0, 0.0, "sine")
  let gain = host.create_node(ctx, 1, 0.5, 0.0 / 0.0, "")
  let bq = host.create_node(ctx, 3, 1200.0, 0.707, "lowpass")
  let pan = host.create_node(ctx, 5, 0.25, 0.0 / 0.0, "")
  let comp = host.create_node(ctx, 6, 0.0 / 0.0, 0.0 / 0.0, "")
  let ana = host.create_node(ctx, 7, 256.0, 0.0 / 0.0, "")
  let dst = host.destination_node_id(ctx)
  assert_eq(host.connect_node(ctx, osc, gain, 0, 0), 0)
  assert_eq(host.connect_node(ctx, gain, bq, 0, 0), 0)
  assert_eq(host.connect_node(ctx, bq, pan, 0, 0), 0)
  assert_eq(host.connect_node(ctx, pan, comp, 0, 0), 0)
  assert_eq(host.connect_node(ctx, comp, ana, 0, 0), 0)
  assert_eq(host.connect_node(ctx, ana, dst, 0, 0), 0)
  assert_eq(host.start_node(ctx, osc, 0.0, 0.0, -1.0), 0)

  let q = host.pump_interleaved_f32_le(ctx, 1024)
  assert_eq(stream.push_f32_bytes(q[:]), 1024)
  @GLib.usleep(30000UL)
  let t_sec = stream.current_time_seconds()
  assert_true(t_sec > 0.0)
  stream.suspend()
  stream.resume_()
  stream.close()

  let reg = host.registry()
  for _ in 0..<64 {
    ignore(reg.pump_interleaved_f32_le(ctx, 128))
  }
  let quanta = 2000
  let t0 = @GLib.get_monotonic_time()
  for _ in 0..<quanta {
    let b = reg.pump_interleaved_f32_le(ctx, 128)
    ignore(b.length())
  }
  let t1 = @GLib.get_monotonic_time()
  let us_per_quantum = (t1 - t0).to_double() / quanta.to_double()
  let budget_us = 128.0 / 48000.0 * 1_000_000.0
  let headroom_x = if us_per_quantum > 0.0 {
    budget_us / us_per_quantum
  } else {
    0.0
  }
  println(
    "SLICE_Z_LINUX_AUDIO_BENCH backend=\{@caps_audio.AudioOutputDriver::backend_name(drv)} stream_t_sec=\{t_sec} quanta=\{quanta} us_per_quantum=\{us_per_quantum} budget_us=\{budget_us} headroom_x=\{headroom_x}",
  )
  assert_true(us_per_quantum >= 0.0 && headroom_x > 1.0)
  host.close_all()
}
