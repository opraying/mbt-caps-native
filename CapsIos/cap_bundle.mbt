///|
/// Unified iOS `NativeCapBundle` factory wiring UIKit / Security / AudioToolbox /
/// UserNotifications / WKWebView / AVFoundation / Sqlite3 drivers.

///|
pub impl @caps_bundle.KvStorageDriver for IosCapBridge with fn kv_get(self, k) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for IosCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.KvStorageDriver for IosCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for IosCapBridge with fn kv_clear(self) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.KvStorageDriver for IosCapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.SecretStoreDriver for IosCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.SecretStoreDriver for IosCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.SecretStoreDriver for IosCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn net_start(self, m, b) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn net_cancel(self, h) {
  self.net_cancel(h)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn net_last_error(self) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn has_pending_io(self) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_consume(self, r) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.NetIoDriver for IosCapBridge with fn io_bytes(self, x) {
  self.io_bytes(x)
}

///|
fn ios_fs_disk_ops() -> @caps_fs.FsDiskOps {
  {
    ensure_dir: fs_ensure_dir,
    read_all: fs_read_all,
    read_at: Some(fs_read_at),
    write_all: fs_write_all,
    stat: fs_stat,
    list: Some(fs_list),
    remove: fs_remove,
    rename: fs_rename,
  }
}

///|
/// Honest non-headless PTY driver for iOS sandboxed apps (where subprocess
/// PTY spawning is disallowed by iOS). `MemoryPtyDriver` is only mounted when
/// `headless == true`.
priv struct IosUnsupportedPtyDriver {
  backend : String
}

///|
impl @caps_terminal.PtyDriver for IosUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
impl @caps_terminal.PtyDriver for IosUnsupportedPtyDriver with fn backend_name(
  self,
) {
  self.backend
}

///|
impl @caps_terminal.PtyDriver for IosUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY subprocess spawning is unavailable in the iOS app sandbox")
}

///|
priv struct IosUnsupportedProcessDriver {
  reason : String
}

///|
impl @caps_process.ProcessDriver for IosUnsupportedProcessDriver with fn is_supported(
  _self,
) {
  false
}

///|
impl @caps_process.ProcessDriver for IosUnsupportedProcessDriver with fn run(
  self,
  _spec,
) {
  Err(self.reason)
}

///|
impl @caps_process.ProcessDriver for IosUnsupportedProcessDriver with fn spawn(
  self,
  _spec,
) {
  Err(self.reason)
}

///|
fn ios_picked_file(
  path : String,
  _save_mode : Bool,
) -> Result[@caps_desktop_io.PickedFile, String] {
  let name = match path.rev_find("/") {
    Some(i) if i + 1 < path.length() => path[i + 1:].to_owned()
    _ => path
  }
  let url = match ios_lookup_scoped_url(path) {
    Some(u) => u
    None => @Foundation.NSURL::file_url_with_path(path)
  }
  let scoped = url.start_accessing_security_scoped_resource()
  defer (if scoped { url.stop_accessing_security_scoped_resource() })
  let is_dir = match fs_stat(path) {
    Some((d, _, _)) => d
    None => false
  }
  Ok({
    name,
    path: Some(path),
    size: fn() {
      let scoped = url.start_accessing_security_scoped_resource()
      defer (if scoped { url.stop_accessing_security_scoped_resource() })
      match url.file_size() {
        Some(sz) => sz.max(0L)
        None =>
          match fs_stat(path) {
            Some((_, sz, _)) => sz.max(0L)
            None => 0L
          }
      }
    },
    mime: None,
    is_dir,
    read_bytes: fn(offset, max) {
      if offset < 0L || max < 0 {
        return Err(
          @caps_desktop_io.DesktopIoError::InvalidSpec(
            "PickedFile::read_bytes: negative offset or length",
          ),
        )
      }
      if max == 0 {
        return Ok(b"")
      }
      let scoped = url.start_accessing_security_scoped_resource()
      defer (if scoped { url.stop_accessing_security_scoped_resource() })
      try {
        let fh = @Foundation.NSFileHandle::file_handle_for_reading_from_url(url)
        defer (fh.close() catch { _ => () })
        fh.seek_to_offset(offset.reinterpret_as_uint64())
        let data = fh.read_data_up_to_length(
          max.to_int64().reinterpret_as_uint64(),
        )
        return Ok(data.to_bytes())
      } catch {
        _ => ()
      }
      match fs_read_at(path, offset, max) {
        Ok((slice, _)) => Ok(slice)
        Err(e) => Err(@caps_desktop_io.DesktopIoError::DriverError(e))
      }
    },
    write_bytes: fn(offset, data) {
      if offset < 0L {
        return Err(
          @caps_desktop_io.DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: negative offset",
          ),
        )
      }
      let scoped = url.start_accessing_security_scoped_resource()
      defer (if scoped { url.stop_accessing_security_scoped_resource() })
      if offset == 0L {
        if @Foundation.NSData::from_bytes(data).write_to_url_atomically(
            url, false,
          ) {
          return Ok(data.length())
        }
        return match fs_write_all(path, data) {
          Ok(_) => Ok(data.length())
          Err(e) => Err(@caps_desktop_io.DesktopIoError::DriverError(e))
        }
      }
      let prev = match @Foundation.NSData::data_with_contents_of_url(url) {
        Some(d) => d.to_bytes()
        None => fs_read_all(path).unwrap_or(b"")
      }
      let max_bytes = 64 * 1024 * 1024
      if offset > max_bytes.to_int64() {
        return Err(
          @caps_desktop_io.DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: offset exceeds 64 MiB limit",
          ),
        )
      }
      let start = offset.to_int()
      if data.length() > max_bytes - start {
        return Err(
          @caps_desktop_io.DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: write exceeds 64 MiB limit",
          ),
        )
      }
      let needed = (start + data.length()).max(prev.length())
      let buf = Array::make(needed, b'\x00')
      for i = 0; i < prev.length(); i = i + 1 {
        buf[i] = prev[i]
      }
      for i = 0; i < data.length(); i = i + 1 {
        buf[start + i] = data[i]
      }
      let merged = Bytes::from_array(buf[:])
      if @Foundation.NSData::from_bytes(merged).write_to_url_atomically(
          url, false,
        ) {
        Ok(data.length())
      } else {
        match fs_write_all(path, merged) {
          Ok(_) => Ok(data.length())
          Err(e) => Err(@caps_desktop_io.DesktopIoError::DriverError(e))
        }
      }
    },
  })
}

