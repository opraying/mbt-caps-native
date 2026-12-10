///|
/// Platform implementation of `opraying/caps/Speech` (WatchOsSpeechDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsSpeechDriver {
  mut synthesizer : @AVFAudio.AVSpeechSynthesizer?
}

///|
pub fn WatchOsSpeechDriver::new() -> WatchOsSpeechDriver {
  { synthesizer: None, }
}

///|
fn WatchOsSpeechDriver::ensure_synth(
  self : WatchOsSpeechDriver,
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
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn is_stt_available(
  _self,
) {
  false
}

///|
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn start_stt(
  _self,
  _options,
  _on_transcript,
) {
  Err("Unavailable: watchOS does not include SFSpeechRecognizer")
}

///|
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn stop_stt(
  _self,
) {
  ()
}

///|
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn is_tts_available(
  _self,
) {
  @AVFAudio.AVSpeechSynthesizer::static_class() is Some(_)
}

///|
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn voices(_self) {
  if @AVFAudio.AVSpeechSynthesisVoice::static_class() is None {
    return []
  }
  let out : Array[@caps_speech.TtsVoice] = []
  let arr = @AVFAudio.AVSpeechSynthesisVoice::speech_voices()
  for v in arr.iter() {
    out.push({ id: v.identifier(), name: v.name(), locale: v.language(), })
  }
  out
}

///|
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn speak(
  self,
  spec,
) {
  if @AVFAudio.AVSpeechSynthesizer::static_class() is None {
    return Err("AVSpeechSynthesizer unavailable")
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
pub impl @caps_speech.SpeechDriver for WatchOsSpeechDriver with fn stop_speaking(
  self,
) {
  match self.synthesizer {
    Some(s) =>
      ignore(
        s.stop_speaking_at_boundary(@AVFAudio.AVSpeechBoundary::immediate()),
      )
    None => ()
  }
}

// ============================================================================
// 11. Now Playing (`MediaPlayer` `MPNowPlayingInfoCenter`)
// ============================================================================

///|
