///|
/// Platform implementation of `opraying/caps/Recorder` (AndroidRecorderDriver).
/// Uses Android `AudioRecord` for live microphone PCM capture persisted to a
/// crash-safe RIFF/WAVE file on disk (`android_fs_write_all` / `android_fs_append_all`
/// + `repair_wav_header`), and `MediaCodec` + `MediaMuxer` for offscreen MP4
/// video export. Fails honestly off-Android or when codec/hardware init fails.

///|
let m_android_mc_configure : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/media/MediaCodec", b"configure", b"(Landroid/media/MediaFormat;Landroid/view/Surface;Landroid/media/MediaCrypto;I)V",
  false,
)

///|
let m_android_mc_stop : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/media/MediaCodec", b"stop", b"()V", false,
)

///|
let m_android_muxer_add_track : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/media/MediaMuxer", b"addTrack", b"(Landroid/media/MediaFormat;)I", false,
)

///|
let m_android_bb_put_bytes : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/nio/ByteBuffer", b"put", b"([B)Ljava/nio/ByteBuffer;", false,
)

///|
let m_android_buf_position : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/nio/Buffer", b"position", b"(I)Ljava/nio/Buffer;", false,
)

///|
let m_android_buf_limit : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/nio/Buffer", b"limit", b"(I)Ljava/nio/Buffer;", false,
)

///|
priv struct AndroidAudioCaptureSession {
  spec : @caps_recorder.AudioRecordingSpec
  recorder : @AndroidMedia.AudioRecord
  read_buf : @JniRuntime.JByteArray
  read_chunk_bytes : Int32
  started_at_ms : Int64
  mut bytes_written : Int64
}

///|
priv struct AndroidVideoExportSession {
  spec : @caps_recorder.VideoExportSpec
  codec : @AndroidMedia.MediaCodec
  muxer : @AndroidMedia.MediaMuxer
  mut track_index : Int32
  mut muxer_started : Bool
  mut frame_count : Int32
  mut total_video_bytes : Int64
  mut last_pts_ms : Int64
}

///|
pub struct AndroidRecorderDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_recorder.MemoryRecorderDriver
  priv mut clock_ms : Int64
  priv mut active_audio : AndroidAudioCaptureSession?
  priv mut last_audio_state : @caps_recorder.AudioRecordingState
  priv mut next_video_id : Int64
  priv video_sessions : Map[Int64, AndroidVideoExportSession]
}

///|
pub fn AndroidRecorderDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  clock_ms~ : Int64 = 1700000000000L,
) -> AndroidRecorderDriver {
  {
    headless,
    context,
    mem: @caps_recorder.MemoryRecorderDriver::new(available=true, clock_ms~),
    clock_ms,
    active_audio: None,
    last_audio_state: @caps_recorder.AudioRecordingState::Idle,
    next_video_id: 1L,
    video_sessions: Map([]),
  }
}

///|
/// Updates the internal clock timestamp (milliseconds) for deterministic tests.
pub fn AndroidRecorderDriver::set_clock_ms(
  self : AndroidRecorderDriver,
  now_ms : Int64,
) -> Unit {
  self.clock_ms = now_ms
  self.mem.set_clock_ms(now_ms)
}

///|
/// Drains pending PCM bytes from an active Android `AudioRecord` stream to disk.
pub fn AndroidRecorderDriver::pump_audio_recording(
  self : AndroidRecorderDriver,
) -> Int32 {
  if self.headless || !@JniRuntime.is_android() {
    return 0
  }
  let sess = match self.active_audio {
    Some(s) => s
    None => return 0
  }
  let mut total_read = 0
  for _iter = 0; _iter < 16; _iter = _iter + 1 {
    // AudioRecord.READ_NON_BLOCKING == 1
    let n = sess.recorder.read_array_byte_int_int_int(
      sess.read_buf,
      0,
      sess.read_chunk_bytes,
      1,
    )
    if n <= 0 {
      break
    }
    let full = sess.read_buf.to_bytes()
    let chunk = if n < full.length() {
      Bytes::from_array(Array::makei(n, fn(i) { full[i] }))
    } else {
      full
    }
    match android_fs_append_all(sess.spec.output_path, chunk) {
      Ok(_) => {
        sess.bytes_written += n.to_int64()
        total_read += n
      }
      Err(_) => break
    }
  }
  total_read
}

