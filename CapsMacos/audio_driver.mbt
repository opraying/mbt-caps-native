///|
/// Zero-glue macOS CoreAudio driver delegating directly to
/// `opraying/webaudio/WebAudioApple::AppleAudioDriver` (inherits live
/// `MaximumFramesPerSlice >= 4096` and zero-copy `push_f32_samples`).
pub struct MacosAudioOutputDriver {
  priv headless : Bool
  priv inner : @WebAudioApple.AppleAudioDriver
}

///|
pub fn MacosAudioOutputDriver::new(
  headless~ : Bool = false,
) -> MacosAudioOutputDriver {
  {
    headless,
    inner: @WebAudioApple.AppleAudioDriver::new(
      offline=headless,
      allow_offline_fallback=true,
    ),
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for MacosAudioOutputDriver with fn is_supported(
  self,
) {
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for MacosAudioOutputDriver with fn backend_name(
  self,
) {
  if self.headless {
    "audiotoolbox-offline"
  } else {
    "audiotoolbox"
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for MacosAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let fpb = if frames_per_buffer > 0 { frames_per_buffer } else { 256 }
  @WebAudio.AudioOutputDriver::open_stream(
    self.inner,
    sample_rate,
    channels,
    fpb,
  )
}

///|
pub fn macos_audio_codec() -> @WebAudioApple.AppleAudioCodec {
  @WebAudioApple.AppleAudioCodec::new()
}

///|
pub fn macos_audio_input_driver(
  headless~ : Bool = false,
) -> @WebAudioApple.AppleAudioInputDriver {
  @WebAudioApple.AppleAudioInputDriver::new(offline=headless)
}
