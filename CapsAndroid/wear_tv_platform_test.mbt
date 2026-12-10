///|
/// Unit tests for Android Wear OS & Android TV native JNI platform detection,
/// round watch 14.64% safe insets & 5.2% platter margin, rotary crown
/// normalization, TV remote D-Pad mapping, Wear OS WebView & Health Connect
/// honest gates, Wear OS complications/tiles gates, and `android_cap_bundle`
/// honest companion status.

///|
test "Wear OS round watch safe insets (450x450) and 5.2% platter margin" {
  let insets = @caps.compute_round_watch_safe_insets(450.0, 450.0)
  assert_true(insets.is_round_display)
  // Exact (1 - sqrt(0.5)) / 2 * 450 ~= 65.900974...
  assert_true(insets.left > 65.8 && insets.left < 66.0)
  assert_eq(insets.left, insets.right)
  assert_eq(insets.top, insets.bottom)
  assert_eq(insets.top, insets.left)
  // 5.2% platter margin of 450px = 23.4px
  let margin = @caps.wear_platter_margin_px(450.0)
  assert_true(margin > 23.39 && margin < 23.41)
  assert_eq(@caps.wear_platter_margin_px(0.0), 0.0)
  assert_eq(@caps.wear_platter_margin_px(-10.0), 0.0)
}

///|
test "Wear OS rotary crown SOURCE_ROTARY_ENCODER and AXIS_SCROLL normalization" {
  assert_eq(@caps.ANDROID_SOURCE_ROTARY_ENCODER, 0x00400000)
  assert_eq(@caps.ANDROID_AXIS_SCROLL, 26)
  // Clockwise scroll (negative AXIS_SCROLL) -> positive scroll delta
  let ev = match
    @caps.normalize_rotary_crown_event(
      @caps.ANDROID_SOURCE_ROTARY_ENCODER,
      @caps.ANDROID_AXIS_SCROLL,
      -1.5,
      scroll_factor=64.0,
      dt_ms=20L,
      timestamp_ms=1000L,
    ) {
    Some(e) => e
    None => fail("expected Some(RotaryCrownEvent)")
  }
  assert_eq(ev.delta, 96.0)
  assert_eq(ev.velocity, 4800.0)
  assert_eq(ev.timestamp_ms, 1000L)
  // Wrong source or wrong axis must return None
  assert_true(
    @caps.normalize_rotary_crown_event(0, @caps.ANDROID_AXIS_SCROLL, -1.0)
    is None,
  )
  assert_true(
    @caps.normalize_rotary_crown_event(
      @caps.ANDROID_SOURCE_ROTARY_ENCODER,
      9,
      -1.0,
    )
    is None,
  )
}

///|
test "Android TV D-Pad and remote keycode mapping" {
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_DPAD_UP),
    Some(@caps.AndroidTvRemoteAction::DpadUp),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_DPAD_DOWN),
    Some(@caps.AndroidTvRemoteAction::DpadDown),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_DPAD_LEFT),
    Some(@caps.AndroidTvRemoteAction::DpadLeft),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_DPAD_RIGHT),
    Some(@caps.AndroidTvRemoteAction::DpadRight),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_DPAD_CENTER),
    Some(@caps.AndroidTvRemoteAction::Select),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_BACK),
    Some(@caps.AndroidTvRemoteAction::Back),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_MEDIA_PLAY_PAUSE),
    Some(@caps.AndroidTvRemoteAction::PlayPause),
  )
  assert_eq(
    @caps.map_android_tv_keycode(@AndroidView.KeyEvent_KEYCODE_MENU),
    Some(@caps.AndroidTvRemoteAction::Menu),
  )
  assert_eq(@caps.map_android_tv_keycode(0), None)
}

///|
test "Wear OS Health Connect gate returns honest unsupported feedback" {
  @caps.with_android_platform_profile_override(
    Some(@caps.AndroidPlatformProfile::wear_os()),
    () => {
      let health = @caps.AndroidHealthDriver::new(headless=false)
      let host = @caps_health.HealthHost::new(health)
      assert_false(host.is_available())
      assert_eq(
        host.request_permissions(
          [@caps_health.HealthMetricKind::Steps],
          @caps_health.HealthPermissionMode::Read,
        ),
        Err("Health Connect is unavailable on Wear OS; use Health Services"),
      )
      assert_eq(
        host.query_samples(@caps_health.HealthMetricKind::Steps, 0L, 1000L),
        Err("Health Connect is unavailable on Wear OS; use Health Services"),
      )
      let sample = @caps_health.HealthSample::new(
        @caps_health.HealthMetricKind::Steps,
        100.0,
        0L,
        1000L,
      )
      assert_eq(
        host.write_sample(sample),
        Err("Health Connect is unavailable on Wear OS; use Health Services"),
      )
    },
  )
}

