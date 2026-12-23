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
  priv wake : () -> Unit
  priv listeners : Array[(@caps_speech.SpeechEvent) -> Unit]
  priv mut delegate : @AVFAudio.AVSpeechSynthesizerDelegate?
  /// Utterances given to the system and not over yet.
  priv mut unread : Int32
  /// Counts the sessions, so that an answer to a question of an old one is
  /// known to be late.
  priv mut stt_session : Int32
  /// There is a session: the user is being asked, or the microphone is open.
  priv mut listening : Bool
  /// The microphone is closed, the last transcript is still to come.
  priv mut finishing : Bool
}

///|
pub fn AppleSpeechDriver::new(
  headless~ : Bool = false,
  runtime_available~ : Bool = true,
  wake~ : () -> Unit = fn() { () },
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
    wake,
    listeners: [],
    delegate: None,
    unread: 0,
    stt_session: 0,
    listening: false,
    finishing: false,
  }
}

///|
fn AppleSpeechDriver::report(
  self : AppleSpeechDriver,
  ev : @caps_speech.SpeechEvent,
) -> Unit {
  for call in self.listeners.copy() {
    call(ev)
  }
  (self.wake)()
}

///|
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn on_event(
  self,
  handler,
) {
  if self.headless {
    return self.fallback.on_event(handler)
  }
  self.listeners.push(handler)
  () => self.listeners.retain(fn(h) { !physical_equal(h, handler) })
}

