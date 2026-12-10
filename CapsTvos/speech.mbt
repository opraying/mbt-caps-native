///|
/// Platform implementation of `opraying/caps/Speech` (TvOsSpeechDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsSpeechDriver {
  priv mem : @caps_speech.MemorySpeechDriver?
  priv mut synthesizer : @AVFAudio.AVSpeechSynthesizer?
}

///|
pub fn TvOsSpeechDriver::new(headless~ : Bool = false) -> TvOsSpeechDriver {
  let mem = if headless {
    Some(
      @caps_speech.MemorySpeechDriver::new(
        stt_available=false,
        tts_available=true,
      ),
    )
  } else {
    None
  }
  { mem, synthesizer: None, }
}

///|
fn TvOsSpeechDriver::ensure_synth(
  self : TvOsSpeechDriver,
) -> @AVFAudio.AVSpeechSynthesizer {
  match self.synthesizer {
    Some(s) => s
    None => {
      let s = @AVFAudio.AVSpeechSynthesizer::new()
      self.synthesizer = Some(s)
      s
    }
  }
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn is_stt_available(
  _self,
) {
  // Speech framework (SFSpeechRecognizer) is absent on tvOS.
  false
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn start_stt(
  _self,
  _options,
  _on_transcript,
) {
  Err("Unavailable: tvOS does not include Speech framework (STT)")
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn stop_stt(_self) {
  ()
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn is_tts_available(
  self,
) {
  match self.mem {
    Some(m) => @caps_speech.SpeechDriver::is_tts_available(m)
    None => @AVFAudio.AVSpeechSynthesizer::static_class() is Some(_)
  }
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn voices(self) {
  match self.mem {
    Some(m) => return @caps_speech.SpeechDriver::voices(m)
    None => ()
  }
  let out : Array[@caps_speech.TtsVoice] = []
  let arr = @AVFAudio.AVSpeechSynthesisVoice::speech_voices()
  for v in arr.iter() {
    out.push({ id: v.identifier(), name: v.name(), locale: v.language(), })
  }
  out
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn speak(
  self,
  spec,
) {
  match self.mem {
    Some(m) => return @caps_speech.SpeechDriver::speak(m, spec)
    None => ()
  }
  if spec.text.trim().to_owned() == "" {
    return Err("tts text must not be empty")
  }
  let utterance = @AVFAudio.AVSpeechUtterance::new_with_string(spec.text)
  utterance.set_rate(spec.rate)
  utterance.set_pitch_multiplier(spec.pitch)
  utterance.set_volume(spec.volume)
  match spec.voice_id {
    Some(vid) =>
      match @AVFAudio.AVSpeechSynthesisVoice::voice_with_identifier(vid) {
        Some(v) => utterance.set_voice(Some(v))
        None => return Err("unknown tts voice id: \{vid}")
      }
    None =>
      if spec.locale != "" {
        match
          @AVFAudio.AVSpeechSynthesisVoice::voice_with_language(
            language_code=@Foundation.NSString::new_with_string(spec.locale),
          ) {
          Some(v) => utterance.set_voice(Some(v))
          None => ()
        }
      }
  }
  self.ensure_synth().speak_utterance(utterance)
  Ok(())
}

///|
pub impl @caps_speech.SpeechDriver for TvOsSpeechDriver with fn stop_speaking(
  self,
) {
  match self.mem {
    Some(m) => {
      @caps_speech.SpeechDriver::stop_speaking(m)
      return
    }
    None => ()
  }
  match self.synthesizer {
    Some(s) =>
      ignore(
        s.stop_speaking_at_boundary(@AVFAudio.AVSpeechBoundary::immediate()),
      )
    None => ()
  }
}

// ============================================================================
// 12. TvOsBiometricsDriver (Non-biometric `Security` Keychain; Biometrics -> Unavailable)
// ============================================================================

///|
const TVOS_NO_BIOMETRICS_MSG : String = "tvOS does not include Biometrics / LocalAuthentication"

///|