///|
test "AndroidDeviceDriver reports Wear OS, Android TV, Tablet, and Phone form factors and insets" {
  let drv = @caps.AndroidDeviceDriver::new(headless=false)
  let host = @caps_device.DeviceHost::new(drv)
  // Round Wear OS watch
  @caps.with_android_platform_profile_override(
    Some(
      @caps.AndroidPlatformProfile::wear_os(
        round=true,
        screen_width_px=450.0,
        screen_height_px=450.0,
      ),
    ),
    () => {
      assert_eq(host.form_factor(), @caps_device.DeviceFormFactor::Watch)
      let ins = host.safe_area_insets()
      assert_true(ins.is_round_display)
      assert_true(ins.left > 65.8 && ins.left < 66.0)
    },
  )
  // Android TV
  @caps.with_android_platform_profile_override(
    Some(
      @caps.AndroidPlatformProfile::android_tv(
        screen_width_px=1920.0,
        screen_height_px=1080.0,
      ),
    ),
    () => {
      assert_eq(host.form_factor(), @caps_device.DeviceFormFactor::Tv)
      let ins = host.safe_area_insets()
      assert_false(ins.is_round_display)
      assert_eq(ins.left, 96.0)
      assert_eq(ins.top, 54.0)
    },
  )
  // Tablet
  @caps.with_android_platform_profile_override(
    Some(@caps.AndroidPlatformProfile::tablet()),
    () => {
      assert_eq(host.form_factor(), @caps_device.DeviceFormFactor::Tablet)
      assert_eq(host.safe_area_insets(), @caps_device.SafeAreaInsets::zero())
    },
  )
  // Phone
  @caps.with_android_platform_profile_override(
    Some(@caps.AndroidPlatformProfile::phone()),
    () => {
      assert_eq(host.form_factor(), @caps_device.DeviceFormFactor::Phone)
      assert_eq(host.safe_area_insets(), @caps_device.SafeAreaInsets::zero())
    },
  )
  // Rotary crown & ambient mode listeners
  let crown_events : Array[@caps_device.RotaryCrownEvent] = []
  let cid = host.on_rotary_crown(fn(ev) { crown_events.push(ev) })
  drv.dispatch_rotary_crown(
    @caps_device.RotaryCrownEvent::new(32.0, velocity=500.0, timestamp_ms=42L),
  )
  assert_eq(crown_events.length(), 1)
  assert_eq(crown_events[0].delta, 32.0)
  host.off_rotary_crown(cid)
  let amb_events : Array[@caps_device.AmbientDisplayState] = []
  let aid = host.on_ambient_change(fn(st) { amb_events.push(st) })
  let amb = drv.set_ambient_mode(
    true,
    low_bit_ambient=true,
    burn_in_protection=true,
  )
  assert_true(amb.active)
  assert_true(amb.low_bit_ambient)
  assert_true(amb.burn_in_protection)
  assert_eq(host.ambient_state(), amb)
  assert_eq(amb_events.length(), 1)
  host.off_ambient_change(aid)
}

///|
test "AndroidExtensionsDriver Wear complications and tiles reject non-Wear and persist on Wear OS" {
  let drv = @caps.AndroidExtensionsDriver::new(headless=false)
  let host = @caps_extensions.ExtensionsHost::new(drv)
  let comp = @caps_extensions.WatchComplicationEntry::new(
    "steps_c",
    @caps_extensions.WatchComplicationFamily::Circular,
    "Steps",
    "4200",
    progress=Some(0.42),
  )
  let tile = @caps_extensions.WearTileSpec::new(
    "daily_tile",
    "Daily Activity",
    "4200 / 10000 steps",
    subtitle=Some("Today"),
  )
  // Non-Wear phone/TV must honestly reject complications and tiles
  @caps.with_android_platform_profile_override(
    Some(@caps.AndroidPlatformProfile::phone()),
    () => {
      assert_false(host.is_watch_extensions_supported())
      assert_false(host.is_watch_complications_supported())
      assert_false(host.is_wear_tiles_supported())
      assert_true(host.set_watch_complications([comp]) is Err(_))
      assert_true(host.clear_watch_complications() is Err(_))
      assert_true(host.set_wear_tile(tile) is Err(_))
    },
  )
  // Wear OS persists complications and tiles
  @caps.with_android_platform_profile_override(
    Some(@caps.AndroidPlatformProfile::wear_os()),
    () => {
      assert_true(host.is_watch_extensions_supported())
      assert_true(host.is_watch_complications_supported())
      assert_true(host.is_wear_tiles_supported())
      assert_eq(host.set_watch_complications([comp]), Ok(()))
      assert_eq(drv.watch_complications().length(), 1)
      assert_eq(host.set_wear_tile(tile), Ok(()))
      assert_eq(drv.wear_tile("daily_tile"), Some(tile))
      assert_eq(host.clear_watch_complications(), Ok(()))
      assert_eq(drv.watch_complications().length(), 0)
    },
  )
}

///|
test "android_cap_bundle mounts honest UnsupportedCompanionDriver and gated PTY" {
  let caps = @caps.AndroidCapBridge::new()
  let live_bundle = @caps.android_cap_bundle(caps, headless=false)
  let st = live_bundle.companion_host().status()
  assert_false(st.supported)
  assert_false(st.paired)
  assert_false(st.companion_app_installed)
  assert_false(st.reachable)
  assert_true(live_bundle.companion_host().send_message("ping") is Err(_))
  assert_false(live_bundle.pty.is_supported())
  let headless_bundle = @caps.android_cap_bundle(caps, headless=true)
  assert_false(headless_bundle.companion_host().status().supported)
  assert_true(headless_bundle.pty.is_supported())
}
