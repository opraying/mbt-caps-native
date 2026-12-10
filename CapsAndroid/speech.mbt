///|
/// Platform implementation of `opraying/caps/Speech` (AndroidSpeechDriver).
/// Uses Android `TextToSpeech` (`android.speech.tts.TextToSpeech`) for TTS and
/// `SpeechRecognizer` (`android.speech.SpeechRecognizer`) + `RecognitionListener`
/// for live STT. Fails honestly off-Android or when system speech services are absent.

///|
let m_android_tts_init : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/speech/tts/TextToSpeech", b"<init>", b"(Landroid/content/Context;Landroid/speech/tts/TextToSpeech$OnInitListener;)V",
  false,
)

///|
let m_android_tts_speak_v21 : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/speech/tts/TextToSpeech", b"speak", b"(Ljava/lang/CharSequence;ILandroid/os/Bundle;Ljava/lang/String;)I",
  false,
)

///|
let m_android_sr_create : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/speech/SpeechRecognizer", b"createSpeechRecognizer", b"(Landroid/content/Context;)Landroid/speech/SpeechRecognizer;",
  true,
)

///|
let m_android_sr_set_listener : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/speech/SpeechRecognizer", b"setRecognitionListener", b"(Landroid/speech/RecognitionListener;)V",
  false,
)

///|
let m_android_sr_start_listening : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/speech/SpeechRecognizer", b"startListening", b"(Landroid/content/Intent;)V",
  false,
)

///|
let m_android_set_iterator : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/Set", b"iterator", b"()Ljava/util/Iterator;", false,
)

///|
let m_android_iter_has_next : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/Iterator", b"hasNext", b"()Z", false,
)

///|
let m_android_iter_next : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/Iterator", b"next", b"()Ljava/lang/Object;", false,
)

///|
let m_android_list_size : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/List", b"size", b"()I", false,
)

///|
let m_android_list_get : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/List", b"get", b"(I)Ljava/lang/Object;", false,
)

///|
let m_android_obj_to_string : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/lang/Object", b"toString", b"()Ljava/lang/String;", false,
)

///|
let m_android_bundle_float_array : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/os/Bundle", b"getFloatArray", b"(Ljava/lang/String;)[F", false,
)

///|
pub struct AndroidSpeechDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_speech.MemorySpeechDriver
  priv mut tts : @AndroidSpeechTts.TextToSpeech?
  priv mut tts_init_listener : @AndroidSpeechTts.TextToSpeech_OnInitListener?
  priv mut tts_ready : Bool
  priv mut tts_init_failed : Bool
  priv mut utterance_seq : Int64
  priv mut recognizer : @AndroidSpeech.SpeechRecognizer?
  priv mut recognition_listener : @AndroidSpeech.RecognitionListener?
}

///|
pub fn AndroidSpeechDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidSpeechDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_speech.MemorySpeechDriver::new(
      stt_available=true,
      tts_available=true,
    ),
    tts: None,
    tts_init_listener: None,
    tts_ready: false,
    tts_init_failed: false,
    utterance_seq: 0L,
    recognizer: None,
    recognition_listener: None,
  }
}

///|
pub fn AndroidSpeechDriver::simulate_transcript(
  self : AndroidSpeechDriver,
  transcript : @caps_speech.SttTranscript,
) -> Bool {
  self.mem.simulate_transcript(transcript)
}

///|
fn AndroidSpeechDriver::ensure_tts(
  self : AndroidSpeechDriver,
) -> @AndroidSpeechTts.TextToSpeech? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match self.tts {
    Some(existing) => return Some(existing)
    None => ()
  }
  if self.tts_init_failed {
    return None
  }
  let ctx = match resolve_android_context(self.context, self.activity) {
    Some(c) => c
    None => return None
  }
  let listener = @AndroidSpeechTts.TextToSpeech_OnInitListener::implement(fn(
    status,
  ) {
    // TextToSpeech.SUCCESS == 0
    if status == 0 {
      self.tts_ready = true
    } else {
      self.tts_ready = false
      self.tts_init_failed = true
    }
  }) catch {
    _ => {
      self.tts_init_failed = true
      return None
    }
  }
  let args = m_android_tts_init.borrow_args(2)
  let held_ctx = ctx.as_jobject()
  let held_listener = listener.as_jobject()
  args.set_obj(0, held_ctx)
  args.set_obj(1, held_listener)
  let made = m_android_tts_init.invoke_new(args)
  m_android_tts_init.release_args()
  @JniRuntime.keepalive(held_ctx)
  @JniRuntime.keepalive(held_listener)
  @JniRuntime.check_jni() catch {
    _ => {
      self.tts_init_failed = true
      return None
    }
  }
  match made {
    Some(obj) => {
      let tts = @AndroidSpeechTts.TextToSpeech::from_jobject(obj)
      self.tts = Some(tts)
      self.tts_init_listener = Some(listener)
      Some(tts)
    }
    None => {
      self.tts_init_failed = true
      None
    }
  }
}

