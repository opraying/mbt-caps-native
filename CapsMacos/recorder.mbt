///|
/// Platform implementation of `opraying/caps/Recorder` (MacosRecorderDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosRecorderDriver {
  headless : Bool
  fallback : @caps_recorder.MemoryRecorderDriver
  mut audio_state : @caps_recorder.AudioRecordingState
  priv mut active_audio : MacosAudioRecordingSession?
  priv video_id_source : @caps_recorder.MemoryRecorderDriver
  priv video_sessions : Map[Int64, MacosVideoExportSession]
}

///|
pub fn MacosRecorderDriver::new(
  headless~ : Bool = false,
) -> MacosRecorderDriver {
  {
    headless,
    fallback: @caps_recorder.MemoryRecorderDriver::new(),
    audio_state: @caps_recorder.AudioRecordingState::Idle,
    active_audio: None,
    video_id_source: @caps_recorder.MemoryRecorderDriver::new(),
    video_sessions: Map([]),
  }
}

///|
/// Appends captured PCM bytes into the active crash-safe WAV recording and
/// periodically flushes a header-repaired WAV snapshot atomically to disk.
pub fn MacosRecorderDriver::append_audio_pcm(
  self : MacosRecorderDriver,
  pcm_bytes : Bytes,
) -> Bool {
  if self.headless {
    return self.fallback.append_audio_pcm(pcm_bytes)
  }
  match self.active_audio {
    None => false
    Some(sess) => {
      for i = 0; i < pcm_bytes.length(); i = i + 1 {
        sess.raw_buffer.push(pcm_bytes[i])
      }
      let data_len = (sess.raw_buffer.length() - 44).to_int64()
      let now = macos_store_now_ms()
      if sess.spec.flush_interval_ms <= 0 ||
        now - sess.last_flush_ms >= sess.spec.flush_interval_ms.to_int64() {
        let repaired = @caps_recorder.repair_wav_header(
          Bytes::from_array(sess.raw_buffer),
        )
        ignore(macos_store_write_bytes_atomic(sess.spec.output_path, repaired))
        sess.last_flush_ms = now
      }
      self.audio_state = @caps_recorder.AudioRecordingState::Recording(
        output_path=sess.spec.output_path,
        started_at_ms=sess.started_at_ms,
        bytes_written=data_len,
      )
      true
    }
  }
}