///|
fn AppleSpeechDriver::utterance_over(self : AppleSpeechDriver) -> Unit {
  guard self.unread > 0 else { return }
  self.unread -= 1
  if self.unread == 0 {
    self.report(SpeakingEnded)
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
      let delegate = @AVFAudio.AVSpeechSynthesizerDelegate::implement(fn(decl) {
        decl
        |> @AVFAudio.AVSpeechSynthesizerDelegate::on_did_finish_speech_utterance(fn(
            _me,
            _synth,
            _utterance,
          ) {
            self.utterance_over()
          },
        )
        |> @AVFAudio.AVSpeechSynthesizerDelegate::on_did_cancel_speech_utterance(fn(
            _me,
            _synth,
            _utterance,
          ) {
            self.utterance_over()
          },
        )
      })
      // The synthesizer does not keep its delegate alive.
      self.delegate = Some(delegate)
      s.set_delegate(self.delegate)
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
  // Asking without these ends the process.
  for
    key in [
      "NSSpeechRecognitionUsageDescription", "NSMicrophoneUsageDescription",
    ] {
    if !apple_info_has(key) {
      return Err("the app's Info.plist has no \{key}")
    }
  }
  self.close_microphone(None)
  self.stt_session += 1
  let session = self.stt_session
  let may_listen = @Speech.SFSpeechRecognizer::authorization_status()
  if may_listen != @Speech.SFSpeechRecognizerAuthorizationStatus::authorized() &&
    may_listen !=
    @Speech.SFSpeechRecognizerAuthorizationStatus::not_determined() {
    return Err(STT_DENIED)
  }
  let permission = @AVFAudio.AVAudioApplication::shared_instance().record_permission()
  if permission == @AVFAudio.AVAudioApplicationRecordPermission::denied() {
    return Err(MICROPHONE_DENIED)
  }
  if may_listen == @Speech.SFSpeechRecognizerAuthorizationStatus::authorized() &&
    permission == @AVFAudio.AVAudioApplicationRecordPermission::granted() {
    return self.open_microphone(session, options, on_transcript)
  }
  self.listening = true
  let refuse = fn(why : String) {
    if self.stt_session == session {
      self.close_microphone(Some(why))
    }
  }
  // Each asks the user the first time only.
  @Speech.SFSpeechRecognizer::request_authorization(fn(status) {
    if status != @Speech.SFSpeechRecognizerAuthorizationStatus::authorized() {
      refuse(STT_DENIED)
      return
    }
    @AVFAudio.AVAudioApplication::request_record_permission(fn(granted) {
      guard self.stt_session == session else { return }
      if !granted {
        refuse(MICROPHONE_DENIED)
      } else if self.open_microphone(session, options, on_transcript)
        is Err(why) {
        refuse(why)
      }
    })
  })
  Ok(())
}

///|
const STT_DENIED : String = "Speech recognition is turned off for this app in the system settings"

///|
const MICROPHONE_DENIED : String = "The microphone is turned off for this app in the system settings"

///|
/// Whether the Info.plist of the app has `key`. The system ends an app that asks
/// for something without saying why.
pub fn apple_info_has(key : String) -> Bool {
  match @Foundation.NSBundle::main_bundle().info_dictionary() {
    Some(info) => info.get(@Foundation.NSString::of(key)) is Some(_)
    None => false
  }
}

///|
/// Record and recognize; the user has allowed both.
fn AppleSpeechDriver::open_microphone(
  self : AppleSpeechDriver,
  session : Int32,
  options : @caps_speech.SttOptions,
  on_transcript : (@caps_speech.SttTranscript) -> Unit,
) -> Result[Unit, String] {
  let found = if options.locale.trim().is_empty() {
    Some(@Speech.SFSpeechRecognizer::new())
  } else {
    @Speech.SFSpeechRecognizer::new_with_locale(
      @Foundation.NSLocale::locale_with_locale_identifier(options.locale),
    )
  }
  guard found is Some(rec) else {
    return Err("The system does not recognize \{options.locale}")
  }
  if !rec.is_available() {
    return Err("Speech recognition is not available at the moment")
  }
  let req = @Speech.SFSpeechAudioBufferRecognitionRequest::new()
  let request = req.as_sfspeechrecognitionrequest()
  request.set_should_report_partial_results(options.interim_results)
  if options.on_device_only {
    // Otherwise the sound may go to a server.
    if !rec.supports_on_device_recognition() {
      return Err("This computer cannot recognize \{options.locale} by itself")
    }
    request.set_requires_on_device_recognition(true)
  }
  let engine = @AVFAudio.AVAudioEngine::new()
  let input = engine.input_node().as_avaudionode()
  let fmt = input.output_format_for_bus(0UL)
  // A tap in such a format throws.
  if fmt.sample_rate() <= 0.0 || fmt.channel_count() == 0U {
    return Err("There is no microphone")
  }
  input.install_tap_on_bus(0UL, buffer_size=1024U, format=Some(fmt), block=fn(
    buf,
    _when,
  ) {
    req.append_audio_pcm_buffer(buf)
  })
  engine.start() catch {
    e => {
      input.remove_tap_on_bus(0UL)
      return Err("The microphone did not start: \{e}")
    }
  }
  let task = rec.recognition_task_with_request_result_handler(request, fn(
    result,
    error,
  ) {
    guard self.stt_session == session else { return }
    if result is Some(res) {
      on_transcript({
        text: res.best_transcription().formatted_string(),
        is_final: res.is_final(),
        confidence: 1.0,
      })
      if res.is_final() {
        self.close_microphone(None)
      } else {
        (self.wake)()
      }
    } else if error is Some(why) {
      self.close_microphone(
        // Without a word there is no last transcript either.
        if self.finishing {
          None
        } else {
          Some(apple_error_message(why))
        },
      )
    }
  })
  self.recognizer = Some(rec)
  self.audio_engine = Some(engine)
  self.stt_request = Some(req)
  self.stt_task = Some(task)
  self.listening = true
  self.report(ListeningStarted)
  Ok(())
}

///|
pub impl @caps_speech.SpeechDriver for AppleSpeechDriver with fn stop_stt(self) {
  if self.headless {
    self.fallback.stop_stt()
    return
  }
  match (self.audio_engine, self.stt_request) {
    (Some(engine), Some(request)) if !self.finishing => {
      // What was said until now is still made into words.
      self.finishing = true
      engine.input_node().as_avaudionode().remove_tap_on_bus(0UL)
      engine.stop()
      request.end_audio()
    }
    _ => self.close_microphone(None)
  }
}

///|
/// What went wrong in the words of the system, without its domain and number.
pub fn apple_error_message(err : @Objc2Runtime.CocoaError) -> String {
  match err.ns_error() {
    Some(e) => @utf8.decode_lossy(@Objc2Runtime.nserror_message(e))
    None => err.to_string()
  }
}

///|
/// End the session and say so, with the reason when the user did not ask for it.
fn AppleSpeechDriver::close_microphone(
  self : AppleSpeechDriver,
  error : String?,
) -> Unit {
  // Also makes an answer that is still to come a late one.
  self.stt_session += 1
  match self.audio_engine {
    Some(eng) => {
      if !self.finishing {
        eng.input_node().as_avaudionode().remove_tap_on_bus(0UL)
        eng.stop()
      }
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
  self.finishing = false
  if self.listening {
    self.listening = false
    self.report(ListeningEnded(error~))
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
  utterance.set_rate(apple_speech_rate(spec.rate))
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
  self.unread += 1
  self.ensure_synth().speak_utterance(utterance)
  Ok(())
}

///|
/// The system counts from 0 to 1 with the usual pace at 0.5; `rate` is relative
/// to the usual pace. The same as WebKit does for the Web Speech API.
fn apple_speech_rate(rate : Double) -> Double {
  let usual = 0.5
  if rate <= 0.0 {
    0.0
  } else if rate < 1.0 {
    rate * usual
  } else if rate < 10.0 {
    usual + (rate - 1.0) * (1.0 - usual) / 9.0
  } else {
    1.0
  }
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