///|
/// Appends raw PCM bytes into the active crash-safe WAV recording session.
pub fn AndroidRecorderDriver::append_audio_pcm(
  self : AndroidRecorderDriver,
  pcm_bytes : Bytes,
) -> Bool {
  if self.headless {
    return self.mem.append_audio_pcm(pcm_bytes)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.active_audio {
    Some(sess) =>
      match android_fs_append_all(sess.spec.output_path, pcm_bytes) {
        Ok(_) => {
          sess.bytes_written += pcm_bytes.length().to_int64()
          true
        }
        Err(_) => false
      }
    None => false
  }
}

///|
/// Returns the un-repaired in-flight WAV buffer (useful for crash-recovery testing).
pub fn AndroidRecorderDriver::in_flight_wav_bytes(
  self : AndroidRecorderDriver,
) -> Bytes? {
  if self.headless {
    return self.mem.in_flight_wav_bytes()
  }
  match self.active_audio {
    Some(sess) =>
      match android_fs_read_all(sess.spec.output_path) {
        Ok(b) => Some(b)
        Err(_) => None
      }
    None => None
  }
}

///|
/// Returns the finalized, header-repaired WAV bytes recorded for `output_path`.
pub fn AndroidRecorderDriver::recorded_wav_bytes(
  self : AndroidRecorderDriver,
  output_path : String,
) -> Bytes? {
  if self.headless {
    return self.mem.recorded_wav_bytes(output_path)
  }
  match android_fs_read_all(output_path) {
    Ok(b) => Some(b)
    Err(_) => None
  }
}

///|
/// Repairs a crash-interrupted WAV file on Android storage (or returns the
/// repaired in-memory buffer in headless mode) using `@caps_recorder.repair_wav_header`.
pub fn AndroidRecorderDriver::repair_wav_file(
  self : AndroidRecorderDriver,
  path : String,
) -> Result[Bytes, String] {
  if !self.headless && @JniRuntime.is_android() {
    match android_fs_read_all(path) {
      Err(e) => Err(e)
      Ok(raw) => {
        let repaired = @caps_recorder.repair_wav_header(raw)
        match android_fs_write_all(path, repaired) {
          Ok(_) => Ok(repaired)
          Err(e) => Err(e)
        }
      }
    }
  } else {
    match self.mem.recorded_wav_bytes(path) {
      Some(b) => Ok(@caps_recorder.repair_wav_header(b))
      None =>
        match self.mem.in_flight_wav_bytes() {
          Some(b) => Ok(@caps_recorder.repair_wav_header(b))
          None => Err("no WAV data found for '\{path}'")
        }
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn start_audio_recording(
  self,
  spec,
) {
  if spec.output_path.trim().to_owned() == "" {
    return Err("output_path must not be empty")
  }
  if !spec.wav_spec.is_valid() {
    return Err("invalid WavSpec")
  }
  if self.headless {
    return @caps_recorder.RecorderDriver::start_audio_recording(self.mem, spec)
  }
  if !@JniRuntime.is_android() {
    return Err("Android audio recording requires Android JNI runtime")
  }
  if self.active_audio is Some(_) {
    return Err("audio recording is already in progress")
  }
  let channel_cfg = if spec.wav_spec.channels <= 1 {
    16 // AudioFormat.CHANNEL_IN_MONO
  } else if spec.wav_spec.channels == 2 {
    12 // AudioFormat.CHANNEL_IN_STEREO
  } else {
    return Err(
      "Android AudioRecord supports mono or stereo capture (got \{spec.wav_spec.channels} channels)",
    )
  }
  let audio_fmt = match spec.wav_spec.bits_per_sample {
    16 => 2 // AudioFormat.ENCODING_PCM_16BIT
    8 => 3 // AudioFormat.ENCODING_PCM_8BIT
    32 => 4 // AudioFormat.ENCODING_PCM_FLOAT
    other => return Err("Android AudioRecord does not support \{other}-bit PCM")
  }
  let min_buf = @AndroidMedia.AudioRecord::get_min_buffer_size(
    spec.wav_spec.sample_rate,
    channel_cfg,
    audio_fmt,
  )
  if min_buf <= 0 {
    return Err(
      "AudioRecord.getMinBufferSize rejected configuration (code=\{min_buf})",
    )
  }
  let buf_bytes = if min_buf * 2 > 4096 { min_buf * 2 } else { 4096 }
  // MediaRecorder.AudioSource.MIC == 1
  let recorder = @AndroidMedia.AudioRecord::new(
    1,
    spec.wav_spec.sample_rate,
    channel_cfg,
    audio_fmt,
    buf_bytes,
  )
  @JniRuntime.check_jni() catch {
    err => return Err("AudioRecord construction failed: \{err}")
  }
  // AudioRecord.STATE_INITIALIZED == 1
  if recorder.state() != 1 {
    recorder.release()
    return Err(
      "AudioRecord failed to initialize (check RECORD_AUDIO permission)",
    )
  }
  let read_buf = match @JniRuntime.JByteArray::make(buf_bytes) {
    Some(arr) => arr
    None => {
      recorder.release()
      return Err("failed to allocate JNI read buffer for AudioRecord")
    }
  }
  let placeholder_hdr = @caps_recorder.build_wav_header(spec.wav_spec, 0)
  match android_fs_write_all(spec.output_path, placeholder_hdr) {
    Err(e) => {
      recorder.release()
      return Err("failed to initialize WAV file: \{e}")
    }
    Ok(_) => ()
  }
  recorder.start_recording()
  @JniRuntime.check_jni() catch {
    err => {
      recorder.release()
      return Err("AudioRecord.startRecording failed: \{err}")
    }
  }
  self.active_audio = Some({
    spec,
    recorder,
    read_buf,
    read_chunk_bytes: buf_bytes,
    started_at_ms: self.clock_ms,
    bytes_written: 0L,
  })
  self.last_audio_state = @caps_recorder.AudioRecordingState::Recording(
    output_path=spec.output_path,
    started_at_ms=self.clock_ms,
    bytes_written=0L,
  )
  Ok(())
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn stop_audio_recording(
  self,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::stop_audio_recording(self.mem)
  }
  if !@JniRuntime.is_android() {
    return Err("Android audio recording requires Android JNI runtime")
  }
  let sess = match self.active_audio {
    Some(s) => s
    None => return Err("no active audio recording session")
  }
  ignore(self.pump_audio_recording())
  sess.recorder.stop()
  sess.recorder.release()
  self.active_audio = None
  let path = sess.spec.output_path
  match android_fs_read_all(path) {
    Ok(raw) => {
      let repaired = @caps_recorder.repair_wav_header(raw)
      match android_fs_write_all(path, repaired) {
        Err(e) => {
          self.last_audio_state = @caps_recorder.AudioRecordingState::Failed(e)
          return Err("failed to finalize WAV header: \{e}")
        }
        Ok(_) => ()
      }
    }
    Err(e) => {
      self.last_audio_state = @caps_recorder.AudioRecordingState::Failed(e)
      return Err("failed to read recorded WAV file for header repair: \{e}")
    }
  }
  let byte_rate = sess.spec.wav_spec.byte_rate().to_int64()
  let duration_ms = if byte_rate > 0L {
    sess.bytes_written * 1000L / byte_rate
  } else {
    0L
  }
  self.last_audio_state = @caps_recorder.AudioRecordingState::Stopped(
    output_path=path,
    duration_ms~,
    bytes_written=sess.bytes_written,
  )
  Ok({
    output_path: path,
    duration_ms,
    bytes_written: sess.bytes_written,
    wav_spec: sess.spec.wav_spec,
  })
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn audio_recording_state(
  self,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::audio_recording_state(self.mem)
  }
  if !@JniRuntime.is_android() {
    return @caps_recorder.AudioRecordingState::Idle
  }
  match self.active_audio {
    Some(sess) =>
      @caps_recorder.AudioRecordingState::Recording(
        output_path=sess.spec.output_path,
        started_at_ms=sess.started_at_ms,
        bytes_written=sess.bytes_written,
      )
    None => self.last_audio_state
  }
}

///|
fn android_rgba_to_nv12(rgba : Bytes, width : Int32, height : Int32) -> Bytes {
  let y_size = width * height
  let uv_size = width / 2 * (height / 2) * 2
  let out = Array::make(y_size + uv_size, b'\x00')
  let mut y_idx = 0
  let mut uv_idx = y_size
  for row = 0; row < height; row = row + 1 {
    for col = 0; col < width; col = col + 1 {
      let px = (row * width + col) * 4
      let r = rgba[px].to_int()
      let g = rgba[px + 1].to_int()
      let b = rgba[px + 2].to_int()
      let yv = ((66 * r + 129 * g + 25 * b + 128) >> 8) + 16
      let yc = if yv < 0 { 0 } else if yv > 255 { 255 } else { yv }
      out[y_idx] = yc.to_byte()
      y_idx += 1
      if (row & 1) == 0 && (col & 1) == 0 && uv_idx + 1 < out.length() {
        let uv = ((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128
        let vv = ((112 * r - 94 * g - 18 * b + 128) >> 8) + 128
        let uc = if uv < 0 { 0 } else if uv > 255 { 255 } else { uv }
        let vc = if vv < 0 { 0 } else if vv > 255 { 255 } else { vv }
        out[uv_idx] = uc.to_byte()
        out[uv_idx + 1] = vc.to_byte()
        uv_idx += 2
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn android_drain_encoder(
  sess : AndroidVideoExportSession,
  end_of_stream : Bool,
) -> Result[Unit, String] {
  let info = @AndroidMedia.MediaCodec_BufferInfo::new()
  let timeout_us = if end_of_stream { 10000L } else { 0L }
  for _step = 0; _step < 64; _step = _step + 1 {
    let out_idx = sess.codec.dequeue_output_buffer(info, timeout_us)
    if out_idx == -1 {
      // INFO_TRY_AGAIN_LATER
      if !end_of_stream {
        break
      }
      continue
    } else if out_idx == -2 {
      // INFO_OUTPUT_FORMAT_CHANGED
      if !sess.muxer_started {
        let fmt = sess.codec.output_format()
        let a = m_android_muxer_add_track.borrow_args(1)
        let held_fmt = fmt.as_jobject()
        a.set_obj(0, held_fmt)
        let track = m_android_muxer_add_track.invoke_i32(
          sess.muxer.as_jobject(),
          a,
        )
        m_android_muxer_add_track.release_args()
        @JniRuntime.keepalive(held_fmt)
        sess.track_index = track
        sess.muxer.start()
        sess.muxer_started = true
      }
    } else if out_idx >= 0 {
      let flags = info.get_flags()
      let size = info.get_size()
      // BUFFER_FLAG_CODEC_CONFIG == 2
      if size > 0 && (flags & 2) == 0 && sess.muxer_started {
        match sess.codec.get_output_buffer(out_idx) {
          Some(out_buf) => {
            let off = info.get_offset()
            let p_args = m_android_buf_position.borrow_args(1)
            p_args.set_i32(0, off)
            ignore(
              m_android_buf_position.invoke_obj(out_buf.as_jobject(), p_args),
            )
            m_android_buf_position.release_args()
            let l_args = m_android_buf_limit.borrow_args(1)
            l_args.set_i32(0, off + size)
            ignore(m_android_buf_limit.invoke_obj(out_buf.as_jobject(), l_args))
            m_android_buf_limit.release_args()
            sess.muxer.write_sample_data(sess.track_index, out_buf, info)
            sess.total_video_bytes += size.to_int64()
          }
          None => ()
        }
      }
      sess.codec.release_output_buffer(out_idx, false)
      // BUFFER_FLAG_END_OF_STREAM == 4
      if (flags & 4) != 0 {
        break
      }
    } else {
      break
    }
  }
  @JniRuntime.check_jni() catch {
    err => return Err("MediaCodec/MediaMuxer drain failed: \{err}")
  }
  Ok(())
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn begin_video_export(
  self,
  spec,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::begin_video_export(self.mem, spec)
  }
  if !@JniRuntime.is_android() {
    return Err("Android MediaCodec video export requires Android JNI runtime")
  }
  if spec.output_path.trim().to_owned() == "" {
    return Err("output_path must not be empty")
  }
  if spec.width <= 0 ||
    spec.height <= 0 ||
    (spec.width & 1) != 0 ||
    (spec.height & 1) != 0 {
    return Err("Android MediaCodec requires positive even width and height")
  }
  let mime = match spec.codec {
    @caps_recorder.VideoCodec::H264 => "video/avc"
    @caps_recorder.VideoCodec::Hevc => "video/hevc"
    @caps_recorder.VideoCodec::Vp9 => "video/x-vnd.on2.vp9"
    @caps_recorder.VideoCodec::ProRes =>
      return Err("ProRes video export is not supported by Android MediaCodec")
  }
  let fmt = @AndroidMedia.MediaFormat::create_video_format(
    mime,
    spec.width,
    spec.height,
  )
  let bitrate = if spec.bitrate_kbps > 0 {
    spec.bitrate_kbps * 1000
  } else {
    2000000
  }
  let fps = if spec.fps > 0 { spec.fps } else { 30 }
  fmt.set_integer("bitrate", bitrate)
  fmt.set_integer("frame-rate", fps)
  fmt.set_integer("i-frame-interval", 1)
  // MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible == 0x7F420888
  fmt.set_integer("color-format", 0x7F420888)
  let codec = @AndroidMedia.MediaCodec::create_encoder_by_type(mime) catch {
    err => return Err("MediaCodec.createEncoderByType(\{mime}) failed: \{err}")
  }
  let c_args = m_android_mc_configure.borrow_args(4)
  let held_fmt = fmt.as_jobject()
  c_args.set_obj(0, held_fmt)
  c_args.set_obj(1, @JniRuntime.null_object())
  c_args.set_obj(2, @JniRuntime.null_object())
  c_args.set_i32(3, 1) // CONFIGURE_FLAG_ENCODE
  m_android_mc_configure.invoke_void(codec.as_jobject(), c_args)
  m_android_mc_configure.release_args()
  @JniRuntime.keepalive(held_fmt)
  @JniRuntime.check_jni() catch {
    err => {
      codec.release()
      return Err("MediaCodec.configure failed: \{err}")
    }
  }
  codec.start()
  // MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4 == 0
  let muxer = @AndroidMedia.MediaMuxer::new(spec.output_path, 0) catch {
    err => {
      m_android_mc_stop.invoke_void_0(codec.as_jobject())
      codec.release()
      return Err("MediaMuxer initialization failed: \{err}")
    }
  }
  let id = self.next_video_id
  self.next_video_id += 1L
  self.video_sessions.set(id, {
    spec,
    codec,
    muxer,
    track_index: -1,
    muxer_started: false,
    frame_count: 0,
    total_video_bytes: 0L,
    last_pts_ms: 0L,
  })
  Ok(@caps_recorder.VideoExportSessionId::new(id))
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn write_video_rgba_frame(
  self,
  session,
  rgba_bytes,
  pts_ms,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::write_video_rgba_frame(
      self.mem,
      session,
      rgba_bytes,
      pts_ms,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android MediaCodec video export requires Android JNI runtime")
  }
  let sess = match self.video_sessions.get(session.value()) {
    Some(s) => s
    None => return Err("unknown video export session \{session.value()}")
  }
  let expected = sess.spec.width * sess.spec.height * 4
  if rgba_bytes.length() != expected {
    return Err(
      "RGBA frame byte length \{rgba_bytes.length()} does not match \{sess.spec.width}x\{sess.spec.height}x4 (\{expected})",
    )
  }
  let yuv = android_rgba_to_nv12(rgba_bytes, sess.spec.width, sess.spec.height)
  let in_idx = sess.codec.dequeue_input_buffer(10000L)
  if in_idx < 0 {
    return Err("MediaCodec input buffer unavailable (timeout)")
  }
  let in_buf = match sess.codec.get_input_buffer(in_idx) {
    Some(b) => b
    None => return Err("MediaCodec.getInputBuffer returned null")
  }
  ignore(in_buf.clear())
  let jbytes = match @JniRuntime.JByteArray::from_bytes(yuv) {
    Some(a) => a
    None => return Err("failed to allocate JNI byte array for YUV frame")
  }
  let p_args = m_android_bb_put_bytes.borrow_args(1)
  let held_j = jbytes.as_jobject()
  p_args.set_obj(0, held_j)
  ignore(m_android_bb_put_bytes.invoke_obj(in_buf.as_jobject(), p_args))
  m_android_bb_put_bytes.release_args()
  @JniRuntime.keepalive(held_j)
  sess.codec.queue_input_buffer(in_idx, 0, yuv.length(), pts_ms * 1000L, 0)
  sess.frame_count += 1
  if pts_ms > sess.last_pts_ms {
    sess.last_pts_ms = pts_ms
  }
  android_drain_encoder(sess, false)
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn write_video_pcm_chunk(
  self,
  session,
  pcm_bytes,
  pts_ms,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::write_video_pcm_chunk(
      self.mem,
      session,
      pcm_bytes,
      pts_ms,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android MediaCodec video export requires Android JNI runtime")
  }
  if self.video_sessions.get(session.value()) is None {
    return Err("unknown video export session \{session.value()}")
  }
  Err(
    "Android MediaCodec MP4 export currently writes video tracks only; AAC audio track muxing is not bound",
  )
}

///|
pub impl @caps_recorder.RecorderDriver for AndroidRecorderDriver with fn finish_video_export(
  self,
  session,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::finish_video_export(self.mem, session)
  }
  if !@JniRuntime.is_android() {
    return Err("Android MediaCodec video export requires Android JNI runtime")
  }
  let sess = match self.video_sessions.get(session.value()) {
    Some(s) => s
    None => return Err("unknown video export session \{session.value()}")
  }
  self.video_sessions.remove(session.value())
  let in_idx = sess.codec.dequeue_input_buffer(10000L)
  if in_idx >= 0 {
    // BUFFER_FLAG_END_OF_STREAM == 4
    sess.codec.queue_input_buffer(in_idx, 0, 0, sess.last_pts_ms * 1000L, 4)
  }
  let drain_res = android_drain_encoder(sess, true)
  m_android_mc_stop.invoke_void_0(sess.codec.as_jobject())
  sess.codec.release()
  if sess.muxer_started {
    sess.muxer.stop()
  }
  sess.muxer.release()
  match drain_res {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let fps = if sess.spec.fps > 0 { sess.spec.fps } else { 30 }
  let duration_ms = if sess.last_pts_ms > 0L {
    sess.last_pts_ms
  } else {
    sess.frame_count.to_int64() * 1000L / fps.to_int64()
  }
  Ok({
    output_path: sess.spec.output_path,
    width: sess.spec.width,
    height: sess.spec.height,
    fps: sess.spec.fps,
    codec: sess.spec.codec,
    frame_count: sess.frame_count,
    audio_chunk_count: 0,
    total_video_bytes: sess.total_video_bytes,
    total_audio_bytes: 0L,
    duration_ms,
  })
}
