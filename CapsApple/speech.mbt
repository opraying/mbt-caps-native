///|
/// Shared Apple-family implementation of `opraying/caps/Speech`:
/// - TTS via `@AVFAudio.AVSpeechSynthesizer`
/// - Streaming STT via `@Speech.SFSpeechRecognizer` +
///   `@Speech.SFSpeechAudioBufferRecognitionRequest` + `@AVFAudio.AVAudioEngine`.

///|
pub struct AppleSpeechDriver {
  headless : Bool
  runtime_available : Bool
  fallback : &@caps_speech.SpeechDriver
  mut synthesizer : @AVFAudio.AVSpeechSynthesizer?
  mut recognizer : @Speech.SFSpeechRecognizer?
  mut audio_engine : @AVFAudio.AVAudioEngine?
  mut stt_request : @Speech.SFSpeechAudioBufferRecognitionRequest?
  mut stt_task : @Speech.SFSpeechRecognitionTask?
}

///|
pub fn AppleSpeechDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
) -> AppleSpeechDriver {
  {
    headless,
    runtime_available,
    fallback: @caps_speech.MemorySpeechDriver::new(),
    synthesizer: None,
    recognizer: None,
    audio_engine: None,
    stt_request: None,
    stt_task: None,
  }
}

///|
fn AppleSpeechDriver::ensure_synth(
  self : AppleSpeechDriver,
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
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn is_stt_available(
  self,
) {
  if self.headless {
    return self.fallback.is_stt_available()
  }
  if !self.runtime_available ||
    !apple_has_app_bundle() ||
    @Speech.SFSpeechRecognizer::static_class() is None {
    return false
  }
  let rec = match self.recognizer {
    Some(r) => r
    None => {
      let r = @Speech.SFSpeechRecognizer::new()
      self.recognizer = Some(r)
      r
    }
  }
  rec.is_available()
}

///|
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn start_stt(
  self,
  options,
  on_transcript,
) {
  if self.headless {
    return self.fallback.start_stt(options, on_transcript)
  }
  if !self.runtime_available ||
    @Speech.SFSpeechRecognizer::static_class() is None {
    return Err("Apple Speech.framework (SFSpeechRecognizer) is unavailable")
  }
  if !apple_has_app_bundle() {
    return Err(
      "Apple SFSpeechRecognizer requires a signed app bundle with NSSpeechRecognitionUsageDescription",
    )
  }
  let auth = @Objc2Runtime.enum_to_i64(
    @Speech.SFSpeechRecognizer::authorization_status(),
  )
  // SFSpeechRecognizerAuthorizationStatusAuthorized == 3
  if auth != 3L {
    return Err(
      "Apple Speech recognition permission is not authorized (status=\{auth})",
    )
  }
  @caps_speech.SpeechDriver::stop_stt(self)
  let rec = if options.locale.trim().to_owned() != "" {
    let loc = @Foundation.NSLocale::locale_with_locale_identifier(
      options.locale,
    )
    match @Speech.SFSpeechRecognizer::alloc().init_with_locale(loc) {
      Some(r) => r
      None => @Speech.SFSpeechRecognizer::new()
    }
  } else {
    @Speech.SFSpeechRecognizer::new()
  }
  if !rec.is_available() {
    return Err("SFSpeechRecognizer is currently unavailable for this locale")
  }
  let req = @Speech.SFSpeechAudioBufferRecognitionRequest::new()
  req
  .as_sfspeechrecognitionrequest()
  .set_should_report_partial_results(options.interim_results)
  let engine = @AVFAudio.AVAudioEngine::new()
  let input_node = engine.input_node()
  let fmt = input_node.as_avaudionode().output_format_for_bus(0UL)
  input_node
  .as_avaudionode()
  .install_tap_on_bus(0UL, buffer_size=1024U, format=Some(fmt), block=fn(
    buf,
    _when,
  ) {
    req.append_audio_pcm_buffer(buf)
  })
  engine.start() catch {
    e => {
      input_node.as_avaudionode().remove_tap_on_bus(0UL)
      return Err("AVAudioEngine failed to start for STT: \{e}")
    }
  }
  let task = rec.recognition_task_with_request_result_handler(
    req.as_sfspeechrecognitionrequest(),
    fn(res_opt, _err_opt) {
      match res_opt {
        Some(res) => {
          let text = res.best_transcription().formatted_string()
          let is_final = res.is_final()
          on_transcript({ text, is_final, confidence: 1.0, })
        }
        None => ()
      }
    },
  )
  self.recognizer = Some(rec)
  self.audio_engine = Some(engine)
  self.stt_request = Some(req)
  self.stt_task = Some(task)
  Ok(())
}

///|
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn stop_stt(self) {
  if self.headless {
    self.fallback.stop_stt()
    return
  }
  match self.audio_engine {
    Some(eng) => {
      eng.input_node().as_avaudionode().remove_tap_on_bus(0UL)
      eng.stop()
      self.audio_engine = None
    }
    None => ()
  }
  match self.stt_request {
    Some(req) => {
      req.end_audio()
      self.stt_request = None
    }
    None => ()
  }
  match self.stt_task {
    Some(t) => {
      t.cancel()
      self.stt_task = None
    }
    None => ()
  }
}

///|
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn is_tts_available(
  self,
) {
  if self.headless {
    return self.fallback.is_tts_available()
  }
  self.runtime_available &&
  @AVFAudio.AVSpeechSynthesizer::static_class() is Some(_)
}

///|
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn voices(self) {
  if self.headless {
    return self.fallback.voices()
  }
  if !self.runtime_available ||
    @AVFAudio.AVSpeechSynthesisVoice::static_class() is None {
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
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn speak(
  self,
  spec,
) {
  if self.headless {
    return self.fallback.speak(spec)
  }
  if !self.runtime_available {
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
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn stop_speaking(
  self,
) {
  if self.headless {
    self.fallback.stop_speaking()
    return
  }
  if !self.runtime_available {
    return
  }
  match self.synthesizer {
    Some(s) =>
      ignore(
        s.stop_speaking_at_boundary(@AVFAudio.AVSpeechBoundary::immediate()),
      )
    None => ()
  }
}
