///|
test "MacosAudioOutputDriver live AudioToolbox PcmOutputStream + 128-frame DSP benchmark" {
  let drv = MacosAudioOutputDriver::new(headless=false)
  assert_eq(@caps_audio.AudioOutputDriver::is_supported(drv), true)
  assert_eq(@caps_audio.AudioOutputDriver::backend_name(drv), "audiotoolbox")

  let stream = @caps_audio.AudioOutputDriver::open_stream(drv, 48000.0, 2, 256)
  stream.start()
  let host = @caps_audio.AudioHost::new(
    MacosAudioOutputDriver::new(headless=true),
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

  let q0 = host.pump_interleaved_f32_le(ctx, 128)
  assert_eq(q0.length(), 128 * 2 * 4)
  let wrote = stream.push_f32_bytes(q0[:])
  assert_eq(wrote, 128)
  assert_true(stream.output_latency_seconds() >= 0.0)
  stream.suspend()
  stream.resume_()
  stream.close()

  // Warmup + 2000-quantum 128-frame DSP throughput benchmark (48 kHz stereo full chain)
  let reg = host.registry()
  for _ in 0..<64 {
    ignore(reg.pump_interleaved_f32_le(ctx, 128))
  }
  let quanta = 2000
  let t0 = @Foundation.monotonic_nanos()
  for _ in 0..<quanta {
    let b = reg.pump_interleaved_f32_le(ctx, 128)
    ignore(b.length())
  }
  let t1 = @Foundation.monotonic_nanos()
  let elapsed_ns = (t1 - t0).to_double()
  let us_per_quantum = elapsed_ns / 1000.0 / quanta.to_double()
  // Real-time 128-frame budget at 48 kHz is 128 / 48000 = 2666.6667 us
  let budget_us = 128.0 / 48000.0 * 1_000_000.0
  let headroom_x = if us_per_quantum > 0.0 {
    budget_us / us_per_quantum
  } else {
    0.0
  }
  println(
    "SLICE_Z_MACOS_AUDIO_BENCH quanta=\{quanta} us_per_quantum=\{us_per_quantum} budget_us=\{budget_us} headroom_x=\{headroom_x}",
  )
  assert_true(us_per_quantum >= 0.0 && headroom_x > 1.0)

  // Zero-allocation float32 quantum pump benchmark (the live audio hot path in 0.3.0)
  let f32_buf = FixedArray::make(128 * 2, Float::from_double(0.0))
  for _ in 0..<64 {
    ignore(reg.pump_quantum_f32(ctx, f32_buf))
  }
  let z0 = @Foundation.monotonic_nanos()
  for _ in 0..<quanta {
    ignore(reg.pump_quantum_f32(ctx, f32_buf))
  }
  let z1 = @Foundation.monotonic_nanos()
  let z_us = (z1 - z0).to_double() / 1000.0 / quanta.to_double()
  let z_headroom = if z_us > 0.0 { budget_us / z_us } else { 0.0 }
  println(
    "SLICE_Z_MACOS_AUDIO_BENCH_ZERO_ALLOC quanta=\{quanta} us_per_quantum=\{z_us} budget_us=\{budget_us} headroom_x=\{z_headroom}",
  )
  assert_true(z_us >= 0.0 && z_headroom > 1.0)
  host.close_all()
}
