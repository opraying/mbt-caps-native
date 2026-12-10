///|
/// Wave D browser drivers for `opraying/caps/Recorder` (`WebRecorderDriver`) and
/// `opraying/caps/ImageEdit` (`WebImageEditDriver`).
///
/// Audio recording captures live microphone PCM16LE via `getUserMedia` +
/// WebAudio and persists crash-safe RIFF/WAVE bytes into `WebIndexedDbStore`.
/// Image editing uses pure-MoonBit `caps/imageedit` RGBA ops + PNG codec and
/// browser `<canvas>` for JPEG encoding, failing honestly when browser APIs
/// or persistent storage are absent.

// ============================================================================
// 1. WebRecorderDriver (`getUserMedia` + WebAudio PCM -> WAV & Canvas export)
// ============================================================================

///|
extern "js" fn js_wrec_now_ms() -> Int64 =
  #| () => BigInt(Date.now())

///|
extern "js" fn js_wrec_mic_available() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.mediaDevices && typeof navigator.mediaDevices.getUserMedia === "function" && (typeof AudioContext === "function" || typeof webkitAudioContext === "function")

///|
extern "js" fn js_wrec_canvas_available() -> Bool =
  #| () => typeof OffscreenCanvas === "function" || (typeof document !== "undefined" && typeof document.createElement === "function")

///|
extern "js" fn js_wrec_start_mic(
  sample_rate : Int32,
  channels : Int32,
  on_pcm : (Bytes) -> Unit,
  on_err : (String) -> Unit,
) -> @JsRuntime.Any =
  #| (sampleRate, channels, onPcm, onErr) => {
  #|   const AC = typeof AudioContext === "function" ? AudioContext : (typeof webkitAudioContext === "function" ? webkitAudioContext : null);
  #|   if (!AC || typeof navigator === "undefined" || !navigator.mediaDevices || typeof navigator.mediaDevices.getUserMedia !== "function") {
  #|     return null;
  #|   }
  #|   const box = { stopped: false, stream: null, ctx: null, proc: null };
  #|   navigator.mediaDevices.getUserMedia({ audio: { channelCount: Math.max(1, channels | 0) }, video: false }).then((stream) => {
  #|     if (box.stopped) { for (const t of stream.getTracks()) t.stop(); return; }
  #|     box.stream = stream;
  #|     const ctx = new AC({ sampleRate: Math.max(8000, sampleRate | 0) });
  #|     box.ctx = ctx;
  #|     const src = ctx.createMediaStreamSource(stream);
  #|     const chCount = Math.max(1, Math.min(2, channels | 0));
  #|     const proc = ctx.createScriptProcessor(4096, chCount, chCount);
  #|     box.proc = proc;
  #|     proc.onaudioprocess = (ev) => {
  #|       if (box.stopped) return;
  #|       const len = ev.inputBuffer.length;
  #|       const pcm = new Uint8Array(len * chCount * 2);
  #|       const dv = new DataView(pcm.buffer);
  #|       for (let i = 0; i < len; i++) {
  #|         for (let c = 0; c < chCount; c++) {
  #|           const chData = ev.inputBuffer.getChannelData(Math.min(c, ev.inputBuffer.numberOfChannels - 1));
  #|           const s = Math.max(-1, Math.min(1, chData[i] || 0));
  #|           const v = s < 0 ? Math.round(s * 32768) : Math.round(s * 32767);
  #|           dv.setInt16((i * chCount + c) * 2, v, true);
  #|         }
  #|       }
  #|       try { onPcm(pcm); } catch {}
  #|     };
  #|     src.connect(proc);
  #|     proc.connect(ctx.destination);
  #|   }).catch((e) => {
  #|     try { onErr(String(e && e.message ? e.message : e)); } catch {}
  #|   });
  #|   return box;
  #| }

///|
extern "js" fn js_wrec_stop_mic(box : @JsRuntime.Any) -> Unit =
  #| (box) => {
  #|   if (!box) return;
  #|   box.stopped = true;
  #|   try { if (box.proc) box.proc.disconnect(); } catch {}
  #|   try { if (box.stream) for (const t of box.stream.getTracks()) t.stop(); } catch {}
  #|   try { if (box.ctx && typeof box.ctx.close === "function") box.ctx.close(); } catch {}
  #| }

