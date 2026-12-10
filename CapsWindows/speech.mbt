///|
/// Platform implementation of `opraying/caps/Speech` (WindowsSpeechDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsSpeechDriver {
  priv headless : Bool
  priv fallback : @caps_speech.MemorySpeechDriver
}

///|
/// Create a new `WindowsSpeechDriver`.
pub fn WindowsSpeechDriver::new(
  headless~ : Bool = false,
) -> WindowsSpeechDriver {
  {
    headless,
    fallback: @caps_speech.MemorySpeechDriver::new(voices=[
      { id: "win-sapi-david", name: "Microsoft David", locale: "en-US", },
      { id: "win-sapi-zira", name: "Microsoft Zira", locale: "en-US", },
    ]),
  }
}

///|
/// Access the underlying `MemorySpeechDriver` for transcript simulation.
pub fn WindowsSpeechDriver::fallback(
  self : WindowsSpeechDriver,
) -> @caps_speech.MemorySpeechDriver {
  self.fallback
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn is_stt_available(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::is_stt_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn start_stt(
  self,
  opts,
  cb,
) {
  if self.headless {
    @caps_speech.SpeechDriver::start_stt(self.fallback, opts, cb)
  } else {
    Err("Windows speech recognition is not yet bound")
  }
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn stop_stt(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::stop_stt(self.fallback)
  }
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn is_tts_available(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::is_tts_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn voices(self) {
  if self.headless {
    @caps_speech.SpeechDriver::voices(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn speak(
  self,
  spec,
) {
  if self.headless {
    @caps_speech.SpeechDriver::speak(self.fallback, spec)
  } else {
    Err("Windows SAPI/OneCore TTS is not yet bound")
  }
}

///|
pub impl @caps_speech.SpeechDriver for WindowsSpeechDriver with fn stop_speaking(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::stop_speaking(self.fallback)
  }
}

// ---------------------------------------------------------------------------
// 8. WindowsNowPlayingDriver
// ---------------------------------------------------------------------------

///|
/// Windows SystemMediaTransportControls (SMTC) now-playing driver with fallback.
