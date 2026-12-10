///|
/// Platform implementation of `opraying/caps/Recorder` (WindowsRecorderDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsRecorderDriver {
  priv headless : Bool
  priv fallback : @caps_recorder.MemoryRecorderDriver
  priv active_wav_path : Ref[String?]
}

///|
/// Creates a `WindowsRecorderDriver`.
pub fn WindowsRecorderDriver::new(
  headless~ : Bool = false,
) -> WindowsRecorderDriver {
  {
    headless,
    fallback: @caps_recorder.MemoryRecorderDriver::new(
      available=true,
      clock_ms=win_now_ms(),
    ),
    active_wav_path: Ref(None),
  }
}

///|
/// Streams raw PCM bytes into the active crash-safe WAV recording and flushes
/// to disk when running on a non-headless Windows host.
pub fn WindowsRecorderDriver::append_audio_pcm(
  self : WindowsRecorderDriver,
  pcm_bytes : Bytes,
) -> Bool {
  let ok = self.fallback.append_audio_pcm(pcm_bytes)
  if ok && !self.headless && win_desktop_supported() {
    match (self.active_wav_path.val, self.fallback.in_flight_wav_bytes()) {
      (Some(path), Some(raw)) => ignore(win_fs_write_all(path, raw))
      _ => ()
    }
  }
  ok
}

///|
/// Returns the un-repaired in-flight WAV buffer of an active recording.
pub fn WindowsRecorderDriver::in_flight_wav_bytes(
  self : WindowsRecorderDriver,
) -> Bytes? {
  self.fallback.in_flight_wav_bytes()
}

///|
/// Returns the finalized, header-repaired WAV bytes recorded for `output_path`.
pub fn WindowsRecorderDriver::recorded_wav_bytes(
  self : WindowsRecorderDriver,
  output_path : String,
) -> Bytes? {
  self.fallback.recorded_wav_bytes(output_path)
}

