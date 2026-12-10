///|
/// Zero-glue Windows WASAPI (shared render + headless Session-0 mock fallback)
/// driver delegating directly to `opraying/webaudio/WebAudioWin32::Win32AudioDriver`.
pub struct WindowsAudioOutputDriver {
  priv inner : @WebAudioWin32.Win32AudioDriver
}

///|
pub fn WindowsAudioOutputDriver::new(
  allow_mock_fallback~ : Bool = true,
) -> WindowsAudioOutputDriver {
  {
    inner: @WebAudioWin32.Win32AudioDriver::new(
      mock=false,
      allow_mock_fallback~,
    ),
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for WindowsAudioOutputDriver with fn is_supported(
  self,
) {
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for WindowsAudioOutputDriver with fn backend_name(
  _self,
) {
  "wasapi"
}

///|
pub impl @caps_audio.AudioOutputDriver for WindowsAudioOutputDriver with fn open_stream(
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
pub fn windows_audio_codec() -> @WebAudioWin32.Win32AudioCodec {
  @WebAudioWin32.Win32AudioCodec::new()
}

///|
pub fn windows_audio_input_driver(
  allow_mock_fallback~ : Bool = true,
) -> @WebAudioWin32.Win32AudioInputDriver {
  @WebAudioWin32.Win32AudioInputDriver::new(mock=false, allow_mock_fallback~)
}
