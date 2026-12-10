///|
/// Zero-glue iOS CoreAudio (`RemoteIO`) driver delegating directly to
/// `opraying/webaudio/WebAudioApple::AppleAudioDriver` (inherits live
/// `MaximumFramesPerSlice >= 4096` and zero-copy `push_f32_samples`).
pub struct IosAudioOutputDriver {
  priv inner : @WebAudioApple.AppleAudioDriver
}

///|
pub fn IosAudioOutputDriver::new(
  headless~ : Bool = false,
) -> IosAudioOutputDriver {
  {
    inner: @WebAudioApple.AppleAudioDriver::new(
      offline=headless,
      allow_offline_fallback=true,
    ),
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for IosAudioOutputDriver with fn is_supported(
  self,
) {
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for IosAudioOutputDriver with fn backend_name(
  _self,
) {
  "audiotoolbox-ios"
}

///|
pub impl @caps_audio.AudioOutputDriver for IosAudioOutputDriver with fn open_stream(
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
pub fn ios_audio_codec() -> @WebAudioApple.AppleAudioCodec {
  @WebAudioApple.AppleAudioCodec::new()
}

///|
pub fn ios_audio_input_driver(
  headless~ : Bool = false,
) -> @WebAudioApple.AppleAudioInputDriver {
  @WebAudioApple.AppleAudioInputDriver::new(offline=headless)
}
