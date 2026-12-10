///|
/// Wave D unit tests for Web heavy media-streaming & remaining B2 drivers
/// (`webrtc`, `camera`, `recorder`, `imageedit`, `vision`, `push`, `sensors`).

///|
test "Wave D web_cap_bundle mounts all 7 B2 drivers and fails honestly off-browser" {
  let core = @caps_bundle.CoreCapHooks::memory(platform="web")
  let live = @caps.web_cap_bundle(core~, headless=false)
  let headless = @caps.web_cap_bundle(core~, headless=true)

  // WebRTC: honest unavailable in Node/Bun without RTCPeerConnection
  assert_eq(live.webrtc_host().is_available(), false)
  assert_true(
    live.webrtc_host().create_peer(@caps_webrtc.RtcPeerSpec::new("peer-1"))
    is Err(_),
  )
  assert_eq(headless.webrtc_host().is_available(), false)

  // Camera: honest unavailable without navigator.mediaDevices
  assert_eq(live.camera_host().is_supported(), false)
  assert_true(
    live.camera_host().open_preview(1, cfg=@caps_camera.CameraConfig::default())
    is Err(_),
  )
  assert_eq(headless.camera_host().is_supported(), false)

  // Recorder: honest failure without MediaRecorder / MediaStream
  assert_true(
    live
    .recorder_host()
    .start_audio_recording(
      @caps_recorder.AudioRecordingSpec::new("/tmp/web_rec.wav"),
    )
    is Err(_),
  )
  let vspec : @caps_recorder.VideoExportSpec = {
    output_path: "/tmp/web_rec.webm",
    width: 16,
    height: 16,
    fps: 30,
    codec: @caps_recorder.VideoCodec::Vp9,
    bitrate_kbps: 1000,
    sample_rate: None,
    channels: None,
  }
  assert_true(live.recorder_host().begin_video_export(vspec) is Err(_))
  assert_true(headless.recorder_host().begin_video_export(vspec) is Err(_))

  // Vision: honest unavailable without BarcodeDetector
  assert_eq(live.vision_host().is_supported(), false)
  assert_true(
    live.vision_host().analyze_image(b"\x89PNG", mime_type="image/png")
    is Err(_),
  )
  assert_true(
    live
    .vision_host()
    .scan_barcodes(b"\x89PNG", symbologies=[@caps_vision.BarcodeSymbology::Qr])
    is Err(_),
  )
  assert_eq(headless.vision_host().is_supported(), false)

  // Push: honest error without PushManager / ServiceWorker
  let mut live_push_err = false
  live
  .push_host()
  .request_token(fn(res) { if res is Err(_) { live_push_err = true } })
  assert_true(live_push_err)
  let mut head_push_err = false
  headless
  .push_host()
  .request_token(fn(res) { if res is Err(_) { head_push_err = true } })
  assert_true(head_push_err)

  // Sensors: honest unsupported without Generic Sensor / DeviceMotion
  assert_false(
    live.sensor_host().availability(@caps_sensors.SensorKind::Accelerometer).supported,
  )
  let mut live_sens_err = false
  live.sensor_host().start(@caps_sensors.SensorKind::Accelerometer) catch {
    _ => live_sens_err = true
  }
  assert_true(live_sens_err)
  assert_false(
    headless.sensor_host().availability(@caps_sensors.SensorKind::Gyroscope).supported,
  )
}

///|
test "Wave D WebImageEditDriver pure PNG round-trip in headless and honest errors off-browser" {
  let store = @caps.WebIndexedDbStore::new("app-wave-d-img-test")
  let img = match
    @caps_imageedit.RgbaImage::solid(4, 4, b'\x80', b'\x40', b'\x20', b'\xFF') {
    Ok(i) => i
    Err(e) => fail("solid image failed: \{e}")
  }
  let png = @caps_imageedit.encode_rgba_png(img)
  ignore(store.put_bytes("/img/src.png", png))

  // Non-headless without browser IndexedDB must fail honestly (no silent RAM fallback)
  let live_drv = @caps.WebImageEditDriver::new(store~, headless=false)
  let live_host = @caps_imageedit.ImageEditHost::new_dyn(live_drv)
  assert_true(
    live_host.edit_image_file(
      "/img/src.png",
      "/img/out.png",
      [@caps_imageedit.ImageEditOp::Crop(0, 0, 2, 2)],
      @caps_imageedit.ImageOutputFormat::Png,
    )
    is Err(_),
  )

  // Headless mode exercises pure-MoonBit PNG crop + flip round-trip via WebIndexedDbStore
  let head_drv = @caps.WebImageEditDriver::new(store~, headless=true)
  let head_host = @caps_imageedit.ImageEditHost::new_dyn(head_drv)
  match
    head_host.edit_image_file(
      "/img/src.png",
      "/img/out.png",
      [
        @caps_imageedit.ImageEditOp::Crop(0, 0, 2, 2),
        @caps_imageedit.ImageEditOp::Flip(true, false),
      ],
      @caps_imageedit.ImageOutputFormat::Png,
    ) {
    Ok((w, h)) => {
      assert_eq(w, 2)
      assert_eq(h, 2)
    }
    Err(e) => fail("unexpected PNG transform error: \{e}")
  }

  // JPEG requires browser <canvas>; must fail honestly in Node/Bun even in headless
  assert_true(
    head_host.edit_image_file(
      "/img/src.png",
      "/img/out.jpg",
      [],
      @caps_imageedit.ImageOutputFormat::Jpeg(90),
    )
    is Err(_),
  )
}
