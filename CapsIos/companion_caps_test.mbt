///|
/// Unit tests for iOS WatchConnectivity (`IosCompanionDriver`), watch
/// complications & Wear OS tile rejection (`IosExtensionsDriver`), and iOS
/// form-factor / safe-area / ambient state (`IosDeviceDriver`).

///|
test "IosCompanionDriver returns honest unsupported status and errors on non-iOS host" {
  let drv = @caps.IosCompanionDriver::new(headless=false)
  let host = @caps_companion.CompanionHost::new(drv)
  assert_false(drv.is_wc_available())
  assert_false(drv.has_delegate())
  let st = host.status()
  assert_false(st.supported)
  assert_false(st.paired)
  assert_false(st.companion_app_installed)
  assert_false(st.reachable)
  assert_true(host.send_message("ping") is Err(_))
  assert_true(host.reply_to_message("m1", "pong") is Err(_))
  assert_true(host.queue_user_info("{\"k\":1}") is Err(_))
  assert_true(host.set_application_context("{\"mode\":\"run\"}") is Err(_))
  assert_eq(host.get_application_context(), "{}")
  assert_true(host.transfer_file("/tmp/demo.bin") is Err(_))
  assert_eq(host.drain_messages().length(), 0)
  assert_eq(host.drain_files().length(), 0)
  assert_eq(host.drain_user_info().length(), 0)
}

///|
test "IosCompanionDriver headless mode delegates cleanly to MemoryCompanionDriver" {
  let drv = @caps.IosCompanionDriver::new(headless=true)
  let host = @caps_companion.CompanionHost::new(drv)
  let st = host.status()
  assert_true(st.supported)
  assert_true(st.paired)
  assert_true(st.reachable)
  let msg_id = match host.send_message("hello watch", wants_reply=true) {
    Ok(id) => id
    Err(e) => fail("unexpected headless send_message error: \{e}")
  }
  assert_true(msg_id.length() > 0)
  assert_eq(host.set_application_context("{\"steps\":1234}"), Ok(()))
  assert_eq(host.get_application_context(), "{\"steps\":1234}")
  assert_eq(host.queue_user_info("{\"sync\":true}"), Ok(()))
  assert_eq(
    host.transfer_file("/tmp/log.txt", metadata_json="{\"a\":1}"),
    Ok(()),
  )
  drv
  .fallback()
  .inject_message(
    @caps_companion.CompanionMessage::new(
      "in_1",
      "from watch",
      wants_reply=true,
    ),
  )
  let inbox = host.drain_messages()
  assert_eq(inbox.length(), 1)
  assert_eq(inbox[0].text, "from watch")
  assert_eq(host.reply_to_message("in_1", "ack"), Ok(()))
}

///|
test "IosExtensionsDriver persists watch complications to App Group JSON and rejects Wear tiles" {
  let tmp_root = "\{@Foundation.ns_temporary_directory()}/app-ios-complications-test"
  let drv = @caps.IosExtensionsDriver::new(
    headless=false,
    storage_root_override=Some(tmp_root),
  )
  let host = @caps_extensions.ExtensionsHost::new(drv)
  assert_true(host.is_watch_extensions_supported())
  assert_true(host.is_watch_complications_supported())
  assert_false(host.is_wear_tiles_supported())
  let entry = @caps_extensions.WatchComplicationEntry::new(
    "heart_rate",
    @caps_extensions.WatchComplicationFamily::Circular,
    "Heart Rate",
    "72 bpm",
    short_text=Some("72"),
    progress=Some(0.72),
  )
  assert_eq(host.set_watch_complications([entry]), Ok(()))
  assert_eq(drv.watch_complications().length(), 1)
  assert_eq(drv.watch_complications()[0].id, "heart_rate")
  let json_path = "\{drv.container_root()}/app-watch-complications/complications.json"
  assert_true(
    @Foundation.NSFileManager::default_manager().file_exists_at_path(json_path),
  )
  assert_eq(host.clear_watch_complications(), Ok(()))
  assert_eq(drv.watch_complications().length(), 0)
  // Honest Wear OS tile rejection on iOS
  let tile = @caps_extensions.WearTileSpec::new("tile_1", "Daily Steps", "8420")
  match host.set_wear_tile(tile) {
    Err(msg) => assert_eq(msg, "Wear OS tiles unsupported on iOS")
    Ok(_) => fail("expected Wear OS tile to be rejected on iOS")
  }
}

///|
test "IosExtensionsDriver non-iOS host without storage override reports watch complications unsupported" {
  let drv = @caps.IosExtensionsDriver::new(headless=false)
  let host = @caps_extensions.ExtensionsHost::new(drv)
  if !@UIKit.is_uikit_available() {
    assert_false(host.is_watch_extensions_supported())
    assert_false(host.is_watch_complications_supported())
    assert_false(host.is_wear_tiles_supported())
    assert_true(host.set_watch_complications([]) is Err(_))
    assert_true(host.clear_watch_complications() is Err(_))
  }
  let tile = @caps_extensions.WearTileSpec::new("tile_x", "Steps", "500")
  assert_eq(host.set_wear_tile(tile), Err("Wear OS tiles unsupported on iOS"))
}

///|
test "IosDeviceDriver maps UIUserInterfaceIdiom and reports form_factor, safe_area_insets, ambient_state" {
  assert_eq(
    @caps.ios_idiom_to_form_factor(@UIKit.UIUserInterfaceIdiomPhone),
    @caps_device.DeviceFormFactor::Phone,
  )
  assert_eq(
    @caps.ios_idiom_to_form_factor(@UIKit.UIUserInterfaceIdiomPad),
    @caps_device.DeviceFormFactor::Tablet,
  )
  assert_eq(
    @caps.ios_idiom_to_form_factor(@UIKit.UIUserInterfaceIdiomTV),
    @caps_device.DeviceFormFactor::Tv,
  )
  assert_eq(
    @caps.ios_idiom_to_form_factor(@UIKit.UIUserInterfaceIdiomCarPlay),
    @caps_device.DeviceFormFactor::Car,
  )
  assert_eq(
    @caps.ios_idiom_to_form_factor(@UIKit.UIUserInterfaceIdiomMac),
    @caps_device.DeviceFormFactor::Desktop,
  )
  let drv = @caps.IosDeviceDriver::new(headless=false)
  let host = @caps_device.DeviceHost::new(drv)
  assert_eq(host.form_factor(), @caps_device.DeviceFormFactor::Phone)
  assert_eq(host.safe_area_insets(), @caps_device.SafeAreaInsets::zero())
  assert_eq(host.ambient_state(), @caps_device.AmbientDisplayState::inactive())
}

///|
test "ios_cap_bundle mounts IosCompanionDriver honestly without ungated Memory drivers" {
  let caps = @caps.IosCapBridge::new()
  let live_bundle = @caps.ios_cap_bundle(caps, headless=false)
  assert_false(live_bundle.companion_host().status().supported)
  assert_false(live_bundle.pty.is_supported())
  let headless_bundle = @caps.ios_cap_bundle(caps, headless=true)
  assert_true(headless_bundle.companion_host().status().supported)
  assert_true(headless_bundle.pty.is_supported())
}
