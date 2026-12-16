///|
/// Adapter wrapping an `@wa.AudioOutputStreamHandle` as `@caps_audio.AudioPcmStream`.
pub struct WebAudioPcmStream {
  priv inner : &@wa.AudioOutputStreamHandle
}

///|
pub fn WebAudioPcmStream::new(
  inner : &@wa.AudioOutputStreamHandle,
) -> WebAudioPcmStream {
  { inner, }
}

///|
pub impl @caps_audio.AudioPcmStream for WebAudioPcmStream with fn start(self) {
  self.inner.start() catch {
    _ => ()
  }
}

///|
pub impl @caps_audio.AudioPcmStream for WebAudioPcmStream with fn suspend(self) {
  self.inner.suspend() catch {
    _ => ()
  }
}

///|
pub impl @caps_audio.AudioPcmStream for WebAudioPcmStream with fn resume_(self) {
  self.inner.resume_() catch {
    _ => ()
  }
}

///|
pub impl @caps_audio.AudioPcmStream for WebAudioPcmStream with fn close(self) {
  self.inner.close()
}

///|
pub impl @caps_audio.AudioPcmStream for WebAudioPcmStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  self.inner.push_f32_samples(samples, frame_count)
}

///|
/// Adapter wrapping an `@wa.AudioOutputDriver` as `@caps_audio.AudioPcmDriver`.
pub struct WebAudioPcmDriver {
  priv inner : &@wa.AudioOutputDriver
}

///|
pub fn WebAudioPcmDriver::new(
  inner : &@wa.AudioOutputDriver,
) -> WebAudioPcmDriver {
  { inner, }
}

///|
pub impl @caps_audio.AudioPcmDriver for WebAudioPcmDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let stream = self.inner.open_stream(sample_rate, channels, frames_per_buffer) catch {
    _ => return None
  }
  Some(WebAudioPcmStream::new(stream))
}

///|
/// `@caps_audio.AudioGraphDriver` implementation backed by `@wa.AudioHost`.
pub struct WebAudioGraphDriver {
  priv host : @wa.AudioHost
}

///|
pub fn WebAudioGraphDriver::new(
  output~ : &@wa.AudioOutputDriver,
  codec? : &@wa.AudioCodecDriver,
  input_driver? : &@wa.AudioInputDriver,
) -> WebAudioGraphDriver {
  { host: @wa.AudioHost::new(output, codec?, input_driver?), }
}