///|
fn android_extract_stt_transcript(
  bundle_opt : @AndroidOs.Bundle?,
  is_final : Bool,
) -> @caps_speech.SttTranscript? {
  let bundle = match bundle_opt {
    Some(b) => b
    None => return None
  }
  let results = match
    bundle.get_string_array_list(Some("results_recognition")) {
    Some(list) => list
    None => return None
  }
  let list_obj = results.as_jobject()
  let n = m_android_list_size.invoke_i32_0(list_obj)
  if n <= 0 {
    return None
  }
  let get_args = m_android_list_get.borrow_args(1)
  get_args.set_i32(0, 0)
  let first_opt = m_android_list_get.invoke_obj(list_obj, get_args)
  m_android_list_get.release_args()
  let text = match first_opt {
    Some(obj) =>
      match m_android_obj_to_string.invoke_string_0(obj) {
        Some(s) => s
        None => ""
      }
    None => ""
  }
  if text == "" {
    return None
  }
  let mut confidence = if is_final { 1.0 } else { 0.5 }
  let c_args = m_android_bundle_float_array.borrow_args(1)
  c_args.set_string(0, "confidence_scores")
  let scores_opt = m_android_bundle_float_array.invoke_obj(
    bundle.as_jobject(),
    c_args,
  )
  c_args.drop_locals()
  m_android_bundle_float_array.release_args()
  match scores_opt {
    Some(arr_obj) => {
      let farr = @JniRuntime.JFloatArray::from_jobject(arr_obj)
      if farr.length() > 0 {
        let s = farr.get(0).to_double()
        if s >= 0.0 && s <= 1.0 {
          confidence = s
        }
      }
    }
    None => ()
  }
  Some({ text, is_final, confidence, })
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn is_stt_available(
  self,
) {
  if self.headless {
    return @caps_speech.SpeechDriver::is_stt_available(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) => @AndroidSpeech.is_speech_recognition_available(ctx)
    None => false
  }
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn start_stt(
  self,
  options,
  on_transcript,
) {
  if self.headless {
    return @caps_speech.SpeechDriver::start_stt(
      self.mem,
      options,
      on_transcript,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android SpeechRecognizer requires Android JNI runtime")
  }
  let ctx = match resolve_android_context(self.context, self.activity) {
    Some(c) => c
    None => return Err("Android Context is unavailable for SpeechRecognizer")
  }
  if !@AndroidSpeech.is_speech_recognition_available(ctx) {
    return Err("Android SpeechRecognizer service is unavailable on this device")
  }
  // Tear down any previous recognizer session cleanly.
  @caps_speech.SpeechDriver::stop_stt(self)
  let c_args = m_android_sr_create.borrow_args(1)
  let held_ctx = ctx.as_jobject()
  c_args.set_obj(0, held_ctx)
  let sr_obj = m_android_sr_create.invoke_static_obj(c_args)
  m_android_sr_create.release_args()
  @JniRuntime.keepalive(held_ctx)
  @JniRuntime.check_jni() catch {
    err => return Err("SpeechRecognizer.createSpeechRecognizer failed: \{err}")
  }
  let sr = match sr_obj {
    Some(o) => @AndroidSpeech.SpeechRecognizer::from_jobject(o)
    None => return Err("SpeechRecognizer.createSpeechRecognizer returned null")
  }
  let listener = @AndroidSpeech.RecognitionListener::implement(
    on_results=fn(bundle) {
      match android_extract_stt_transcript(bundle, true) {
        Some(t) => on_transcript(t)
        None => ()
      }
    },
    on_partial_results=fn(bundle) {
      if options.interim_results {
        match android_extract_stt_transcript(bundle, false) {
          Some(t) => on_transcript(t)
          None => ()
        }
      }
    },
  ) catch {
    err => {
      sr.destroy()
      return Err("failed to create RecognitionListener proxy: \{err}")
    }
  }
  let l_args = m_android_sr_set_listener.borrow_args(1)
  let held_l = listener.as_jobject()
  l_args.set_obj(0, held_l)
  m_android_sr_set_listener.invoke_void(sr.as_jobject(), l_args)
  m_android_sr_set_listener.release_args()
  @JniRuntime.keepalive(held_l)
  let intent = @AndroidSpeech.make_recognizer_intent(
    language=options.locale,
    partial_results=options.interim_results,
    prefer_offline=options.on_device_only,
  ) catch {
    err => {
      sr.destroy()
      return Err("failed to build RecognizerIntent: \{err}")
    }
  }
  let s_args = m_android_sr_start_listening.borrow_args(1)
  let held_intent = intent.as_jobject()
  s_args.set_obj(0, held_intent)
  m_android_sr_start_listening.invoke_void(sr.as_jobject(), s_args)
  m_android_sr_start_listening.release_args()
  @JniRuntime.keepalive(held_intent)
  @JniRuntime.check_jni() catch {
    err => {
      sr.destroy()
      return Err("SpeechRecognizer.startListening failed: \{err}")
    }
  }
  self.recognizer = Some(sr)
  self.recognition_listener = Some(listener)
  Ok(())
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn stop_stt(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::stop_stt(self.mem)
    return
  }
  match self.recognizer {
    Some(sr) => {
      sr.stop_listening()
      sr.destroy()
      ignore(self.recognition_listener)
      self.recognizer = None
      self.recognition_listener = None
    }
    None => ()
  }
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn is_tts_available(
  self,
) {
  if self.headless {
    return @caps_speech.SpeechDriver::is_tts_available(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  ignore(self.ensure_tts())
  ignore(self.tts_init_listener)
  self.tts is Some(_) && self.tts_ready && !self.tts_init_failed
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn voices(self) {
  if self.headless {
    return @caps_speech.SpeechDriver::voices(self.mem)
  }
  let tts = match self.ensure_tts() {
    Some(t) => t
    None => return []
  }
  let set_opt = tts.voices()
  let out : Array[@caps_speech.TtsVoice] = []
  match set_opt {
    Some(voice_set) => {
      let iter_opt = m_android_set_iterator.invoke_obj_0(voice_set.as_jobject())
      match iter_opt {
        Some(iter) =>
          while m_android_iter_has_next.invoke_bool_0(iter) {
            match m_android_iter_next.invoke_obj_0(iter) {
              Some(v_obj) => {
                let v = @AndroidSpeechTts.Voice::from_jobject(v_obj)
                let id = v.name().unwrap_or("")
                if id != "" {
                  let locale = match v.locale() {
                    Some(loc) => loc.to_language_tag()
                    None => "en-US"
                  }
                  out.push({ id, name: id, locale, })
                }
              }
              None => ()
            }
          }
        None => ()
      }
    }
    None => ()
  }
  out
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn speak(
  self,
  spec,
) {
  if self.headless {
    return @caps_speech.SpeechDriver::speak(self.mem, spec)
  }
  if !@JniRuntime.is_android() {
    return Err("Android TextToSpeech requires Android JNI runtime")
  }
  if spec.text.trim().to_owned() == "" {
    return Err("TTS text must not be empty")
  }
  let tts = match self.ensure_tts() {
    Some(t) => t
    None => return Err("Android TextToSpeech engine failed to initialize")
  }
  if self.tts_init_failed || !self.tts_ready {
    return Err(
      "Android TextToSpeech engine is still initializing or unavailable",
    )
  }
  let rate = if spec.rate <= 0.0 { 1.0 } else { spec.rate }
  let pitch = if spec.pitch <= 0.0 { 1.0 } else { spec.pitch }
  ignore(tts.set_speech_rate(Float::from_double(rate)))
  ignore(tts.set_pitch(Float::from_double(pitch)))
  // Apply requested voice or locale.
  let mut voice_matched = false
  match spec.voice_id {
    Some(want_id) if want_id != "" =>
      match tts.voices() {
        Some(voice_set) =>
          match m_android_set_iterator.invoke_obj_0(voice_set.as_jobject()) {
            Some(iter) =>
              while !voice_matched &&
                    m_android_iter_has_next.invoke_bool_0(iter) {
                match m_android_iter_next.invoke_obj_0(iter) {
                  Some(v_obj) => {
                    let v = @AndroidSpeechTts.Voice::from_jobject(v_obj)
                    if v.name() == Some(want_id) {
                      ignore(tts.set_voice(v))
                      voice_matched = true
                    }
                  }
                  None => ()
                }
              }
            None => ()
          }
        None => ()
      }
    _ => ()
  }
  if !voice_matched && spec.locale != "" {
    let loc = @JavaUtil.Locale::for_language_tag(spec.locale)
    ignore(tts.set_language(loc))
  }
  self.utterance_seq += 1L
  let utterance_id = "caps_tts_\{self.utterance_seq}"
  let args = m_android_tts_speak_v21.borrow_args(4)
  args.set_string(0, spec.text)
  args.set_i32(1, 0) // TextToSpeech.QUEUE_FLUSH
  args.set_obj(2, @JniRuntime.null_object())
  args.set_string(3, utterance_id)
  let rc = m_android_tts_speak_v21.invoke_i32(tts.as_jobject(), args)
  args.drop_locals()
  m_android_tts_speak_v21.release_args()
  @JniRuntime.check_jni() catch {
    err => return Err("Android TextToSpeech.speak failed: \{err}")
  }
  if rc == 0 {
    Ok(())
  } else {
    Err("Android TextToSpeech.speak returned error status \{rc}")
  }
}

///|
pub impl @caps_speech.SpeechDriver for AndroidSpeechDriver with fn stop_speaking(
  self,
) {
  if self.headless {
    @caps_speech.SpeechDriver::stop_speaking(self.mem)
    return
  }
  match self.tts {
    Some(tts) => ignore(tts.stop())
    None => ()
  }
}
