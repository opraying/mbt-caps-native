///|
/// Zero-glue Android NDK `AAudio` output driver delegating directly to
/// `opraying/webaudio/WebAudioAndroid::AndroidAudioDriver` (pure NDK `AAudio`
/// with real burst output latency and zero-copy `push_f32_samples`).
pub struct AndroidAudioOutputDriver {
  priv inner : @WebAudioAndroid.AndroidAudioDriver
}

///|
pub fn AndroidAudioOutputDriver::new() -> AndroidAudioOutputDriver {
  { inner: @WebAudioAndroid.AndroidAudioDriver::new(low_latency=true), }
}

///|
pub impl @caps_audio.AudioOutputDriver for AndroidAudioOutputDriver with fn is_supported(
  self,
) {
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for AndroidAudioOutputDriver with fn backend_name(
  _self,
) {
  if @WebAudioAndroid.is_supported() {
    "aaudio"
  } else {
    "android-audio-unavailable"
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for AndroidAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  if !@WebAudioAndroid.is_supported() {
    raise @WebAudio.AudioError::NotSupported(
      "AAudio output stream unavailable on host",
    )
  }
  let fpb = if frames_per_buffer > 0 { frames_per_buffer } else { 256 }
  @WebAudio.AudioOutputDriver::open_stream(
    self.inner,
    sample_rate,
    channels,
    fpb,
  )
}

///|
pub fn android_audio_codec() -> @WebAudioAndroid.AndroidAudioCodec {
  @WebAudioAndroid.AndroidAudioCodec::new()
}

///|
/// Zero-glue Android NDK `AAudio` microphone input driver delegating directly
/// to `opraying/webaudio/WebAudioAndroid::AndroidAudioInputDriver` (pure
/// lock-free NDK `AAudio`, no Java `AudioRecord` fallback).
pub fn android_audio_input_driver() -> @WebAudioAndroid.AndroidAudioInputDriver {
  @WebAudioAndroid.AndroidAudioInputDriver::new()
}
