///|
/// Host-safe unit tests for Android ecosystem drivers (extracted from `recorder.mbt`).

///|
test "@caps.AndroidBillingDriver Wallet Pay (headless + non-Android unavailable + handler)" {
  let headless_drv = @caps.AndroidBillingDriver::new(headless=true)
  headless_drv.set_wallet_pay_networks([
    @caps_iap.WalletNetwork::Visa,
    @caps_iap.WalletNetwork::MasterCard,
  ])
  let headless_host = @caps_iap.IapHost::new(headless_drv)
  assert_true(headless_host.can_use_wallet_pay([@caps_iap.WalletNetwork::Visa]))
  let req : @caps_iap.WalletPayRequest = {
    merchant_id: "merchant.example.android",
    country_code: "US",
    currency_code: "USD",
    supported_networks: [@caps_iap.WalletNetwork::Visa],
    line_items: [{ label: "Pro Plan", amount_minor: 999L, is_pending: false, }],
    required_billing_contact: false,
    required_shipping_contact: false,
  }
  let res = headless_host.present_wallet_pay(req)
  assert_true(res is @caps_iap.WalletPayResult::Authorized(..))
  assert_eq(headless_drv.wallet_pay_request_count(), 1)

  @caps.set_android_wallet_pay_handler(None)
  let live_drv = @caps.AndroidBillingDriver::new(headless=false)
  let live_host = @caps_iap.IapHost::new(live_drv)
  assert_false(live_host.can_use_wallet_pay([@caps_iap.WalletNetwork::Visa]))
  let unavail = live_host.present_wallet_pay(req)
  assert_true(unavail is @caps_iap.WalletPayResult::Unavailable(_))

  let bad_req : @caps_iap.WalletPayRequest = { ..req, merchant_id: "", }
  assert_true(
    live_host.present_wallet_pay(bad_req)
    is @caps_iap.WalletPayResult::Failed(_),
  )

  @caps.set_android_wallet_pay_handler(
    Some(fn(r) {
      @caps_iap.WalletPayResult::Authorized(
        token_json="{\"merchant\":\"\{r.merchant_id}\"}",
        network="visa",
        transaction_id="gpay_tx_1",
      )
    }),
  )
  defer @caps.set_android_wallet_pay_handler(None)
  assert_true(live_host.can_use_wallet_pay([@caps_iap.WalletNetwork::Visa]))
  assert_eq(
    live_host.present_wallet_pay(req),
    @caps_iap.WalletPayResult::Authorized(
      token_json="{\"merchant\":\"merchant.example.android\"}",
      network="visa",
      transaction_id="gpay_tx_1",
    ),
  )
}

///|
test "@caps.AndroidDiagnosticsDriver exit reason mapping and fallback lifecycle" {
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_ANR,
    ),
    @caps_diagnostics.ExitReasonKind::Anr,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_LOW_MEMORY,
    ),
    @caps_diagnostics.ExitReasonKind::LowMemory,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_CRASH_NATIVE,
    ),
    @caps_diagnostics.ExitReasonKind::NativeCrash,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_CRASH,
    ),
    @caps_diagnostics.ExitReasonKind::JavaCrash,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_EXCESSIVE_RESOURCE_USAGE,
    ),
    @caps_diagnostics.ExitReasonKind::ExcessiveResourceUsage,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_USER_REQUESTED,
    ),
    @caps_diagnostics.ExitReasonKind::UserRequested,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_EXIT_SELF,
    ),
    @caps_diagnostics.ExitReasonKind::Normal,
  )
  assert_eq(
    @caps.android_exit_reason_to_kind(
      @AndroidApp.ApplicationExitInfo_REASON_PACKAGE_UPDATED,
    ),
    @caps_diagnostics.ExitReasonKind::SystemUpdate,
  )

  let drv = @caps.AndroidDiagnosticsDriver::new(headless=true)
  let host = @caps_diagnostics.DiagnosticsHost::new(drv)
  assert_true(host.last_exit_report() is None)
  let report = @caps_diagnostics.ProcessExitReport::new(
    kind=@caps_diagnostics.ExitReasonKind::Anr,
    timestamp_ms=1700001000000L,
    process_name="app.example.demo",
    importance=100,
    pss_kb=42000L,
    rss_kb=64000L,
    description="Input dispatching timed out",
    trace_excerpt=Some("main tid=1 Blocked"),
  )
  drv.record_exit_report(report)
  assert_eq(host.last_exit_report(), Some(report))
  assert_eq(host.recent_exit_reports(limit=5).length(), 1)
  drv.record_hang_report(
    @caps_diagnostics.HangReport::new(
      duration_ms=450L,
      thread_name="main",
      stack_summary="View.onDraw",
      timestamp_ms=1700001000500L,
    ),
  )
  assert_eq(host.recent_hang_reports(limit=5).length(), 1)
  host.clear_reports()
  assert_true(host.last_exit_report() is None)
  assert_eq(host.recent_hang_reports(limit=5).length(), 0)
}