///|
/// Repairs a crash-interrupted RIFF/WAVE file on disk by patching its RIFF and
/// `data` chunk lengths from the actual file size, returning the repaired PCM
/// payload byte count.
pub fn WindowsRecorderDriver::repair_wav_file(
  self : WindowsRecorderDriver,
  path : String,
) -> Result[Int64, String] {
  if path.trim().to_owned() == "" {
    return Err("wav path must not be empty")
  }
  if self.headless || !win_desktop_supported() {
    match self.fallback.recorded_wav_bytes(path) {
      Some(raw) => {
        let repaired = @caps_recorder.repair_wav_header(raw)
        let data_len = if repaired.length() >= 44 {
          (repaired.length() - 44).to_int64()
        } else {
          0L
        }
        return Ok(data_len)
      }
      None => return Err("wav file not found: \{path}")
    }
  }
  match win_fs_read_all(path) {
    Err(e) => Err("failed to read wav file '\{path}': \{e}")
    Ok(raw) => {
      if raw.length() < 44 {
        return Err("wav file shorter than 44-byte RIFF header")
      }
      let repaired = @caps_recorder.repair_wav_header(raw)
      match win_fs_write_all(path, repaired) {
        Err(e) => Err("failed to write repaired wav file '\{path}': \{e}")
        Ok(_) => Ok((repaired.length() - 44).to_int64())
      }
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn start_audio_recording(
  self,
  spec,
) {
  if self.headless {
    self.fallback.set_clock_ms(win_now_ms())
    let res = @caps_recorder.RecorderDriver::start_audio_recording(
      self.fallback,
      spec,
    )
    if res is Ok(_) {
      self.active_wav_path.val = Some(spec.output_path)
    }
    return res
  }
  if !win_desktop_supported() {
    return Err("Windows audio recording requires Windows runtime")
  }
  self.fallback.set_clock_ms(win_now_ms())
  match
    @caps_recorder.RecorderDriver::start_audio_recording(self.fallback, spec) {
    Err(e) => Err(e)
    Ok(_) => {
      self.active_wav_path.val = Some(spec.output_path)
      let placeholder = @caps_recorder.build_wav_header(spec.wav_spec, 0)
      match win_fs_write_all(spec.output_path, placeholder) {
        Err(e) => {
          ignore(
            @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback),
          )
          self.active_wav_path.val = None
          return Err("failed to initialize wav file: \{e}")
        }
        Ok(_) => Ok(())
      }
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn stop_audio_recording(
  self,
) {
  if self.headless {
    self.active_wav_path.val = None
    return @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback)
  }
  if !win_desktop_supported() {
    return Err("Windows audio recording requires Windows runtime")
  }
  let out_path = self.active_wav_path.val
  self.active_wav_path.val = None
  match @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback) {
    Err(e) => Err(e)
    Ok(summary) => {
      let target = match out_path {
        Some(p) => p
        None => summary.output_path
      }
      match self.fallback.recorded_wav_bytes(target) {
        Some(repaired) => ignore(win_fs_write_all(target, repaired))
        None => ()
      }
      Ok(summary)
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn audio_recording_state(
  self,
) {
  if !self.headless && !win_desktop_supported() {
    return @caps_recorder.AudioRecordingState::Idle
  }
  @caps_recorder.RecorderDriver::audio_recording_state(self.fallback)
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn begin_video_export(
  self,
  spec,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::begin_video_export(self.fallback, spec)
  } else {
    Err("Windows Media Foundation video export is not yet bound")
  }
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn write_video_rgba_frame(
  self,
  session,
  rgba_bytes,
  pts_ms,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::write_video_rgba_frame(
      self.fallback,
      session,
      rgba_bytes,
      pts_ms,
    )
  } else {
    Err("Windows Media Foundation video export is not yet bound")
  }
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn write_video_pcm_chunk(
  self,
  session,
  pcm_bytes,
  pts_ms,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::write_video_pcm_chunk(
      self.fallback,
      session,
      pcm_bytes,
      pts_ms,
    )
  } else {
    Err("Windows Media Foundation video export is not yet bound")
  }
}

///|
pub impl @caps_recorder.RecorderDriver for WindowsRecorderDriver with fn finish_video_export(
  self,
  session,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::finish_video_export(self.fallback, session)
  } else {
    Err("Windows Media Foundation video export is not yet bound")
  }
}

// ---------------------------------------------------------------------------
// Unit tests
// ---------------------------------------------------------------------------

///|
test "WindowsDiagnosticsDriver & WindowsComplianceDriver structured behavior" {
  let diag = WindowsDiagnosticsDriver::new(headless=true, app_id="app-win-test")
  assert_true(diag.diagnostics_dir().contains("app-win-test"))
  assert_true(diag.wer_report_dir().contains("WER"))
  let dhost = @caps_diagnostics.DiagnosticsHost::new(diag)
  assert_eq(dhost.last_exit_report(), None)
  diag.record_exit_report(
    @caps_diagnostics.ProcessExitReport::new(
      kind=@caps_diagnostics.ExitReasonKind::NativeCrash,
      timestamp_ms=1700000001000L,
      process_name="app.exe",
      description="ACCESS_VIOLATION",
    ),
  )
  diag.record_hang_report(
    @caps_diagnostics.HangReport::new(
      duration_ms=2500L,
      thread_name="ui-main",
      stack_summary="Win32Pump",
      timestamp_ms=1700000002000L,
    ),
  )
  assert_eq(dhost.recent_exit_reports(limit=5).length(), 1)
  assert_eq(dhost.recent_hang_reports(limit=5).length(), 1)
  dhost.clear_reports()
  assert_eq(dhost.last_exit_report(), None)

  let comp = WindowsComplianceDriver::new(headless=true)
  let chost = @caps_compliance.ComplianceHost::new(comp)
  assert_eq(
    chost.tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    chost.request_tracking_auth(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    chost.request_age_signal(),
    Ok(@caps_compliance.AgeSignalBracket::Unknown),
  )
  match chost.attest_device("nonce-win-1") {
    Ok(tok) => {
      assert_eq(tok.provider, "windows-tpm-attest")
      assert_eq(tok.nonce, "nonce-win-1")
    }
    Err(e) => fail("unexpected attestation error: \{e}")
  }
}

///|
test "WindowsExtensionsDriver JumpList shortcuts, widget timelines, and asset packs" {
  let ext = WindowsExtensionsDriver::new(
    headless=true,
    app_id="ext-win",
    base_dir=Some("C:\\Users\\Test\\AppData\\Local\\ext-win"),
  )
  assert_eq(
    ext.jumplist_manifest_path(),
    "C:\\Users\\Test\\AppData\\Local\\ext-win\\jumplist\\shortcuts.json",
  )
  assert_eq(
    ext.widget_timeline_path("clock", @caps_extensions.WidgetFamily::Medium),
    "C:\\Users\\Test\\AppData\\Local\\ext-win\\widgets\\clock__medium.json",
  )
  assert_eq(
    ext.asset_pack_dir("level1"),
    "C:\\Users\\Test\\AppData\\Local\\ext-win\\asset_packs\\level1",
  )

  let ehost = @caps_extensions.ExtensionsHost::new(ext)
  assert_eq(
    ehost.update_widget_timeline(
      "clock",
      @caps_extensions.WidgetFamily::Medium,
      [{ timestamp_ms: 1000L, payload_json: "{\"t\":1}", }],
    ),
    Ok(()),
  )
  assert_eq(ehost.reload_widgets(Some("clock")), Ok(()))
  assert_eq(
    ehost.set_shortcuts([
      {
        id: "new-doc",
        title: "New Document",
        subtitle: Some("Create blank file"),
        icon_name: Some("doc"),
        user_info_json: "{}",
      },
    ]),
    Ok(()),
  )
  assert_eq(ext.fallback().shortcuts().length(), 1)

  ext.register_asset_pack("level1", Map([("map.bin", b"\x01\x02\x03")]))
  assert_eq(
    ehost.request_asset_pack("level1"),
    Ok(
      @caps_extensions.AssetPackState::Installed(
        "C:\\Users\\Test\\AppData\\Local\\ext-win\\asset_packs\\level1",
      ),
    ),
  )
  assert_eq(
    ehost.read_asset_pack_file("level1", "map.bin"),
    Ok(b"\x01\x02\x03"),
  )
  assert_true(ehost.read_asset_pack_file("level1", "../escape") is Err(_))
}

///|
test "WindowsRecorderDriver crash-safe WAV recording & video export + windows_cap_bundle wiring" {
  let rec = WindowsRecorderDriver::new(headless=true)
  let rhost = @caps_recorder.RecorderHost::new(rec)
  let wav_spec = @caps_recorder.WavSpec::new(
    sample_rate=44100,
    channels=1,
    bits_per_sample=16,
  )
  assert_eq(
    rhost.start_audio_recording(
      @caps_recorder.AudioRecordingSpec::new("clip.wav", wav_spec~),
    ),
    Ok(()),
  )
  assert_true(rec.append_audio_pcm(Bytes::make(882, b'\x11')))
  // In-flight WAV still has placeholder 0-size data header until repaired/stopped
  match rec.in_flight_wav_bytes() {
    Some(in_flight) => {
      assert_eq(in_flight.length(), 44 + 882)
      let repaired = @caps_recorder.repair_wav_header(in_flight)
      assert_eq(repaired.length(), 44 + 882)
    }
    None => fail("expected in-flight wav bytes")
  }
  match rhost.stop_audio_recording() {
    Ok(sum) => {
      assert_eq(sum.output_path, "clip.wav")
      assert_eq(sum.bytes_written, 882L)
      assert_eq(sum.duration_ms, 10L)
    }
    Err(e) => fail("unexpected stop error: \{e}")
  }
  assert_eq(rec.repair_wav_file("clip.wav"), Ok(882L))

  // Offscreen video export session
  let vspec : @caps_recorder.VideoExportSpec = {
    output_path: "out.mp4",
    width: 4,
    height: 4,
    fps: 30,
    codec: @caps_recorder.VideoCodec::H264,
    bitrate_kbps: 2000,
    sample_rate: Some(48000),
    channels: Some(2),
  }
  let sid = match rhost.begin_video_export(vspec) {
    Ok(id) => id
    Err(e) => fail("begin_video_export failed: \{e}")
  }
  assert_eq(
    rhost.write_video_rgba_frame(sid, Bytes::make(64, b'\xFF'), 0L),
    Ok(()),
  )
  assert_eq(
    rhost.write_video_rgba_frame(sid, Bytes::make(64, b'\xAA'), 33L),
    Ok(()),
  )
  assert_eq(
    rhost.write_video_pcm_chunk(sid, Bytes::make(128, b'\x00'), 33L),
    Ok(()),
  )
  match rhost.finish_video_export(sid) {
    Ok(vsum) => {
      assert_eq(vsum.frame_count, 2)
      assert_eq(vsum.audio_chunk_count, 1)
      assert_eq(vsum.total_video_bytes, 128L)
      assert_eq(vsum.total_audio_bytes, 128L)
    }
    Err(e) => fail("finish_video_export failed: \{e}")
  }

  // Verify windows_cap_bundle wires diagnostics, compliance, extensions, recorder, and launcher
  let caps = Win32CapBridge::new(headless=true)
  let bundle = windows_cap_bundle(caps, headless=true)
  assert_eq(
    bundle.compliance_host().tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(bundle.diagnostics_host().last_exit_report(), None)
  assert_true(
    bundle
    .extensions_host()
    .set_shortcuts([
      {
        id: "open",
        title: "Open",
        subtitle: None,
        icon_name: None,
        user_info_json: "{}",
      },
    ])
    is Ok(_),
  )
  assert_eq(
    bundle.recorder_host().audio_recording_state(),
    @caps_recorder.AudioRecordingState::Idle,
  )
  assert_false(bundle.launcher_host().is_supported())
}