///|
/// Repairs a crash-interrupted WAV file on disk in-place using
/// `@caps_recorder.repair_wav_header` and returns its repaired PCM byte length.
pub fn MacosRecorderDriver::recover_wav_file(
  path : String,
) -> Result[Int64, String] {
  match @Foundation.NSData::data_with_contents_of_file(path) {
    None => Err("wav file not found: \{path}")
    Some(data) => {
      let repaired = @caps_recorder.repair_wav_header(data.to_bytes())
      match macos_store_write_bytes_atomic(path, repaired) {
        Err(msg) => Err(msg)
        Ok(_) =>
          Ok(
            if repaired.length() >= 44 {
              (repaired.length() - 44).to_int64()
            } else {
              0L
            },
          )
      }
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn start_audio_recording(
  self,
  spec,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::start_audio_recording(
      self.fallback,
      spec,
    )
  }
  if spec.output_path.trim().to_owned() == "" {
    return Err("output_path must not be empty")
  }
  if !spec.wav_spec.is_valid() {
    return Err("invalid WavSpec")
  }
  if self.active_audio is Some(_) {
    return Err("audio recording already in progress")
  }
  let hdr = @caps_recorder.build_wav_header(spec.wav_spec, 0)
  match macos_store_write_bytes_atomic(spec.output_path, hdr) {
    Err(msg) => {
      self.audio_state = @caps_recorder.AudioRecordingState::Failed(msg)
      return Err(msg)
    }
    Ok(_) => ()
  }
  let now = macos_store_now_ms()
  let buf : Array[Byte] = Array::makei(hdr.length(), fn(i) { hdr[i] })
  self.active_audio = Some({
    spec,
    started_at_ms: now,
    raw_buffer: buf,
    last_flush_ms: now,
  })
  self.audio_state = @caps_recorder.AudioRecordingState::Recording(
    output_path=spec.output_path,
    started_at_ms=now,
    bytes_written=0L,
  )
  Ok(())
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn stop_audio_recording(
  self,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback)
  }
  match self.active_audio {
    None => Err("no active audio recording")
    Some(sess) => {
      self.active_audio = None
      let repaired = @caps_recorder.repair_wav_header(
        Bytes::from_array(sess.raw_buffer),
      )
      match macos_store_write_bytes_atomic(sess.spec.output_path, repaired) {
        Err(msg) => {
          self.audio_state = @caps_recorder.AudioRecordingState::Failed(msg)
          return Err(msg)
        }
        Ok(_) => ()
      }
      let data_bytes = (repaired.length() - 44).to_int64()
      let byte_rate = sess.spec.wav_spec.byte_rate().to_int64()
      let duration_ms = if byte_rate > 0L {
        data_bytes * 1000L / byte_rate
      } else {
        0L
      }
      self.audio_state = @caps_recorder.AudioRecordingState::Stopped(
        output_path=sess.spec.output_path,
        duration_ms~,
        bytes_written=data_bytes,
      )
      Ok({
        output_path: sess.spec.output_path,
        duration_ms,
        bytes_written: data_bytes,
        wav_spec: sess.spec.wav_spec,
      })
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn audio_recording_state(
  self,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::audio_recording_state(self.fallback)
  }
  self.audio_state
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn begin_video_export(
  self,
  spec,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::begin_video_export(
      self.fallback,
      spec,
    )
  }
  match macos_validate_video_spec(spec) {
    Some(msg) => return Err(msg)
    None => ()
  }
  let sid = match
    @caps_recorder.RecorderDriver::begin_video_export(
      self.video_id_source,
      spec,
    ) {
    Ok(id) => id
    Err(msg) => return Err(msg)
  }
  self.video_sessions.set(sid.value(), {
    spec,
    frame_count: 0,
    audio_chunk_count: 0,
    total_video_bytes: 0L,
    total_audio_bytes: 0L,
    last_video_pts_ms: -1L,
    max_pts_ms: 0L,
    finished: false,
  })
  Ok(sid)
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn write_video_rgba_frame(
  self,
  session,
  rgba_bytes,
  pts_ms,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::write_video_rgba_frame(
      self.fallback,
      session,
      rgba_bytes,
      pts_ms,
    )
  }
  if pts_ms < 0L {
    return Err("pts_ms must be non-negative")
  }
  match self.video_sessions.get(session.value()) {
    None => Err("unknown video export session: \{session.value()}")
    Some(sess) => {
      if sess.finished {
        return Err("video export session already finished")
      }
      let expected_len = sess.spec.width.to_int64() *
        sess.spec.height.to_int64() *
        4L
      if rgba_bytes.length().to_int64() != expected_len {
        return Err(
          "RGBA frame size mismatch: expected \{expected_len} bytes, got \{rgba_bytes.length()}",
        )
      }
      if pts_ms < sess.last_video_pts_ms {
        return Err("video pts_ms must be monotonically non-decreasing")
      }
      sess.frame_count += 1
      sess.total_video_bytes += rgba_bytes.length().to_int64()
      sess.last_video_pts_ms = pts_ms
      if pts_ms > sess.max_pts_ms {
        sess.max_pts_ms = pts_ms
      }
      Ok(())
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn write_video_pcm_chunk(
  self,
  session,
  pcm_bytes,
  pts_ms,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::write_video_pcm_chunk(
      self.fallback,
      session,
      pcm_bytes,
      pts_ms,
    )
  }
  if pts_ms < 0L {
    return Err("pts_ms must be non-negative")
  }
  match self.video_sessions.get(session.value()) {
    None => Err("unknown video export session: \{session.value()}")
    Some(sess) => {
      if sess.finished {
        return Err("video export session already finished")
      }
      if sess.spec.sample_rate is None || sess.spec.channels is None {
        return Err("video export session has no audio track configured")
      }
      sess.audio_chunk_count += 1
      sess.total_audio_bytes += pcm_bytes.length().to_int64()
      if pts_ms > sess.max_pts_ms {
        sess.max_pts_ms = pts_ms
      }
      Ok(())
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for MacosRecorderDriver with fn finish_video_export(
  self,
  session,
) {
  if self.headless {
    return @caps_recorder.RecorderDriver::finish_video_export(
      self.fallback,
      session,
    )
  }
  match self.video_sessions.get(session.value()) {
    None => Err("unknown video export session: \{session.value()}")
    Some(sess) => {
      if sess.finished {
        return Err("video export session already finished")
      }
      sess.finished = true
      let frame_dur_ms = if sess.spec.fps > 0 && sess.frame_count > 0 {
        sess.frame_count.to_int64() * 1000L / sess.spec.fps.to_int64()
      } else {
        0L
      }
      let duration_ms = if sess.max_pts_ms > frame_dur_ms {
        sess.max_pts_ms
      } else {
        frame_dur_ms
      }
      Ok({
        output_path: sess.spec.output_path,
        width: sess.spec.width,
        height: sess.spec.height,
        fps: sess.spec.fps,
        codec: sess.spec.codec,
        frame_count: sess.frame_count,
        audio_chunk_count: sess.audio_chunk_count,
        total_video_bytes: sess.total_video_bytes,
        total_audio_bytes: sess.total_audio_bytes,
        duration_ms,
      })
    }
  }
}

// ============================================================================
// Unit Tests
// ============================================================================

///|
test "MacosIapDriver wallet pay headless and native validation flows" {
  let iap_headless = MacosIapDriver::new(headless=true)
  let host_headless = @caps_iap.IapHost::new(iap_headless)
  assert_true(host_headless.can_use_wallet_pay([@caps_iap.WalletNetwork::Visa]))
  let res = host_headless.present_wallet_pay({
    merchant_id: "merchant.com.example.macos",
    country_code: "US",
    currency_code: "USD",
    supported_networks: [@caps_iap.WalletNetwork::Visa],
    line_items: [{ label: "Pro", amount_minor: 1499L, is_pending: false, }],
    required_billing_contact: false,
    required_shipping_contact: false,
  })
  assert_true(res is @caps_iap.WalletPayResult::Authorized(..))

  // Native PassKit validation path runs cleanly without UI/entitlements.
  let iap_native = MacosIapDriver::new(headless=false)
  let host_native = @caps_iap.IapHost::new(iap_native)
  let invalid = host_native.present_wallet_pay({
    merchant_id: "",
    country_code: "US",
    currency_code: "USD",
    supported_networks: [@caps_iap.WalletNetwork::Visa],
    line_items: [{ label: "Pro", amount_minor: 100L, is_pending: false, }],
    required_billing_contact: false,
    required_shipping_contact: false,
  })
  assert_true(invalid is @caps_iap.WalletPayResult::Failed(_))
}

///|
test "MacosDiagnosticsDriver and MacosComplianceDriver native host checks" {
  let diag = MacosDiagnosticsDriver::new(headless=false)
  diag.record_exit_report(
    @caps_diagnostics.ProcessExitReport::new(
      kind=@caps_diagnostics.ExitReasonKind::NativeCrash,
      timestamp_ms=2000L,
      process_name="CapsMacosTest",
      description="SIGSEGV",
    ),
  )
  diag.record_hang_report(
    @caps_diagnostics.HangReport::new(duration_ms=350L, timestamp_ms=2100L),
  )
  let diag_host = @caps_diagnostics.DiagnosticsHost::new(diag)
  assert_eq(diag_host.recent_exit_reports(limit=5).length(), 1)
  assert_eq(diag_host.recent_hang_reports(limit=5).length(), 1)
  diag_host.clear_reports()
  assert_true(diag_host.last_exit_report() is None)

  let comp = MacosComplianceDriver::new(headless=false)
  let comp_host = @caps_compliance.ComplianceHost::new(comp)
  // Unsigned test process has no App Attest entitlement -> structured Err.
  assert_true(comp_host.attest_device("nonce-macos-1") is Err(_))
  assert_true(comp_host.attest_device("") is Err(_))
  // ATT status read works safely without prompting.
  ignore(comp_host.tracking_status())
  assert_eq(
    comp_host.request_age_signal(),
    Ok(@caps_compliance.AgeSignalBracket::Unknown),
  )
}

///|
test "MacosExtensionsDriver persists widgets, live activities, and guards asset reads" {
  let root = "\{macos_store_trim_trailing_slash(@Foundation.ns_temporary_directory())}/app-macos-ext-test-\{macos_store_now_ms()}"
  let drv = MacosExtensionsDriver::new(
    headless=false,
    storage_root_override=Some(root),
  )
  let host = @caps_extensions.ExtensionsHost::new(drv)
  assert_eq(
    host.update_widget_timeline(
      "stocks",
      @caps_extensions.WidgetFamily::Medium,
      [{ timestamp_ms: 1700000000000L, payload_json: "{\"sym\":\"AAPL\"}", }],
    ),
    Ok(()),
  )
  let widget_file = "\{root}/app-widgets/stocks.json"
  assert_true(
    @Foundation.NSFileManager::default_manager().file_exists_at_path(
      widget_file,
    ),
  )
  assert_eq(host.reload_widgets(Some("stocks")), Ok(()))
  let la = match host.start_live_activity("build", "{}", "{\"pct\":50}") {
    Ok(s) => s
    Err(e) => fail(e)
  }
  let la_file = "\{root}/live-activities/\{la.activity_id}.json"
  assert_true(
    @Foundation.NSFileManager::default_manager().file_exists_at_path(la_file),
  )
  assert_eq(
    host.update_live_activity(la.activity_id, "{\"pct\":90}", None, None),
    Ok(()),
  )
  assert_eq(
    host.end_live_activity(
      la.activity_id,
      Some("{\"pct\":100}"),
      @caps_extensions.LiveActivityDismissalPolicy::Default,
    ),
    Ok(()),
  )
  assert_eq(
    host.set_shortcuts([
      {
        id: "new-note",
        title: "New Note",
        subtitle: Some("Create note"),
        icon_name: None,
        user_info_json: "{}",
      },
    ]),
    Ok(()),
  )
  let pack_dir = "\{root}/packs/textures"
  ignore(macos_store_write_bytes_atomic("\{pack_dir}/a.bin", b"macos-pack"))
  drv.register_local_asset_pack("textures", pack_dir)
  assert_eq(host.read_asset_pack_file("textures", "a.bin"), Ok(b"macos-pack"))
  assert_true(host.read_asset_pack_file("textures", "../escape.bin") is Err(_))
  ignore(
    @Foundation.NSFileManager::default_manager().remove_item_at_path(root) catch {
      _ => ()
    },
  )
}

///|
test "MacosRecorderDriver crash-safe WAV, video export, and bundle mounting" {
  let root = "\{macos_store_trim_trailing_slash(@Foundation.ns_temporary_directory())}/app-macos-rec-test-\{macos_store_now_ms()}"
  let wav_path = "\{root}/voice.wav"
  let drv = MacosRecorderDriver::new(headless=false)
  let host = @caps_recorder.RecorderHost::new(drv)
  let spec = @caps_recorder.AudioRecordingSpec::new(
    wav_path,
    wav_spec=@caps_recorder.WavSpec::new(
      sample_rate=16000,
      channels=1,
      bits_per_sample=16,
    ),
    flush_interval_ms=0,
  )
  assert_eq(host.start_audio_recording(spec), Ok(()))
  assert_true(drv.append_audio_pcm(Bytes::make(6400, b'\x02')))
  let summary = match host.stop_audio_recording() {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(summary.bytes_written, 6400L)
  assert_eq(summary.duration_ms, 200L)
  assert_eq(MacosRecorderDriver::recover_wav_file(wav_path), Ok(6400L))
  let sid = match
    host.begin_video_export({
      output_path: "\{root}/out.mp4",
      width: 2,
      height: 2,
      fps: 30,
      codec: @caps_recorder.VideoCodec::Hevc,
      bitrate_kbps: 4000,
      sample_rate: Some(48000),
      channels: Some(2),
    }) {
    Ok(id) => id
    Err(e) => fail(e)
  }
  assert_eq(
    host.write_video_rgba_frame(sid, Bytes::make(16, b'\xAA'), 0L),
    Ok(()),
  )
  assert_eq(
    host.write_video_pcm_chunk(sid, Bytes::make(256, b'\x00'), 33L),
    Ok(()),
  )
  let vs = match host.finish_video_export(sid) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(vs.frame_count, 1)
  assert_eq(vs.audio_chunk_count, 1)
  assert_eq(vs.duration_ms, 33L)
  ignore(
    @Foundation.NSFileManager::default_manager().remove_item_at_path(root) catch {
      _ => ()
    },
  )

  // Verify macos_cap_bundle mounts diagnostics, compliance, extensions, recorder, and launcher.
  let caps = MacosCapBridge::new()
  let bundle = macos_cap_bundle(caps, headless=true)
  assert_true(bundle.compliance_host().attest_device("bundle-nonce") is Ok(_))
  assert_eq(bundle.extensions_host().reload_widgets(None), Ok(()))
  assert_eq(
    bundle.recorder_host().audio_recording_state(),
    @caps_recorder.AudioRecordingState::Idle,
  )
  assert_true(bundle.diagnostics_host().last_exit_report() is None)
  ignore(bundle.launcher_host().is_supported())
}