///|
test "@caps.AndroidComplianceDriver Play Integrity hook, NotApplicable ATT, and Age Signal" {
  let drv = @caps.AndroidComplianceDriver::new(headless=true)
  let host = @caps_compliance.ComplianceHost::new(drv)
  assert_eq(
    host.tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    host.request_tracking_auth(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    host.request_age_signal(),
    Ok(@caps_compliance.AgeSignalBracket::Unknown),
  )
  drv.set_age_signal(@caps_compliance.AgeSignalBracket::Adult18Plus)
  assert_eq(
    host.request_age_signal(),
    Ok(@caps_compliance.AgeSignalBracket::Adult18Plus),
  )
  match host.attest_device("nonce-abc-123") {
    Ok(tok) => {
      assert_eq(tok.provider, "play-integrity")
      assert_eq(tok.nonce, "nonce-abc-123")
    }
    Err(e) => fail("unexpected attestation error: \{e}")
  }

  let live = @caps.AndroidComplianceDriver::new(headless=false)
  let live_host = @caps_compliance.ComplianceHost::new(live)
  assert_eq(
    live_host.tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_true(live_host.attest_device("nonce-xyz") is Err(_))
  live.set_integrity_provider(
    Some(fn(n) {
      Ok({
        provider: "play-integrity",
        key_id: "cloud-proj-42",
        token_b64: "eyJhbGciOiJSUzI1NiJ9",
        nonce: n,
        issued_at_ms: 1700002000000L,
      })
    }),
  )
  match live_host.attest_device("nonce-xyz") {
    Ok(tok) => {
      assert_eq(tok.key_id, "cloud-proj-42")
      assert_eq(tok.nonce, "nonce-xyz")
    }
    Err(e) => fail("expected hooked integrity token, got: \{e}")
  }
}

///|
test "@caps.AndroidExtensionsDriver AppWidget JSON store, shortcuts, and traversal-guarded asset packs" {
  let drv = @caps.AndroidExtensionsDriver::new(headless=true)
  let host = @caps_extensions.ExtensionsHost::new(drv)

  assert_true(
    host.update_widget_timeline(
      "status_widget",
      @caps_extensions.WidgetFamily::Medium,
      [{ timestamp_ms: 1700000000000L, payload_json: "{\"count\":3}", }],
    )
    is Ok(_),
  )
  match
    drv.widget_timeline_json(
      "status_widget",
      @caps_extensions.WidgetFamily::Medium,
    ) {
    Some(raw_json) => {
      assert_true(raw_json.contains("\"status_widget\""))
      assert_true(raw_json.contains("\"medium\""))
    }
    None => fail("expected stored AppWidget JSON payload")
  }
  assert_true(host.reload_widgets(Some("status_widget")) is Ok(_))
  assert_eq(drv.widget_reload_count(), 1)

  let mut invoked = ""
  host.on_shortcut(fn(item) { invoked = item.id })
  assert_true(
    host.set_shortcuts([
      {
        id: "new_note",
        title: "New Note",
        subtitle: Some("Create a note"),
        icon_name: Some("ic_note_add"),
        user_info_json: "{\"route\":\"/new\"}",
      },
    ])
    is Ok(_),
  )
  assert_eq(drv.shortcuts().length(), 1)
  assert_true(drv.simulate_shortcut("new_note"))
  assert_eq(invoked, "new_note")

  let files : Map[String, Bytes] = Map([])
  files.set("levels/level1.bin", b"LEVEL1")
  drv.register_asset_pack(
    "pack_core",
    "/data/user/0/app.example/assetpacks/pack_core",
    files,
    initially_installed=false,
  )
  assert_eq(
    host.asset_pack_state("pack_core"),
    @caps_extensions.AssetPackState::NotInstalled,
  )
  assert_true(host.request_asset_pack("pack_core") is Ok(_))
  assert_eq(
    host.read_asset_pack_file("pack_core", "levels/level1.bin"),
    Ok(b"LEVEL1"),
  )
  assert_true(host.read_asset_pack_file("pack_core", "../secret.txt") is Err(_))
  assert_true(host.read_asset_pack_file("pack_core", "/etc/passwd") is Err(_))
  assert_true(
    host.read_asset_pack_file("pack_core", "levels\\..\\secret.txt") is Err(_),
  )
  assert_true(
    host.read_asset_pack_file("../escape", "levels/level1.bin") is Err(_),
  )
}

///|
test "@caps.AndroidRecorderDriver crash-safe WAV header writer/repairer and video export session" {
  let drv = @caps.AndroidRecorderDriver::new(
    headless=true,
    clock_ms=1700003000000L,
  )
  let host = @caps_recorder.RecorderHost::new(drv)

  let spec = @caps_recorder.AudioRecordingSpec::new(
    "/tmp/android_voice.wav",
    wav_spec=@caps_recorder.WavSpec::new(
      sample_rate=16000,
      channels=1,
      bits_per_sample=16,
    ),
  )
  assert_true(host.start_audio_recording(spec) is Ok(_))
  let pcm = Bytes::make(3200, b'\x01')
  assert_true(drv.append_audio_pcm(pcm))
  match drv.in_flight_wav_bytes() {
    Some(in_flight) => {
      assert_eq(in_flight.length(), 44 + 3200)
      let repaired = @caps.android_repair_wav_bytes(in_flight)
      assert_eq(repaired.length(), 44 + 3200)
      assert_eq(repaired[4], b'\xA4')
      assert_eq(repaired[5], b'\x0C')
    }
    None => fail("expected in-flight WAV bytes")
  }
  match host.stop_audio_recording() {
    Ok(summary) => {
      assert_eq(summary.output_path, "/tmp/android_voice.wav")
      assert_eq(summary.bytes_written, 3200L)
      assert_eq(summary.duration_ms, 100L)
    }
    Err(e) => fail("stop_audio_recording failed: \{e}")
  }

  let vspec : @caps_recorder.VideoExportSpec = {
    output_path: "/tmp/android_export.mp4",
    width: 4,
    height: 4,
    fps: 30,
    codec: @caps_recorder.VideoCodec::H264,
    bitrate_kbps: 2000,
    sample_rate: Some(48000),
    channels: Some(2),
  }
  let sid = match host.begin_video_export(vspec) {
    Ok(id) => id
    Err(e) => fail("begin_video_export failed: \{e}")
  }
  let frame = Bytes::make(4 * 4 * 4, b'\xFF')
  assert_true(host.write_video_rgba_frame(sid, frame, 0L) is Ok(_))
  assert_true(host.write_video_rgba_frame(sid, frame, 33L) is Ok(_))
  assert_true(
    host.write_video_pcm_chunk(sid, Bytes::make(1920, b'\x00'), 33L) is Ok(_),
  )
  match host.finish_video_export(sid) {
    Ok(summary) => {
      assert_eq(summary.frame_count, 2)
      assert_eq(summary.audio_chunk_count, 1)
      assert_eq(summary.total_video_bytes, 128L)
      assert_eq(summary.total_audio_bytes, 1920L)
    }
    Err(e) => fail("finish_video_export failed: \{e}")
  }
}

///|
test "@caps.android_cap_bundle mounts diagnostics, compliance, extensions, and recorder" {
  let caps = @caps.AndroidCapBridge::new(app_id="app.example.w3b")
  let bundle = @caps.android_cap_bundle(caps, headless=true)
  assert_true(bundle.diagnostics_host().last_exit_report() is None)
  assert_eq(
    bundle.compliance_host().tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_true(
    bundle
    .extensions_host()
    .update_widget_timeline("w", @caps_extensions.WidgetFamily::Small, [])
    is Ok(_),
  )
  assert_eq(
    bundle.recorder_host().audio_recording_state(),
    @caps_recorder.AudioRecordingState::Idle,
  )
  assert_true(
    bundle.iap_host().can_use_wallet_pay([@caps_iap.WalletNetwork::Visa]),
  )
}