///|
priv struct IosTrackedFilePanel {
  inner : @cap_session.DialogBackedFilePanel
  tracked_paths : Array[String]
}

///|
fn IosTrackedFilePanel::release_tracked_paths(
  self : IosTrackedFilePanel,
) -> Unit {
  for p in self.tracked_paths {
    ios_unregister_scoped_url(p)
  }
  self.tracked_paths.clear()
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_open(
  self,
  mode_json,
) {
  self.release_tracked_paths()
  self.inner.file_panel_open(mode_json)
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_save(
  self,
  mode_json,
) {
  self.release_tracked_paths()
  self.inner.file_panel_save(mode_json)
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_info(
  self,
) {
  self.inner.file_panel_info()
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_read_bytes(
  self,
  index,
  offset,
  length,
) {
  self.inner.file_panel_read_bytes(index, offset, length)
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_write(
  self,
  index,
  offset,
  data,
) {
  self.inner.file_panel_write(index, offset, data)
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_poll_done(
  self,
) {
  self.inner.file_panel_poll_done()
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_release(
  self,
) {
  self.inner.file_panel_release()
  self.release_tracked_paths()
}

///|
impl @cap_session.FilePanelDriver for IosTrackedFilePanel with fn file_panel_has_pending(
  self,
) {
  self.inner.file_panel_has_pending()
}

///|
pub fn ios_cap_bundle(
  caps : IosCapBridge,
  headless~ : Bool = false,
  width~ : Double = 390.0,
  height~ : Double = 844.0,
  scale~ : Double = 1.0,
  viewport_metrics~ : IosViewportMetrics? = None,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  presenter_fn~ : () -> @UIKit.UIViewController? = fn() { None },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let eff_metrics = match viewport_metrics {
    Some(m) => m
    None => IosViewportMetrics::new(width~, height~, scale~)
  }
  let clipboard : &@caps_clipboard.ClipboardDriver = IosClipboardDriver::new(
    caps,
  )
  let eff_wake_fn = fn() {
    wake_fn()
    (caps.wake)()
  }
  let dialog = IosDialogDriver::new(headless~, presenter_fn~)
  let make_file_panel = fn(wake : () -> Unit) -> &@cap_session.FilePanelDriver {
    let tracked_paths : Array[String] = []
    let inner = @cap_session.DialogBackedFilePanel::new(
      dialog,
      open_picked=fn(path, save_mode) {
        let res = ios_picked_file(path, save_mode)
        if res is Ok(_) {
          tracked_paths.push(path)
        }
        res
      },
      disk=ios_fs_disk_ops(),
      wake~,
    )
    ({ inner, tracked_paths, } : IosTrackedFilePanel)
  }
  let core = @caps_bundle.CoreCapHooks::from_drivers(
    kv=caps,
    secrets=caps,
    net_io=caps,
    file_panel=make_file_panel(eff_wake_fn),
    clipboard~,
    sys_info=fn() {
      {
        platform: "ios",
        arch: "arm64",
        hostname: caps.sys_hostname(),
        locale: caps.sys_locale(),
        os_version: caps.sys_os_version(),
        cpu_count: caps.sys_cpu_count(),
      }
    },
    dirty_ref~,
    wake_fn=eff_wake_fn,
  )
  let pty : &@caps_terminal.PtyDriver = if headless {
    (@caps_terminal.MemoryPtyDriver::new() : &@caps_terminal.PtyDriver)
  } else {
    let unsupported : IosUnsupportedPtyDriver = { backend: "unsupported-ios", }
    (unsupported : &@caps_terminal.PtyDriver)
  }
  let audio_out = IosAudioOutputDriver::new(headless~)
  let audio_codec = ios_audio_codec()
  let audio_input = ios_audio_input_driver(headless~)
  let make_audio = fn() -> &@caps_audio.AudioGraphDriver {
    (
      @caps_audio_wa.WebAudioGraphDriver::new(
        output=audio_out,
        codec=audio_codec,
        input_driver=audio_input,
      ) : &@caps_audio.AudioGraphDriver)
  }
  @caps_bundle.NativeCapBundle::new(
    core~,
    window_manager=IosWindowManager::new(viewport_metrics=eff_metrics),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=IosCryptoDriver::new(),
    dialog~,
    notification=IosNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=AppleSqliteDriver::new(),
    pty~,
    clipboard~,
    app_links~,
    single_instance=IosSingleInstanceDriver::new(headless~),
    login_item=IosUnsupportedLoginItemDriver::new(headless~),
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=IosCameraDriver::new(headless~),
    biometrics=IosBiometricsDriver::new(headless~),
    haptics=IosHapticsDriver::new(headless~),
    share=IosShareDriver::new(headless~),
    process=if headless {
      (@caps_process.MemoryProcessDriver::new() : &@caps_process.ProcessDriver)
    } else {
      let unsup : IosUnsupportedProcessDriver = {
        reason: "subprocess spawning is unavailable in the iOS app sandbox",
      }
      (unsup : &@caps_process.ProcessDriver)
    },
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=@apple_common.AppleDiscoveryDriver::new(headless~),
    permissions=IosPermissionDriver::new(headless~),
    sensors=IosSensorDriver::new(headless~),
    eyedropper=ios_eyedropper_provider(),
    updater=ios_updater_driver(),
    iap=IosIapDriver::new(headless~),
    push=IosPushDriver::new(headless~),
    location=ios_location_driver(headless~),
    auth=IosAuthDriver::new(headless~),
    bluetooth=ios_ble_driver(headless~),
    nfc=IosNfcDriver::new(headless~),
    power=IosPowerDriver::new(headless~),
    background=IosBackgroundDriver::new(headless~),
    speech=ios_speech_driver(headless~),
    now_playing=ios_now_playing_driver(headless~),
    vision=ios_vision_driver(headless~),
    gamepad=ios_gamepad_driver(headless~),
    cloud_sync=ios_cloud_sync_driver(headless~),
    diagnostics=IosDiagnosticsDriver::new(headless~),
    compliance=IosComplianceDriver::new(headless~),
    extensions=IosExtensionsDriver::new(headless~),
    recorder=IosRecorderDriver::new(headless~),
    launcher=IosLauncherDriver::new(headless~),
    pim=IosPimDriver::new(headless~),
    health=IosHealthDriver::new(headless~),
    device=IosDeviceDriver::new(headless~),
    print_pdf=IosPrintPdfDriver::new(headless~),
    gameservices=ios_game_services_driver(headless~),
    webrtc=ios_web_rtc_driver(headless~),
    maps=IosMapsDriver::new(headless~),
    photos=IosPhotosDriver::new(headless~),
    imageedit=ios_image_edit_driver(headless~),
    analytics=IosAnalyticsDriver::new(headless~),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=IosCompanionDriver::new(headless~),
    kv_storage=Some(caps),
    secret_store=Some(caps),
    net_io=Some(caps),
    file_panel_factory=Some(make_file_panel),
  )
}
