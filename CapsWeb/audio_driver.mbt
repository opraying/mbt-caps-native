///|
/// Zero-glue Browser Web Audio driver delegating directly to
/// `opraying/webaudio/WebAudioBrowser::BrowserAudioOutputDriver` when
/// `window.AudioContext` is present, and cleanly reporting `"null"` /
/// `is_supported() == false` in headless Node runtimes.
pub struct WebAudioOutputDriver {
  priv inner : @WebAudioBrowser.BrowserAudioOutputDriver
}

///|
pub fn WebAudioOutputDriver::new() -> WebAudioOutputDriver {
  { inner: @WebAudioBrowser.BrowserAudioOutputDriver::new(), }
}

///|
extern "js" fn js_has_native_browser_audio_context() -> Bool =
  #|() => {
  #|  const ctor = globalThis.AudioContext ?? globalThis.webkitAudioContext;
  #|  return typeof ctor === "function" && !ctor.__hostShim;
  #|}

///|
pub impl @caps_audio.AudioOutputDriver for WebAudioOutputDriver with fn is_supported(
  self,
) {
  js_has_native_browser_audio_context() &&
  @WebAudio.AudioOutputDriver::is_supported(self.inner)
}

///|
pub impl @caps_audio.AudioOutputDriver for WebAudioOutputDriver with fn backend_name(
  self,
) {
  if js_has_native_browser_audio_context() &&
    @WebAudio.AudioOutputDriver::is_supported(self.inner) {
    @WebAudio.AudioOutputDriver::backend_name(self.inner)
  } else {
    "null"
  }
}

///|
pub impl @caps_audio.AudioOutputDriver for WebAudioOutputDriver with fn open_stream(
  self,
  sample_rate,
  channels,
  frames_per_buffer,
) {
  if !js_has_native_browser_audio_context() {
    raise @WebAudio.AudioError::NotSupported(
      "Browser native AudioContext unavailable",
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
pub fn web_has_native_audio_context() -> Bool {
  js_has_native_browser_audio_context() && @WebAudioBrowser.is_available()
}

///|
pub fn new_web_audio_host() -> @caps_audio.AudioHost {
  @caps_audio.AudioHost::new(
    WebAudioOutputDriver::new(),
    codec=@WebAudioBrowser.BrowserAudioCodec::new(),
    input_driver=@WebAudioBrowser.BrowserAudioInputDriver::new(),
  )
}
