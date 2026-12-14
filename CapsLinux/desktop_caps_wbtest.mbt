///|
fn has_dbus_session() -> Bool {
  @GLib.getenv("DBUS_SESSION_BUS_ADDRESS") is Some(_)
}

///|
test "LinuxWindowManager displays and secondary GtkWindow lifecycle (Xvfb live when present)" {
  let wm = LinuxWindowManager::new(
    fallback_width=1280.0,
    fallback_height=720.0,
    fallback_scale=1.5,
  )
  let disps = @caps_window.WindowManagerDriver::list_displays(wm)
  assert_true(disps.length() >= 1)

  if !(@Gdk.Display::get_default() is None) {
    let spec = @caps_window.SecondaryWindowSpec::new(
      "lin-sec",
      title="Linux Tool",
      width=420.0,
      height=300.0,
    )
    assert_eq(
      @caps_window.WindowManagerDriver::open_window(wm, spec),
      Ok("lin-sec"),
    )
    assert_eq(@caps_window.WindowManagerDriver::list_windows(wm), ["lin-sec"])
    assert_true(
      @caps_window.WindowManagerDriver::set_window_bounds(
        wm, "lin-sec", 20.0, 30.0, 500.0, 360.0,
      ),
    )
    assert_true(
      @caps_window.WindowManagerDriver::set_window_title(
        wm, "lin-sec", "Linux Tool 2",
      ),
    )
    @caps_window.WindowManagerDriver::close_all_secondary(wm)
    assert_eq(@caps_window.WindowManagerDriver::list_windows(wm).length(), 0)
  }
}

///|
test "LinuxTrayDriver D-Bus StatusNotifierItem export/menu/unregister + LinuxHotkeyDriver Portal trigger" {
  let (sni_items, id_map) = to_linux_sni_menu_items([
    @caps_tray.TrayMenuItem::normal("open", "Open"),
    @caps_tray.TrayMenuItem::separator(),
    @caps_tray.TrayMenuItem::checkbox("sync", "Sync", checked=true),
  ])
  assert_eq(sni_items.length(), 3)
  assert_eq(id_map.get(1), Some("open"))
  assert_eq(id_map.get(3), Some("sync"))

  if has_dbus_session() {
    let tdrv = LinuxTrayDriver::new()
    let thost = @caps_tray.TrayHost::new(tdrv)
    assert_eq(thost.is_supported(), true)
    assert_eq(
      thost.create("lin-tray", title="App", tooltip="Linux SNI"),
      Ok(()),
    )
    assert_true(!(tdrv.object_path_for("lin-tray") is None))
    let rgba = Bytes::makei(4 * 4 * 4, fn(i) {
      if i % 4 == 3 {
        b'\xff'
      } else {
        b'\x44'
      }
    })
    assert_eq(thost.set_icon_rgba8("lin-tray", 4, 4, rgba), Ok(()))
    assert_eq(
      thost.set_menu("lin-tray", [
        @caps_tray.TrayMenuItem::checkbox("sync", "Sync", checked=false),
      ]),
      Ok(()),
    )
    thost.destroy_all()
    assert_eq(tdrv.object_path_for("lin-tray"), None)
  }

  let hdrv = LinuxHotkeyDriver::new()
  let hhost = @caps_hotkeys.HotkeyHost::new(hdrv)
  assert_eq(
    hhost.register("lin-hk", "CmdOrCtrl+Shift+K"),
    Ok("CmdOrCtrl+Shift+K"),
  )
  assert_eq(hdrv.trigger_for("lin-hk"), Some("<Control><Shift>k"))
  hhost.unregister_all()
  assert_eq(hdrv.trigger_for("lin-hk"), None)
}

///|
test "Slice AE Linux /dev/urandom CryptoDriver, GtkFileDialog & libnotify" {
  let crypto_drv = LinuxCryptoDriver::new()
  let sess = @caps_crypto.CryptoSession::new(crypto_drv)
  let b1 = sess.get_random_values(32)
  let b2 = sess.get_random_values(32)
  assert_eq(b1.length(), 32)
  assert_true(b1 != b2)
  assert_eq(sess.random_uuid().length(), 36)

  let dlg = @caps_desktop_io.DialogHost::new(
    LinuxDialogDriver::new(headless=true),
  )
  assert_eq(
    dlg.open_file({
      title: "Open",
      default_path: None,
      button_label: None,
      filters: [],
      multi_select: false,
      can_choose_directories: false,
      can_choose_files: true,
    }),
    None,
  )

  if has_dbus_session() {
    let notif = @caps_desktop_io.NotificationHost::new(
      LinuxNotificationDriver::new(app_name="app-linux-test"),
    )
    notif.show({
      id: "lin-n1",
      title: "App Linux",
      body: "libnotify ready",
      subtitle: None,
      silent: true,
      actions: [],
    })
    assert_eq(notif.active_count(), 1)
    notif.close_all()
    assert_eq(notif.active_count(), 0)
  }
}