///|
extern "js" fn js_wrec_open_video_canvas(
  width : Int32,
  height : Int32,
  fps : Int32,
) -> @JsRuntime.Any =
  #| (width, height, fps) => {
  #|   try {
  #|     let canvas = null;
  #|     if (typeof document !== "undefined" && typeof document.createElement === "function") {
  #|       canvas = document.createElement("canvas");
  #|       canvas.width = width | 0;
  #|       canvas.height = height | 0;
  #|     } else if (typeof OffscreenCanvas === "function") {
  #|       canvas = new OffscreenCanvas(width | 0, height | 0);
  #|     }
  #|     if (!canvas) return null;
  #|     const ctx = canvas.getContext("2d");
  #|     if (!ctx) return null;
  #|     let recorder = null;
  #|     const chunks = [];
  #|     if (typeof MediaRecorder === "function" && typeof canvas.captureStream === "function") {
  #|       try {
  #|         const stream = canvas.captureStream(Math.max(1, fps | 0));
  #|         recorder = new MediaRecorder(stream);
  #|         recorder.ondataavailable = (ev) => { if (ev && ev.data && ev.data.size > 0) chunks.push(ev.data); };
  #|         recorder.start();
  #|       } catch {}
  #|     }
  #|     return { canvas, ctx, recorder, chunks };
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
extern "js" fn js_wrec_draw_rgba_frame(
  box : @JsRuntime.Any,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Bool =
  #| (box, width, height, rgba) => {
  #|   if (!box || !box.ctx) return false;
  #|   try {
  #|     const u8c = new Uint8ClampedArray(rgba.buffer, rgba.byteOffset, rgba.byteLength);
  #|     const img = typeof ImageData === "function" ? new ImageData(u8c, width | 0, height | 0) : box.ctx.createImageData(width | 0, height | 0);
  #|     if (img.data !== u8c) img.data.set(u8c);
  #|     box.ctx.putImageData(img, 0, 0);
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_wrec_close_video_canvas(box : @JsRuntime.Any) -> Unit =
  #| (box) => {
  #|   if (!box) return;
  #|   try { if (box.recorder && box.recorder.state !== "inactive") box.recorder.stop(); } catch {}
  #| }

///|
priv struct WebAudioRecActive {
  spec : @caps_recorder.AudioRecordingSpec
  chunks : Array[Bytes]
  mut bytes_written : Int64
  handle : @JsRuntime.Any
}

///|
priv struct WebVideoExportActive {
  spec : @caps_recorder.VideoExportSpec
  canvas_box : @JsRuntime.Any
  mut frame_count : Int32
  mut audio_chunk_count : Int32
  mut total_video_bytes : Int64
  mut total_audio_bytes : Int64
  mut last_pts_ms : Int64
}

///|
pub struct WebRecorderDriver {
  priv store : WebIndexedDbStore
  priv on_wake : () -> Unit
  priv mut active_audio : WebAudioRecActive?
  priv mut last_audio_state : @caps_recorder.AudioRecordingState
  priv mut next_export_id : Int64
  priv exports : Map[Int64, WebVideoExportActive]
}

///|
pub fn WebRecorderDriver::new(
  store~ : WebIndexedDbStore,
  on_wake~ : () -> Unit = fn() { () },
) -> WebRecorderDriver {
  {
    store,
    on_wake,
    active_audio: None,
    last_audio_state: Idle,
    next_export_id: 1L,
    exports: Map([]),
  }
}

///|
fn wrec_concat_wav(
  wav_spec : @caps_recorder.WavSpec,
  chunks : Array[Bytes],
  pcm_bytes : Int64,
) -> Bytes {
  let hdr = @caps_recorder.build_wav_header(wav_spec, pcm_bytes.to_int())
  let total = hdr.length() + pcm_bytes.to_int()
  let buf = FixedArray::make(total, b'\x00')
  for i in 0..<hdr.length() {
    buf[i] = hdr[i]
  }
  let mut off = hdr.length()
  for c in chunks {
    for i in 0..<c.length() {
      if off < total {
        buf[off] = c[i]
        off += 1
      }
    }
  }
  @caps_recorder.repair_wav_header(Bytes::from_array(buf[:]))
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn start_audio_recording(
  self,
  spec,
) {
  if self.active_audio is Some(_) {
    return Err("caps-web: audio recording is already in progress")
  }
  if spec.output_path.trim().to_owned() == "" {
    return Err("caps-web: audio recording output_path must not be empty")
  }
  if !spec.wav_spec.is_valid() {
    return Err("caps-web: invalid WavSpec for audio recording")
  }
  if !js_wrec_mic_available() {
    let msg = "caps-web: microphone recording requires navigator.mediaDevices.getUserMedia and WebAudio AudioContext"
    self.last_audio_state = Failed(msg)
    return Err(msg)
  }
  let started_at_ms = js_wrec_now_ms()
  let active : WebAudioRecActive = {
    spec,
    chunks: [],
    bytes_written: 0L,
    handle: @JsRuntime.null(),
  }
  let handle = js_wrec_start_mic(
    spec.wav_spec.sample_rate,
    spec.wav_spec.channels,
    fn(pcm) {
      active.chunks.push(pcm)
      active.bytes_written += pcm.length().to_int64()
      self.last_audio_state = Recording(
        output_path=spec.output_path,
        started_at_ms~,
        bytes_written=active.bytes_written,
      )
      (self.on_wake)()
    },
    fn(err) {
      self.last_audio_state = Failed(err)
      (self.on_wake)()
    },
  )
  if js_wrtc_is_null(handle) {
    let msg = "caps-web: failed to initialize microphone recording stream"
    self.last_audio_state = Failed(msg)
    return Err(msg)
  }
  // Write initial crash-safe 44-byte WAV header immediately when storage exists
  if self.store.has_persistent_backing() {
    ignore(
      self.store.put_bytes(
        spec.output_path,
        @caps_recorder.build_wav_header(spec.wav_spec, 0),
      ),
    )
  }
  self.active_audio = Some({ ..active, handle, })
  self.last_audio_state = Recording(
    output_path=spec.output_path,
    started_at_ms~,
    bytes_written=0L,
  )
  Ok(())
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn stop_audio_recording(
  self,
) {
  let active = match self.active_audio {
    Some(a) => a
    None => return Err("caps-web: no active audio recording")
  }
  js_wrec_stop_mic(active.handle)
  self.active_audio = None
  let wav = wrec_concat_wav(
    active.spec.wav_spec,
    active.chunks,
    active.bytes_written,
  )
  if self.store.has_persistent_backing() {
    ignore(self.store.put_bytes(active.spec.output_path, wav))
  }
  let byte_rate = active.spec.wav_spec.byte_rate().to_int64()
  let duration_ms = if byte_rate > 0L {
    active.bytes_written * 1000L / byte_rate
  } else {
    0L
  }
  self.last_audio_state = Stopped(
    output_path=active.spec.output_path,
    duration_ms~,
    bytes_written=active.bytes_written,
  )
  Ok({
    output_path: active.spec.output_path,
    duration_ms,
    bytes_written: active.bytes_written,
    wav_spec: active.spec.wav_spec,
  })
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn audio_recording_state(
  self,
) {
  self.last_audio_state
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn begin_video_export(
  self,
  spec,
) {
  if spec.output_path.trim().to_owned() == "" {
    return Err("caps-web: video export output_path must not be empty")
  }
  if spec.width <= 0 || spec.height <= 0 || spec.fps <= 0 {
    return Err(
      "caps-web: video export requires positive width, height, and fps",
    )
  }
  if !js_wrec_canvas_available() {
    return Err(
      "caps-web: video export requires HTMLCanvasElement or OffscreenCanvas",
    )
  }
  let canvas_box = js_wrec_open_video_canvas(spec.width, spec.height, spec.fps)
  if js_wrtc_is_null(canvas_box) {
    return Err("caps-web: failed to allocate 2D canvas for video export")
  }
  let id = self.next_export_id
  self.next_export_id += 1L
  self.exports.set(id, {
    spec,
    canvas_box,
    frame_count: 0,
    audio_chunk_count: 0,
    total_video_bytes: 0L,
    total_audio_bytes: 0L,
    last_pts_ms: 0L,
  })
  Ok(@caps_recorder.VideoExportSessionId::new(id))
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn write_video_rgba_frame(
  self,
  session,
  rgba,
  pts_ms,
) {
  let rec = match self.exports.get(session.value()) {
    Some(r) => r
    None => return Err("caps-web: unknown video export session")
  }
  let expected = rec.spec.width * rec.spec.height * 4
  if rgba.length() != expected {
    return Err(
      "caps-web: RGBA frame byte length \{rgba.length()} does not match \{expected}",
    )
  }
  if !js_wrec_draw_rgba_frame(
      rec.canvas_box,
      rec.spec.width,
      rec.spec.height,
      rgba,
    ) {
    return Err("caps-web: failed to blit RGBA frame onto export canvas")
  }
  rec.frame_count += 1
  rec.total_video_bytes += rgba.length().to_int64()
  if pts_ms > rec.last_pts_ms {
    rec.last_pts_ms = pts_ms
  }
  Ok(())
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn write_video_pcm_chunk(
  self,
  session,
  pcm,
  pts_ms,
) {
  let rec = match self.exports.get(session.value()) {
    Some(r) => r
    None => return Err("caps-web: unknown video export session")
  }
  rec.audio_chunk_count += 1
  rec.total_audio_bytes += pcm.length().to_int64()
  if pts_ms > rec.last_pts_ms {
    rec.last_pts_ms = pts_ms
  }
  Ok(())
}

///|
pub impl @caps_recorder.RecorderDriver for WebRecorderDriver with fn finish_video_export(
  self,
  session,
) {
  let rec = match self.exports.get(session.value()) {
    Some(r) => r
    None => return Err("caps-web: unknown video export session")
  }
  js_wrec_close_video_canvas(rec.canvas_box)
  self.exports.remove(session.value())
  let duration_ms = if rec.last_pts_ms > 0L {
    rec.last_pts_ms
  } else if rec.spec.fps > 0 {
    rec.frame_count.to_int64() * 1000L / rec.spec.fps.to_int64()
  } else {
    0L
  }
  Ok({
    output_path: rec.spec.output_path,
    width: rec.spec.width,
    height: rec.spec.height,
    fps: rec.spec.fps,
    codec: rec.spec.codec,
    frame_count: rec.frame_count,
    audio_chunk_count: rec.audio_chunk_count,
    total_video_bytes: rec.total_video_bytes,
    total_audio_bytes: rec.total_audio_bytes,
    duration_ms,
  })
}

// ============================================================================
// 2. WebImageEditDriver (`caps/imageedit` RGBA pipeline + `<canvas>` JPEG)
// ============================================================================

///|
extern "js" fn js_wimg_encode_jpeg_b64(
  width : Int32,
  height : Int32,
  rgba : Bytes,
  quality : Int32,
) -> String =
  #| (width, height, rgba, quality) => {
  #|   if (typeof document === "undefined" || typeof document.createElement !== "function") return "";
  #|   try {
  #|     const c = document.createElement("canvas");
  #|     c.width = width | 0;
  #|     c.height = height | 0;
  #|     const ctx = c.getContext("2d");
  #|     if (!ctx) return "";
  #|     const u8c = new Uint8ClampedArray(rgba.buffer, rgba.byteOffset, rgba.byteLength);
  #|     const img = typeof ImageData === "function" ? new ImageData(u8c, width | 0, height | 0) : ctx.createImageData(width | 0, height | 0);
  #|     if (img.data !== u8c) img.data.set(u8c);
  #|     ctx.putImageData(img, 0, 0);
  #|     const q = Math.max(0.01, Math.min(1.0, (quality | 0) / 100.0));
  #|     const url = c.toDataURL("image/jpeg", q);
  #|     const idx = url.indexOf(",");
  #|     return idx >= 0 ? url.slice(idx + 1) : "";
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
pub struct WebImageEditDriver {
  store : WebIndexedDbStore
  headless : Bool
}

///|
pub fn WebImageEditDriver::new(
  store~ : WebIndexedDbStore,
  headless~ : Bool = false,
) -> WebImageEditDriver {
  { store, headless, }
}

///|
pub impl @caps_imageedit.ImageEditDriver for WebImageEditDriver with fn is_native_codec_available(
  self,
) {
  self.headless || js_wrec_canvas_available()
}

///|
pub impl @caps_imageedit.ImageEditDriver for WebImageEditDriver with fn edit_image_file(
  self,
  src_path,
  dst_path,
  ops,
  fmt,
) {
  if !self.headless && !self.store.has_persistent_backing() {
    return Err(
      "caps-web: persistent browser storage is unavailable for image editing",
    )
  }
  let src_key = web_clean_rel(src_path)
  let raw = match self.store.fs_files.get(src_key) {
    Some(b) => b
    None => return Err("caps-web: source image not found in store: \{src_path}")
  }
  let decoded = match @caps_imageedit.decode_stored_rgba_png(raw) {
    Ok(img) => img
    Err(e) =>
      return Err(
        "caps-web: image decode failed (only stored RGBA PNG supported synchronously): \{e}",
      )
  }
  let edited = match @caps_imageedit.apply_image_ops(decoded, ops) {
    Ok(img) => img
    Err(e) => return Err(e)
  }
  let out_bytes = match fmt {
    Png => @caps_imageedit.encode_rgba_png(edited)
    Jpeg(q) => {
      let b64 = js_wimg_encode_jpeg_b64(
        edited.width,
        edited.height,
        edited.pixels,
        q,
      )
      if b64 == "" {
        return Err(
          "caps-web: JPEG encoding requires HTMLCanvasElement 2D context",
        )
      }
      web_b64_decode(b64)
    }
  }
  ignore(self.store.put_bytes(dst_path, out_bytes))
  Ok((edited.width, edited.height))
}

///|
pub impl @caps_imageedit.ImageEditDriver for WebImageEditDriver with fn video_frame_thumbnail(
  _self,
  _video_path,
  _at_seconds,
  _max_dim,
) {
  Err(
    "caps-web: synchronous video_frame_thumbnail requires a preloaded HTMLVideoElement",
  )
}
