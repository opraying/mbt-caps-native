///|
/// Wave D unit tests for Android S2 drivers (`AndroidSpeechDriver`,
/// `AndroidVisionDriver`, `AndroidBleDriver`, `AndroidCameraDriver`,
/// `AndroidRecorderDriver`, `AndroidSingleInstanceDriver`,
/// `AndroidUnsupportedLoginItemDriver`) in both `headless=true` and
/// off-Android `headless=false` modes.

///|
test "Wave D Android Speech, Vision, BLE, Camera, Recorder, and AppLinks headless + off-Android honesty" {
  // Speech
  let sp_head = @caps.AndroidSpeechDriver::new(headless=true)
  let sp_host = @caps_speech.SpeechHost::new(sp_head)
  assert_true(sp_host.is_stt_available())
  assert_true(sp_host.is_tts_available())
  assert_eq(
    sp_host.speak(@caps_speech.TtsSpeakSpec::new("hello android")),
    Ok(()),
  )
  let sp_live = @caps.AndroidSpeechDriver::new(headless=false)
  let sp_live_host = @caps_speech.SpeechHost::new(sp_live)
  assert_false(sp_live_host.is_stt_available())
  assert_false(sp_live_host.is_tts_available())
  assert_eq(sp_live_host.voices().length(), 0)
  assert_true(
    sp_live_host.speak(@caps_speech.TtsSpeakSpec::new("hi")) is Err(_),
  )
  assert_true(
    sp_live_host.start_stt(@caps_speech.SttOptions::new(), fn(_t) { () })
    is Err(_),
  )

  // Vision
  let vis_head = @caps.AndroidVisionDriver::new(headless=true)
  assert_true(@caps_vision.VisionDriver::is_supported(vis_head))
  let vis_live = @caps.AndroidVisionDriver::new(headless=false)
  assert_false(@caps_vision.VisionDriver::is_supported(vis_live))
  assert_true(
    @caps_vision.VisionDriver::analyze_image(
      vis_live, b"\xFF\xD8", "image/jpeg",
    )
    is Err(_),
  )
  assert_true(
    @caps_vision.VisionDriver::scan_barcodes(vis_live, b"\xFF\xD8", [
      @caps_vision.BarcodeSymbology::Qr,
    ])
    is Err(_),
  )

  // BLE GATT
  let ble_head = @caps.AndroidBleDriver::new(headless=true)
  assert_true(@caps_bluetooth.BleDriver::is_powered_on(ble_head))
  let ble_live = @caps.AndroidBleDriver::new(headless=false)
  assert_false(@caps_bluetooth.BleDriver::is_powered_on(ble_live))
  assert_false(
    @caps_bluetooth.BleDriver::start_scan(ble_live, [], fn(_p) { () }),
  )
  let mut ble_err = false
  @caps_bluetooth.BleDriver::connect(ble_live, "AA:BB:CC:DD:EE:FF", fn(r) {
    if r is Err(_) {
      ble_err = true
    }
  })
  assert_true(ble_err)

  // Camera
  let cam_head = @caps.AndroidCameraDriver::new(headless=true)
  assert_true(@caps_camera.CameraDriver::is_supported(cam_head))
  let cam_live = @caps.AndroidCameraDriver::new(headless=false)
  assert_false(@caps_camera.CameraDriver::is_supported(cam_live))
  assert_true(
    @caps_camera.CameraDriver::create_preview(
      cam_live,
      1,
      @caps_camera.CameraConfig::default(),
    )
    is Err(_),
  )

  // Recorder (off-Android live honesty)
  let rec_live = @caps.AndroidRecorderDriver::new(headless=false)
  assert_true(
    @caps_recorder.RecorderDriver::start_audio_recording(
      rec_live,
      @caps_recorder.AudioRecordingSpec::new("/tmp/a.wav"),
    )
    is Err(_),
  )
  assert_true(
    @caps_recorder.RecorderDriver::begin_video_export(rec_live, {
      output_path: "/tmp/a.mp4",
      width: 16,
      height: 16,
      fps: 30,
      codec: @caps_recorder.VideoCodec::H264,
      bitrate_kbps: 1000,
      sample_rate: None,
      channels: None,
    })
    is Err(_),
  )

  // SingleInstance + LoginItem
  let si = @caps.AndroidSingleInstanceDriver::new(headless=false)
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(si, "app.example.a"),
  )
  assert_false(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(si, "app.example.a"),
  )
  assert_true(
    @caps_app_links.SingleInstanceDriver::send_to_primary(si, "app.example.a", {
      args: [],
      cwd: "/",
      activation_token: None,
    })
    is Err(_),
  )
  @caps_app_links.SingleInstanceDriver::release_lock(si, "app.example.a")
  assert_true(
    @caps_app_links.SingleInstanceDriver::try_acquire_lock(si, "app.example.a"),
  )
  let li = @caps.AndroidUnsupportedLoginItemDriver::new(headless=false)
  assert_false(@caps_app_links.LoginItemDriver::is_enabled(li, "app.example.a"))
  assert_true(
    @caps_app_links.LoginItemDriver::set_enabled(li, "app.example.a", true)
    is Err(_),
  )
}
