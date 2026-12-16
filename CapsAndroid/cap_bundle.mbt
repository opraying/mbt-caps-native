///|
/// Unified Android `NativeCapBundle` factory wiring JNI / AAudio / SecureRandom /
/// NotificationChannel / AndroidWebView / MediaPlayer / AndroidSqlite drivers.

///|
pub impl @caps_bundle.KvStorageDriver for AndroidCapBridge with fn kv_get(
  self,
  k,
) {
  self.kv_get(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for AndroidCapBridge with fn kv_set(
  self,
  k,
  v,
) {
  self.kv_set(k, v)
}

///|
pub impl @caps_bundle.KvStorageDriver for AndroidCapBridge with fn kv_remove(
  self,
  k,
) {
  self.kv_remove(k)
}

///|
pub impl @caps_bundle.KvStorageDriver for AndroidCapBridge with fn kv_clear(
  self,
) {
  self.kv_clear()
}

///|
pub impl @caps_bundle.KvStorageDriver for AndroidCapBridge with fn kv_keys(self) {
  self.kv_keys()
}

///|
pub impl @caps_bundle.SecretStoreDriver for AndroidCapBridge with fn secret_get(
  self,
  k,
) {
  self.secret_get(k)
}

///|
pub impl @caps_bundle.SecretStoreDriver for AndroidCapBridge with fn secret_set(
  self,
  k,
  v,
) {
  self.secret_set(k, v)
}

///|
pub impl @caps_bundle.SecretStoreDriver for AndroidCapBridge with fn secret_delete(
  self,
  k,
) {
  self.secret_delete(k)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn net_start(
  self,
  m,
  b,
) {
  self.net_start(m, b)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn net_poll(self) {
  self.net_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn net_take_buffer(
  self,
  h,
) {
  self.net_take_buffer(h)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn net_cancel(
  _self,
  _h,
) {
  ()
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn net_last_error(
  self,
) {
  self.net_last_error()
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn has_pending_io(
  self,
) {
  self.has_pending_io()
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_open(
  self,
  k,
  u,
  m,
) {
  self.io_open(k, u, m)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_send_text(
  self,
  h,
  t,
) {
  self.io_send_text(h, t)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  self.io_send_bytes(h, b)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  self.io_close(h, c, r)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_poll(self) {
  self.io_poll()
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_consume(
  self,
  r,
) {
  self.io_consume(r)
}

///|
pub impl @caps_bundle.NetIoDriver for AndroidCapBridge with fn io_bytes(self, x) {
  self.io_bytes(x)
}

///|
fn android_fs_disk_ops() -> @caps_fs.FsDiskOps {
  {
    ensure_dir: android_fs_ensure_dir,
    read_all: android_fs_read_all,
    read_at: Some(android_fs_read_at),
    write_all: android_fs_write_all,
    stat: android_fs_stat,
    list: Some(android_fs_list),
    remove: android_fs_remove,
    rename: android_fs_rename,
  }
}

///|
fn android_slice_bytes(
  bytes : Bytes,
  offset : Int64,
  max : Int32,
) -> Bytes raise @caps_desktop_io.DesktopIoError {
  if offset < 0L || max < 0 {
    raise @caps_desktop_io.DesktopIoError::InvalidSpec(
      "PickedFile::read_bytes: negative offset or length",
    )
  }
  if max == 0 || offset >= bytes.length().to_int64() {
    return b""
  }
  let start = offset.to_int()
  let avail = bytes.length() - start
  let take = if max < avail { max } else { avail }
  bytes[start:start + take].to_owned()
}

///|
fn android_merge_bytes(
  prev : Bytes,
  offset : Int64,
  data : Bytes,
) -> Bytes raise @caps_desktop_io.DesktopIoError {
  if offset < 0L {
    raise @caps_desktop_io.DesktopIoError::InvalidSpec(
      "PickedFile::write_bytes: negative offset",
    )
  }
  if offset == 0L {
    return data
  }
  let max_bytes = 64 * 1024 * 1024
  if offset > max_bytes.to_int64() {
    raise @caps_desktop_io.DesktopIoError::InvalidSpec(
      "PickedFile::write_bytes: offset exceeds 64 MiB limit",
    )
  }
  let start = offset.to_int()
  if data.length() > max_bytes - start {
    raise @caps_desktop_io.DesktopIoError::InvalidSpec(
      "PickedFile::write_bytes: write exceeds 64 MiB limit",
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
  Bytes::from_array(buf[:])
}

///|
fn android_picked_name(path : String) -> String {
  match path.rev_find("/") {
    Some(i) if i + 1 < path.length() => path[i + 1:].to_owned()
    _ => path
  }
}

///|
fn android_saf_uri_is_dir_fallback(path : String) -> Bool {
  path.contains("/tree/") && !path.contains("/document/")
}

///|
fn android_validate_offset_write_bounds(
  offset : Int64,
  data_len : Int32,
  existing_size : Int64?,
) -> Unit raise @caps_desktop_io.DesktopIoError {
  let max_bytes = 64 * 1024 * 1024
  let max_bytes64 = max_bytes.to_int64()
  if offset > max_bytes64 {
    raise @caps_desktop_io.DesktopIoError::InvalidSpec(
      "PickedFile::write_bytes: offset exceeds 64 MiB limit",
    )
  }
  let start = offset.to_int()
  if data_len > max_bytes - start {
    raise @caps_desktop_io.DesktopIoError::InvalidSpec(
      "PickedFile::write_bytes: write exceeds 64 MiB limit",
    )
  }
  match existing_size {
    Some(sz) if sz > max_bytes64 =>
      raise @caps_desktop_io.DesktopIoError::InvalidSpec(
        "PickedFile::write_bytes: file exceeds 64 MiB limit",
      )
    _ => ()
  }
}

///|
fn android_picked_file(
  caps : AndroidCapBridge,
  activity_fn : () -> @AndroidApp.Activity?,
  resolved_context : @AndroidContent.Context?,
  path : String,
  _save_mode : Bool,
) -> Result[@caps_desktop_io.PickedFile, String] {
  match caps.find_simulated_item_index(path) {
    Some(idx) => {
      let (_, name, _) = caps.file_panel_items[idx]
      return Ok({
        name,
        path: Some(path),
        size: fn() {
          if idx < caps.file_panel_items.length() {
            caps.file_panel_items[idx].2.length().to_int64()
          } else {
            0L
          }
        },
        mime: None,
        is_dir: false,
        read_bytes: fn(offset, max) {
          if idx >= caps.file_panel_items.length() {
            return Err(
              @caps_desktop_io.DesktopIoError::DriverError(
                "simulated file panel item out of range",
              ),
            )
          }
          Ok(android_slice_bytes(caps.file_panel_items[idx].2, offset, max)) catch {
            e => Err(e)
          }
        },
        write_bytes: fn(offset, data) {
          if idx >= caps.file_panel_items.length() {
            return Err(
              @caps_desktop_io.DesktopIoError::DriverError(
                "simulated file panel item out of range",
              ),
            )
          }
          let (p, n, prev) = caps.file_panel_items[idx]
          let merged = android_merge_bytes(prev, offset, data) catch {
            e => return Err(e)
          }
          caps.file_panel_items[idx] = (p, n, merged)
          Ok(data.length())
        },
      })
    }
    None => ()
  }
  if path.has_prefix("content://") {
    let uri = @AndroidNet.Uri::parse(path)
    let resolve_ctx = fn() -> @AndroidContent.Context? {
      match activity_fn() {
        Some(a) => Some(a.as_context())
        None => resolved_context
      }
    }
    let mut picked_name = android_picked_name(path)
    let mut is_dir = android_saf_uri_is_dir_fallback(path)
    if @JniRuntime.is_android() {
      match resolve_ctx() {
        Some(ctx) => {
          let (meta_name, _) = @AndroidContent.query_uri_meta(ctx, uri) catch {
            _ => (None, None)
          }
          match meta_name {
            Some(n) if n != "" => picked_name = n
            _ => ()
          }
          is_dir = match @AndroidContent.query_uri_is_dir(ctx, uri) {
            Some(d) => d
            None => android_saf_uri_is_dir_fallback(path)
          }
        }
        None => ()
      }
    }
    return Ok({
      name: picked_name,
      path: Some(path),
      size: fn() {
        if !@JniRuntime.is_android() {
          return 0L
        }
        match resolve_ctx() {
          Some(ctx) => {
            let (_, meta_size) = @AndroidContent.query_uri_meta(ctx, uri) catch {
              _ => (None, None)
            }
            meta_size.unwrap_or(0L).max(0L)
          }
          None => 0L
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
        if !@JniRuntime.is_android() {
          return Err(
            @caps_desktop_io.DesktopIoError::DriverError(
              "SAF content URI reads require an Android runtime",
            ),
          )
        }
        let ctx = match resolve_ctx() {
          Some(c) => c
          None =>
            return Err(
              @caps_desktop_io.DesktopIoError::DriverError(
                "Android Context unavailable",
              ),
            )
        }
        let bytes = @AndroidContent.read_uri_range(ctx, uri, offset, max) catch {
          _ =>
            return Err(
              @caps_desktop_io.DesktopIoError::DriverError(
                "failed to read SAF content URI: \{path}",
              ),
            )
        }
        Ok(bytes)
      },
      write_bytes: fn(offset, data) {
        if offset < 0L {
          return Err(
            @caps_desktop_io.DesktopIoError::InvalidSpec(
              "PickedFile::write_bytes: negative offset",
            ),
          )
        }
        if !@JniRuntime.is_android() {
          return Err(
            @caps_desktop_io.DesktopIoError::DriverError(
              "SAF content URI writes require an Android runtime",
            ),
          )
        }
        let ctx = match resolve_ctx() {
          Some(c) => c
          None =>
            return Err(
              @caps_desktop_io.DesktopIoError::DriverError(
                "Android Context unavailable",
              ),
            )
        }
        let payload = if offset == 0L {
          data
        } else {
          android_validate_offset_write_bounds(offset, data.length(), None) catch {
            e => return Err(e)
          }
          let (_, meta_size) = @AndroidContent.query_uri_meta(ctx, uri) catch {
            _ => (None, None)
          }
          android_validate_offset_write_bounds(offset, data.length(), meta_size) catch {
            e => return Err(e)
          }
          let prev = @AndroidContent.read_uri_bytes(ctx, uri) catch { _ => b"" }
          android_merge_bytes(prev, offset, data) catch {
            e => return Err(e)
          }
        }
        @AndroidContent.write_uri_bytes(ctx, uri, payload) catch {
          _ =>
            return Err(
              @caps_desktop_io.DesktopIoError::DriverError(
                "failed to write SAF content URI: \{path}",
              ),
            )
        }
        Ok(data.length())
      },
    })
  }
  let is_dir = match android_fs_stat(path) {
    Some((d, _, _)) => d
    None => false
  }
  Ok({
    name: android_picked_name(path),
    path: Some(path),
    size: fn() {
      match android_fs_stat(path) {
        Some((_, sz, _)) => sz.max(0L)
        None => 0L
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
      match android_fs_read_at(path, offset, max) {
        Ok((bytes, _)) => Ok(bytes)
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
      let payload = if offset == 0L {
        data
      } else {
        let prev = android_fs_read_all(path).unwrap_or(b"")
        android_merge_bytes(prev, offset, data) catch {
          e => return Err(e)
        }
      }
      match android_fs_write_all(path, payload) {
        Ok(_) => Ok(data.length())
        Err(e) => Err(@caps_desktop_io.DesktopIoError::DriverError(e))
      }
    },
  })
}

///|
/// Honest non-headless PTY driver for Android sandboxed apps (where arbitrary
/// PTY subprocess spawning is unavailable). `MemoryPtyDriver` is only mounted
/// when `headless == true`.
priv struct AndroidUnsupportedPtyDriver {
  backend : String
}

///|
impl @caps_terminal.PtyDriver for AndroidUnsupportedPtyDriver with fn is_supported(
  _self,
) {
  false
}

///|
impl @caps_terminal.PtyDriver for AndroidUnsupportedPtyDriver with fn backend_name(
  self,
) {
  self.backend
}

///|
impl @caps_terminal.PtyDriver for AndroidUnsupportedPtyDriver with fn spawn(
  _self,
  _spec,
) {
  Err("PTY subprocess spawning is unavailable in the Android app sandbox")
}

///|
pub fn android_cap_bundle(
  caps : AndroidCapBridge,
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
  activity_fn~ : () -> @AndroidApp.Activity? = fn() { None },
  live_window_insets~ : (() -> (Double, Double, Double, Double))? = None,
  viewport_metrics~ : AndroidViewportMetrics? = None,
  set_rotary_motion_listener~ : (((@AndroidView.MotionEvent) -> Unit) -> Unit)? = None,
  set_rotary_crown_listener~ : (((@caps_device.RotaryCrownEvent) -> Unit) -> Unit)? = None,
  wake_fn~ : () -> Unit = fn() { () },
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  set_android_window_activity(activity)
  let resolved_context = resolve_android_context(context, activity)
  let clipboard : &@caps_clipboard.ClipboardDriver = AndroidClipboardDriver::new(
    caps,
  )
  let eff_activity_fn = fn() {
    match activity_fn() {
      Some(a) => Some(a)
      None =>
        match activity {
          Some(a) => Some(a)
          None => caps.activity
        }
    }
  }
  let eff_wake_fn = fn() {
    wake_fn()
    (caps.wake)()
  }
  let dialog = AndroidDialogDriver::new(
    headless~,
    activity~,
    activity_provider=eff_activity_fn,
    simulated_paths=fn() { caps.simulated_file_panel_paths() },
  )
  let make_file_panel = fn(wake : () -> Unit) -> &@cap_session.FilePanelDriver {
    (
      @cap_session.DialogBackedFilePanel::new(
        dialog,
        disk=android_fs_disk_ops(),
        open_picked=fn(path, save_mode) {
          android_picked_file(
            caps, eff_activity_fn, resolved_context, path, save_mode,
          )
        },
        wake~,
      ) : &@cap_session.FilePanelDriver)
  }
  let core = @caps_bundle.CoreCapHooks::from_drivers(
    kv=caps,
    secrets=caps,
    net_io=caps,
    file_panel=make_file_panel(eff_wake_fn),
    clipboard~,
    sys_info=fn() {
      {
        platform: "android",
        arch: "arm64",
        hostname: "android",
        locale: caps.sys_locale(),
        os_version: caps.sys_os_version(),
        cpu_count: 1,
      }
    },
    wake_fn=eff_wake_fn,
  )
  let pty : &@caps_terminal.PtyDriver = if headless {
    (@caps_terminal.MemoryPtyDriver::new() : &@caps_terminal.PtyDriver)
  } else {
    let unsupported : AndroidUnsupportedPtyDriver = {
      backend: "unsupported-android",
    }
    (unsupported : &@caps_terminal.PtyDriver)
  }
  let device = AndroidDeviceDriver::new(
    headless~,
    context=resolved_context,
    activity~,
    live_window_insets~,
  )
  match set_rotary_motion_listener {
    Some(register) =>
      register(fn(ev) { ignore(device.dispatch_rotary_motion_event(ev)) })
    None => ()
  }
  match set_rotary_crown_listener {
    Some(register) => register(fn(ev) { device.dispatch_rotary_crown(ev) })
    None => ()
  }
  let audio_out = AndroidAudioOutputDriver::new()
  let audio_codec = android_audio_codec()
  let audio_input = android_audio_input_driver()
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
    window_manager=AndroidWindowManager::new(viewport_metrics~),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=AndroidCryptoDriver::new(headless~),
    dialog~,
    notification=AndroidNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=AndroidSqliteDriver::new(),
    pty~,
    clipboard~,
    app_links~,
    single_instance=AndroidSingleInstanceDriver::new(headless~),
    login_item=AndroidUnsupportedLoginItemDriver::new(headless~),
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=AndroidCameraDriver::new(headless~, context=resolved_context),
    biometrics=AndroidBiometricsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    haptics=AndroidHapticsDriver::new(headless~, context=resolved_context),
    share=AndroidShareDriver::new(headless~, context=resolved_context),
    netproxy=AndroidProxyResolverDriver::new(headless~),
    discovery=AndroidDiscoveryDriver::new(headless~, context=resolved_context),
    permissions=AndroidPermissionDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    sensors=AndroidSensorDriver::new(headless~),
    eyedropper=android_eyedropper_provider(),
    updater=android_updater_driver(),
    iap=AndroidBillingDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    push=AndroidPushDriver::new(headless~, context=resolved_context),
    location=AndroidLocationDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    auth=AndroidAuthDriver::new(headless~, context=resolved_context, activity~),
    bluetooth=AndroidBleDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    nfc=AndroidNfcDriver::new(headless~, context=resolved_context, activity~),
    power=AndroidPowerDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    background=AndroidBackgroundDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    speech=AndroidSpeechDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    now_playing=AndroidNowPlayingDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    vision=AndroidVisionDriver::new(headless~, context=resolved_context),
    gamepad=AndroidGamepadDriver::new(headless~),
    cloud_sync=AndroidCloudSyncDriver::new(headless~, context=resolved_context),
    diagnostics=AndroidDiagnosticsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    compliance=AndroidComplianceDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    extensions=AndroidExtensionsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    recorder=AndroidRecorderDriver::new(headless~, context=resolved_context),
    pim=AndroidPimDriver::new(headless~, context=resolved_context, activity~),
    health=AndroidHealthDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    device~,
    print_pdf=AndroidPrintPdfDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    gameservices=AndroidGameServicesDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    webrtc=AndroidWebRtcDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    maps=AndroidMapsDriver::new(headless~, context=resolved_context, activity~),
    photos=AndroidPhotosDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    imageedit=AndroidImageEditDriver::new(headless~),
    analytics=AndroidAnalyticsDriver::new(
      headless~,
      context=resolved_context,
      activity~,
    ),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    // Honest: Google Wearable Data Layer requires Play Services
    // (`play-services-wearable`), which is not bundled; do not fake with
    // `MemoryCompanionDriver`.
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
    kv_storage=Some(caps),
    secret_store=Some(caps),
    net_io=Some(caps),
    file_panel_factory=Some(make_file_panel),
  )
}
