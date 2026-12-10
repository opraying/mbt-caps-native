///|
/// Zero-glue Linux PulseAudio/ALSA -> NullSink driver delegating directly to
/// `opraying/webaudio/WebAudioLinux::LinuxAudioDriver`, living strictly in
/// `CapsLinux` so the UI driver and `linux-shell-headless`
/// retain 0 audio `DT_NEEDED`.
pub struct LinuxAudioOutputDriver {
  priv inner : @WebAudioLinux.LinuxAudioDriver
}

///|
pub fn LinuxAudioOutputDriver::new(
  app_name~ : String = "app",
) -> LinuxAudioOutputDriver {
  {
    inner: @WebAudioLinux.LinuxAudioDriver::new(
      allow_null_fallback=true,
      app_name~,
    ),
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for LinuxAudioOutputDriver with fn is_supported(
  self,
) {
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for LinuxAudioOutputDriver with fn backend_name(
  _self,
) {
  if @WebAudioLinux.is_pulse_available() {
    "pulseaudio"
  } else if @WebAudioLinux.is_alsa_available() {
    "alsa"
  } else {
    "linux-nullsink"
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for LinuxAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  let fpb = if frames_per_buffer > 0 { frames_per_buffer } else { 1024 }
  @WebAudio.AudioOutputDriver::open_stream(
    self.inner,
    sample_rate,
    channels,
    fpb,
  )
}

///|
pub fn linux_audio_codec() -> @WebAudioLinux.LinuxAudioCodec {
  @WebAudioLinux.LinuxAudioCodec::new()
}

///|
pub fn linux_audio_input_driver(
  app_name~ : String = "app",
) -> @WebAudioLinux.LinuxAudioInputDriver {
  @WebAudioLinux.LinuxAudioInputDriver::new(allow_null_fallback=true, app_name~)
}