///|
pub fn WebAudioGraphDriver::host(self : WebAudioGraphDriver) -> @wa.AudioHost {
  self.host
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn last_error(
  self,
) {
  self.host.last_error()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn backend_name(
  self,
) {
  self.host.backend_name()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn is_native_output_supported(
  self,
) {
  self.host.is_native_output_supported()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn codec_backend_name(
  self,
) {
  self.host.codec_backend_name()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn is_input_supported(
  self,
) {
  self.host.is_input_supported()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn input_backend_name(
  self,
) {
  self.host.input_backend_name()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn create_context(
  self,
  sample_rate,
  channels,
  offline_frames,
) {
  self.host.create_context(sample_rate, channels, offline_frames)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn destroy_context(
  self,
  ctx_id,
) {
  self.host.destroy_context(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_target_latency_seconds(
  self,
  ctx_id,
  seconds,
) {
  self.host.set_target_latency_seconds(ctx_id, seconds)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_state(
  self,
  ctx_id,
  state,
) {
  self.host.set_state(ctx_id, state)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_state(
  self,
  ctx_id,
) {
  self.host.get_state(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_current_time(
  self,
  ctx_id,
) {
  self.host.get_current_time(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_base_latency(
  self,
  ctx_id,
) {
  self.host.get_base_latency(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_output_latency(
  self,
  ctx_id,
) {
  self.host.get_output_latency(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_sample_rate(
  self,
  ctx_id,
) {
  self.host.get_sample_rate(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_channels(
  self,
  ctx_id,
) {
  self.host.get_channels(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn destination_node_id(
  self,
  ctx_id,
) {
  self.host.destination_node_id(ctx_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn create_node(
  self,
  ctx_id,
  kind,
  param1,
  param2,
  str1,
) {
  self.host.create_node(ctx_id, kind, param1, param2, str1)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn create_buffer(
  self,
  ctx_id,
  channels,
  length,
  sample_rate,
) {
  self.host.create_buffer(ctx_id, channels, length, sample_rate)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_buffer_channel_f32_le(
  self,
  ctx_id,
  buf_id,
  channel,
  data,
) {
  self.host.set_buffer_channel_f32_le(ctx_id, buf_id, channel, data)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_buffer_channel_f32_le(
  self,
  ctx_id,
  buf_id,
  channel,
) {
  self.host.get_buffer_channel_f32_le(ctx_id, buf_id, channel)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_buffer_channels(
  self,
  ctx_id,
  buf_id,
) {
  self.host.get_buffer_channels(ctx_id, buf_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_buffer_length(
  self,
  ctx_id,
  buf_id,
) {
  self.host.get_buffer_length(ctx_id, buf_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_buffer_sample_rate(
  self,
  ctx_id,
  buf_id,
) {
  self.host.get_buffer_sample_rate(ctx_id, buf_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn bind_source_buffer(
  self,
  ctx_id,
  src_id,
  buf_id,
) {
  self.host.bind_source_buffer(ctx_id, src_id, buf_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn decode_wav_to_buffer(
  self,
  ctx_id,
  wav_bytes,
) {
  self.host.decode_wav_to_buffer(ctx_id, wav_bytes)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn decode_audio_to_buffer(
  self,
  ctx_id,
  audio_bytes,
) {
  self.host.decode_audio_to_buffer(ctx_id, audio_bytes)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn open_input_stream(
  self,
  sample_rate,
  channels,
) {
  self.host.open_input_stream(sample_rate, channels)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn close_input_stream(
  self,
  input_id,
) {
  self.host.close_input_stream(input_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_input_stream_muted(
  self,
  input_id,
  muted,
) {
  self.host.set_input_stream_muted(input_id, muted)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn is_input_stream_muted(
  self,
  input_id,
) {
  self.host.is_input_stream_muted(input_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn create_media_stream_source_node(
  self,
  ctx_id,
  input_id,
) {
  self.host.create_media_stream_source_node(ctx_id, input_id)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_wave_shaper_curve(
  self,
  ctx_id,
  node_id,
  curve,
) {
  self.host.set_wave_shaper_curve(ctx_id, node_id, curve)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn connect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output_idx,
  input_idx,
) {
  self.host.connect_node(ctx_id, src_id, dst_id, output_idx, input_idx)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn connect_param(
  self,
  ctx_id,
  src_id,
  dst_id,
  param_name,
  output_idx,
) {
  self.host.connect_param(ctx_id, src_id, dst_id, param_name, output_idx)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn disconnect_node(
  self,
  ctx_id,
  src_id,
  dst_id,
  output_idx,
  input_idx,
) {
  self.host.disconnect_node(ctx_id, src_id, dst_id, output_idx, input_idx)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn disconnect_param(
  self,
  ctx_id,
  src_id,
  dst_id,
  param_name,
  output_idx,
) {
  self.host.disconnect_param(ctx_id, src_id, dst_id, param_name, output_idx)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_node_prop_num(
  self,
  ctx_id,
  node_id,
  prop,
  value,
) {
  self.host.set_node_prop_num(ctx_id, node_id, prop, value)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_node_prop_num(
  self,
  ctx_id,
  node_id,
  prop,
) {
  self.host.get_node_prop_num(ctx_id, node_id, prop)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_node_prop_str(
  self,
  ctx_id,
  node_id,
  prop,
  value,
) {
  self.host.set_node_prop_str(ctx_id, node_id, prop, value)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn get_node_prop_str(
  self,
  ctx_id,
  node_id,
  prop,
) {
  self.host.get_node_prop_str(ctx_id, node_id, prop)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn set_periodic_wave_coeffs(
  self,
  ctx_id,
  node_id,
  real,
  imag,
  disable_normalization,
) {
  self.host.set_periodic_wave_coeffs(
    ctx_id, node_id, real, imag, disable_normalization,
  )
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn param_schedule(
  self,
  ctx_id,
  node_id,
  param_name,
  op,
  value,
  time_sec,
  tc_or_dur,
  curve,
) {
  self.host.param_schedule(
    ctx_id, node_id, param_name, op, value, time_sec, tc_or_dur, curve,
  )
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn param_get_value(
  self,
  ctx_id,
  node_id,
  param_name,
) {
  self.host.param_get_value(ctx_id, node_id, param_name)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn start_node(
  self,
  ctx_id,
  node_id,
  when_sec,
  offset_sec,
  duration_sec,
) {
  self.host.start_node(ctx_id, node_id, when_sec, offset_sec, duration_sec)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn stop_node(
  self,
  ctx_id,
  node_id,
  when_sec,
) {
  self.host.stop_node(ctx_id, node_id, when_sec)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn analyser_get_float_time(
  self,
  ctx_id,
  node_id,
  len,
) {
  self.host.analyser_get_float_time(ctx_id, node_id, len)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn analyser_get_byte_time(
  self,
  ctx_id,
  node_id,
  len,
) {
  self.host.analyser_get_byte_time(ctx_id, node_id, len)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn analyser_get_float_freq(
  self,
  ctx_id,
  node_id,
  len,
) {
  self.host.analyser_get_float_freq(ctx_id, node_id, len)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn analyser_get_byte_freq(
  self,
  ctx_id,
  node_id,
  len,
) {
  self.host.analyser_get_byte_freq(ctx_id, node_id, len)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn biquad_frequency_response(
  self,
  ctx_id,
  node_id,
  freq_hz,
) {
  self.host.biquad_frequency_response(ctx_id, node_id, freq_hz)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn render_offline_f32_le(
  self,
  ctx_id,
  frames,
) {
  self.host.render_offline_f32_le(ctx_id, frames)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn pump_interleaved_f32_le(
  self,
  ctx_id,
  frames,
) {
  self.host.pump_interleaved_f32_le(ctx_id, frames)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn pump_running_streams(
  self,
  max_quanta_per_stream,
) {
  self.host.pump_running_streams(max_quanta_per_stream~)
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn has_running_live_contexts(
  self,
) {
  self.host.has_running_live_contexts()
}

///|
pub impl @caps_audio.AudioGraphDriver for WebAudioGraphDriver with fn close_all(
  self,
) {
  self.host.close_all()
}
