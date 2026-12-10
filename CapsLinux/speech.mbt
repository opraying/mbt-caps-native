///|
/// Platform implementation of `opraying/caps/Speech` (LinuxSpeechDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxSpeechDriver {
  priv headless : Bool
  priv fallback : @caps_speech.MemorySpeechDriver
}

///|
/// Create a new `LinuxSpeechDriver`.
pub fn LinuxSpeechDriver::new(headless~ : Bool = false) -> LinuxSpeechDriver {
  {
    headless,
    fallback: @caps_speech.MemorySpeechDriver::new(voices=[
      { id: "linux-espeak-en", name: "eSpeak NG (English)", locale: "en-US", },
    ]),
  }
}

///|
/// Access the underlying `MemorySpeechDriver` for transcript simulation.
pub fn LinuxSpeechDriver::fallback(
  self : LinuxSpeechDriver,
) -> @caps_speech.MemorySpeechDriver {
  self.fallback
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn is_stt_available(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::is_stt_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn start_stt(
  self,
  opts,
  cb,
) {
  if self.headless {
    @caps_speech.SpeechDriver::start_stt(self.fallback, opts, cb)
  } else {
    Err("Linux speech recognition is not yet bound")
  }
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn stop_stt(self) {
  if self.headless {
    @caps_speech.SpeechDriver::stop_stt(self.fallback)
  }
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn is_tts_available(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::is_tts_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn voices(self) {
  if self.headless {
    @caps_speech.SpeechDriver::voices(self.fallback)
  } else {
    []
  }
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn speak(
  self,
  spec,
) {
  if self.headless {
    @caps_speech.SpeechDriver::speak(self.fallback, spec)
  } else {
    Err("Linux Speech Dispatcher TTS is not yet bound")
  }
}

///|
pub impl @caps_speech.SpeechDriver for LinuxSpeechDriver with fn stop_speaking(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::stop_speaking(self.fallback)
  }
}

// ---------------------------------------------------------------------------
// 8. LinuxNowPlayingDriver
// ---------------------------------------------------------------------------

///|
/// Linux MPRIS2 (`org.mpris.MediaPlayer2.Player`) now-playing driver with fallback.