///|
test "Slice AM Linux Gdk RGBA stride packing, clipboard guards, and io_consume" {
  // 2x2 tight RGBA
  let tight = Bytes::makei(16, fn(i) { (i + 1).to_byte() })
  assert_eq(linux_tight_rgba_from_stride(2, 2, tight, 8), Some(tight))

  // 2x2 with stride=12 (4 padding bytes per row)
  let padded = Bytes::from_array([
    b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08', b'\xff',
    b'\xff', b'\xff', b'\xff', b'\x09', b'\x0a', b'\x0b', b'\x0c', b'\x0d', b'\x0e',
    b'\x0f', b'\x10', b'\xee', b'\xee', b'\xee', b'\xee',
  ])
  assert_eq(linux_tight_rgba_from_stride(2, 2, padded, 12), Some(tight))
  assert_eq(linux_tight_rgba_from_stride(0, 2, padded, 12), None)
  assert_eq(linux_tight_rgba_from_stride(2, 2, tight, 4), None)

  let caps = LinuxCapBridge::new(headless=true)
  assert_false(caps.clipboard_has_image())
  assert_eq(caps.clipboard_read_rgba(), None)
  assert_false(caps.clipboard_write_rgba(2, 2, tight))
  assert_eq(caps.io_poll(), None)
  caps.io_consume(1)
  assert_eq(caps.io_bytes(1), None)
}

///|
test "Wave 3 Linux sensors, eyedropper, and updater bundle wiring" {
  let caps = LinuxCapBridge::new(headless=true)
  let bundle = linux_cap_bundle(caps, headless=true)
  let sh = bundle.sensor_host()
  assert_true(sh.is_supported(@caps_sensors.Gyroscope))
  sh.start(@caps_sensors.Gyroscope) catch {
    err => fail("\{err}")
  }
  assert_eq(sh.stop_all(), 1)
  assert_false(bundle.eyedropper_host().is_supported())
  assert_false(bundle.updater_host().is_supported())
  assert_eq(bundle.updater_host().platform(), @caps_updater.Linux)
}

///|
test "LinuxWindowManager WindowV2 input region over Cairo.Region (Xvfb live when present)" {
  let r0 = @Cairo.Region::create()
  assert_true(r0.is_empty())
  r0.union_rectangle(@Cairo.RectangleInt::new(x=10, y=20, width=30, height=40))
  assert_false(r0.is_empty())
  assert_eq(r0.num_rectangles(), 1)
  assert_true(r0.contains_point(15, 25))
  assert_false(r0.contains_point(5, 5))

  let wm = LinuxWindowManager::new()
  if @Gtk.init_check() && !(@Gdk.Display::get_default() is None) {
    let spec = @caps_window.WindowSpecV2::new(
      "lin-v2-region",
      kind=Overlay,
      title="Linux Overlay",
      width=320.0,
      height=240.0,
      visible=true,
      transparent=true,
      pointer_events=Painted,
    )
    assert_eq(
      @caps_window.WindowV2Driver::open_window_v2(wm, spec),
      Ok("lin-v2-region"),
    )
    assert_true(
      @caps_window.WindowV2Driver::update_painted_rects(wm, "lin-v2-region", [
        { x: 10.0, y: 12.0, width: 100.0, height: 60.0, },
        { x: 0.0, y: 0.0, width: 0.0, height: 50.0, },
        { x: 5.0, y: 5.0, width: -20.0, height: 30.0, },
        { x: 5.0, y: 5.0, width: 20.0, height: -10.0, },
      ]),
    )
    assert_true(
      @caps_window.WindowV2Driver::set_window_pointer_events(
        wm,
        "lin-v2-region",
        None,
      ),
    )
    assert_true(
      @caps_window.WindowV2Driver::set_window_pointer_events(
        wm,
        "lin-v2-region",
        Auto,
      ),
    )
    let hidden_spec = @caps_window.WindowSpecV2::new(
      "lin-v2-hidden",
      width=200.0,
      height=150.0,
      visible=false,
      pointer_events=None,
    )
    assert_eq(
      @caps_window.WindowV2Driver::open_window_v2(wm, hidden_spec),
      Ok("lin-v2-hidden"),
    )
    @caps_window.WindowManagerDriver::close_all_secondary(wm)
  }
}

///|
test "linux_fs_read_at clamps allocation against stat size when max is Int32::MAX" {
  let path = "/tmp/caps-linux-read-at-test.bin"
  assert_eq(linux_fs_write_all(path, b"hello-linux"), Ok(()))
  defer ignore(linux_fs_remove(path))
  assert_eq(linux_fs_read_at(path, 0L, 2147483647), Ok((b"hello-linux", 11L)))
  assert_eq(linux_fs_read_at(path, 6L, 2147483647), Ok((b"linux", 11L)))
  assert_eq(linux_fs_read_at(path, 11L, 2147483647), Ok((b"", 11L)))
  assert_eq(linux_fs_read_at(path, 0L, 0), Ok((b"", 11L)))
  assert_eq(linux_fs_read_at("/tmp", 0L, 64), Err("is a directory"))
  assert_true(
    linux_fs_read_at("/tmp/nonexistent-caps-linux-file", 0L, 64) is Err(_),
  )
}
