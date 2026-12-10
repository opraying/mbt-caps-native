///|
/// Native watchOS `AudioOutputDriver` over `@AVFAudio.AVAudioEngine` +
/// `@AVFAudio.AVAudioPlayerNode` + `@AVFAudio.AVAudioPCMBuffer`.
///
/// watchOS does not expose `RemoteIO` AudioUnit (`OBJC2_HAS_AUDIO_UNIT == 0`),
/// so PCM output routes through `AVAudioEngine` + `AVAudioPlayerNode`, failing
/// honestly when `AVAudioEngine` is unavailable or running outside a watchOS
/// app bundle.

///|
pub struct WatchOsAudioStreamHandle {
  engine : @AVFAudio.AVAudioEngine
  player : @AVFAudio.AVAudioPlayerNode
  format : @AVFAudio.AVAudioFormat
  sample_rate : Double
  channels : Int32
  frames_per_buffer : Int32
  mut running : Bool
  mut closed : Bool
  mut buffered : Int32
  mut played_frames : Int64
}

///|
pub struct WatchOsAudioOutputDriver {
  _tag : Unit
}

///|
pub fn WatchOsAudioOutputDriver::new() -> WatchOsAudioOutputDriver {
  { _tag: (), }
}

///|
fn watchos_le_f32_from_bytes(b : BytesView, off : Int32) -> Float {
  let u : UInt32 = b[off].to_uint() |
    (b[off + 1].to_uint() << 8) |
    (b[off + 2].to_uint() << 16) |
    (b[off + 3].to_uint() << 24)
  Float::reinterpret_from_uint(u)
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn start(
  self,
) {
  if self.closed {
    raise @caps_audio.AudioError::InvalidState("watchOS audio stream is closed")
  }
  if self.running {
    return
  }
  self.engine.start() catch {
    e =>
      raise @caps_audio.AudioError::InvalidState(
        "AVAudioEngine start failed: \{e}",
      )
  }
  self.player.play()
  self.running = true
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn suspend(
  self,
) {
  if self.closed {
    return
  }
  self.player.pause()
  self.engine.pause()
  self.running = false
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn resume_(
  self,
) {
  @caps_audio.AudioOutputStreamHandle::start(self)
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn close(
  self,
) {
  if self.closed {
    return
  }
  self.closed = true
  self.running = false
  self.player.stop()
  self.engine.stop()
  self.buffered = 0
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if self.closed || frame_count <= 0 || self.channels <= 0 {
    return 0
  }
  let max_frames = samples.length() / self.channels
  let frames = if frame_count < max_frames { frame_count } else { max_frames }
  if frames <= 0 {
    return 0
  }
  let buf = match
    @AVFAudio.AVAudioPCMBuffer::alloc().init_with_pcm_format(
      self.format,
      frame_capacity=frames.reinterpret_as_uint(),
    ) {
    Some(b) => b
    None => return 0
  }
  buf.set_frame_length(frames.reinterpret_as_uint())
  let ch_ptrs = buf.float_channel_data()
  if ch_ptrs.is_null() {
    return 0
  }
  for c in 0..<self.channels {
    let ch_ptr = ch_ptrs.read_ptr(c.to_int64())
    if ch_ptr.is_null() {
      continue
    }
    for f in 0..<frames {
      let s = samples[f * self.channels + c]
      ch_ptr.write_f32(s, offset=f.to_int64() * 4L)
    }
  }
  self.buffered += frames
  self.player.schedule_buffer(buf, fn() {
    self.buffered = (self.buffered - frames).max(0)
    self.played_frames += frames.to_int64()
  })
  frames
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn push_f32_bytes(
  self,
  pcm_le,
) {
  if self.closed || self.channels <= 0 {
    return 0
  }
  let stride = self.channels * 4
  let frames = pcm_le.length() / stride
  if frames <= 0 {
    return 0
  }
  let flat = FixedArray::make(frames * self.channels, (0.0 : Float))
  for i in 0..<(frames * self.channels) {
    flat[i] = watchos_le_f32_from_bytes(pcm_le, i * 4)
  }
  @caps_audio.AudioOutputStreamHandle::push_f32_samples(self, flat, frames)
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn available_write_frames(
  self,
) {
  if self.closed {
    0
  } else {
    let cap = self.frames_per_buffer * 4
    (cap - self.buffered).max(0)
  }
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn buffered_frames(
  self,
) {
  self.buffered
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn current_time_seconds(
  self,
) {
  if self.sample_rate > 0.0 {
    self.played_frames.to_double() / self.sample_rate
  } else {
    0.0
  }
}

///|
pub impl @caps_audio.AudioOutputStreamHandle for WatchOsAudioStreamHandle with fn output_latency_seconds(
  self,
) {
  if self.sample_rate > 0.0 {
    self.frames_per_buffer.to_double() / self.sample_rate
  } else {
    0.0
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for WatchOsAudioOutputDriver with fn is_supported(
  _self,
) {
  @apple_common.apple_has_app_bundle() &&
  @AVFAudio.AVAudioEngine::static_class() is Some(_) &&
  @AVFAudio.AVAudioPlayerNode::static_class() is Some(_)
}

///|
pub impl @caps_audio.AudioOutputDriver for WatchOsAudioOutputDriver with fn backend_name(
  _self,
) {
  "watchos-avaudioengine"
}

///|
pub impl @caps_audio.AudioOutputDriver for WatchOsAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  if !@caps_audio.AudioOutputDriver::is_supported(self) {
    raise @caps_audio.AudioError::NotSupported(
      "watchOS AVAudioEngine output requires a signed watchOS app bundle",
    )
  }
  if sample_rate <= 0.0 ||
    channels <= 0 ||
    channels > 2 ||
    frames_per_buffer <= 0 {
    raise @caps_audio.AudioError::RangeError(
      "invalid watchOS audio stream parameters (sr=\{sample_rate}, ch=\{channels}, fpb=\{frames_per_buffer})",
    )
  }
  let fmt = match
    @AVFAudio.AVAudioFormat::alloc().init_standard_format_with_sample_rate_channels(
      sample_rate,
      channels.reinterpret_as_uint(),
    ) {
    Some(f) => f
    None =>
      raise @caps_audio.AudioError::NotSupported(
        "failed to create AVAudioFormat for watchOS output",
      )
  }
  let engine = @AVFAudio.AVAudioEngine::new()
  let player = @AVFAudio.AVAudioPlayerNode::new()
  engine.attach_node(player.as_avaudionode())
  engine.connect_to_format(
    player.as_avaudionode(),
    engine.main_mixer_node().as_avaudionode(),
    format=fmt,
  )
  let handle : WatchOsAudioStreamHandle = {
    engine,
    player,
    format: fmt,
    sample_rate,
    channels,
    frames_per_buffer,
    running: false,
    closed: false,
    buffered: 0,
    played_frames: 0L,
  }
  (handle : &@caps_audio.AudioOutputStreamHandle)
}
