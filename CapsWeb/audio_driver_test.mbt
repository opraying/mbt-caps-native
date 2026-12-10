///|
test "web/driver audio host builds pure MoonBit Web Audio graph on js" {
  let _has_native = @caps.web_has_native_audio_context()
  let host = @caps.new_web_audio_host()
  assert_eq(host.backend_name(), "null")
  assert_eq(host.is_native_output_supported(), false)

  let ctx = host.create_context(48000.0, 1, 256)
  assert_true(ctx > 0)
  let osc = host.create_node(ctx, 2, 1000.0, 0.0, "sine")
  let dst = host.destination_node_id(ctx)
  assert_eq(host.connect_node(ctx, osc, dst, 0, 0), 0)
  assert_eq(host.start_node(ctx, osc, 0.0, 0.0, -1.0), 0)
  let pcm = host.render_offline_f32_le(ctx, 256)
  assert_eq(pcm.length(), 256 * 4)
  host.close_all()
}
