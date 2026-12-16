///|
/// Unified visionOS `NativeCapBundle` factory (`visionos_cap_bundle`).
///
/// Reuses all 10 shared `@apple_common` ecosystem drivers, configures
/// `DeviceFormFactor::Headset` and `BiometricKind::OpticId`, and mounts honest
/// unsupported / no-op drivers for `nfc`, `companion`, `haptics`, `pty`,
/// `process`, `tray`, `hotkeys`, `menu`, and `eyedropper` when `headless == false`.

///|
/// True when `UIKit` runtime classes are present in this process.
pub fn is_uikit_available() -> Bool {
  @UIKit.is_uikit_available()
}

///|
fn visionos_extract_http_resp(
  resp_opt : @Objc2Runtime.Object?,
  fallback_url : String,
) -> (Int32, String, String) {
  match resp_opt {
    Some(resp_obj) => {
      let mut out_url = fallback_url
      match @Foundation.NSURLResponse::cast(resp_obj) {
        Some(r) =>
          match r.url() {
            Some(u) =>
              match u.absolute_string() {
                Some(s) if s != "" => out_url = s
                _ => ()
              }
            None => ()
          }
        None => ()
      }
      match @Foundation.NSHTTPURLResponse::cast(resp_obj) {
        Some(http) => {
          let pairs : Array[(String, String)] = []
          for k, v in http.all_header_fields().iter2() {
            let ks = match @Foundation.NSString::cast(k) {
              Some(s) => s.to_string()
              None => k.description().unwrap_or("")
            }
            let vs = match @Foundation.NSString::cast(v) {
              Some(s) => s.to_string()
              None => v.description().unwrap_or("")
            }
            if ks != "" {
              pairs.push((ks, vs))
            }
          }
          (
            http.status_code().to_int(),
            out_url,
            @caps_bundle.encode_headers_json(pairs),
          )
        }
        None => (200, out_url, "{}")
      }
    }
    None => (200, fallback_url, "{}")
  }
}

///|
priv struct VisionOsCoreBridge {
  kv_pref : String
  kv_index_key : String
  kc_service : String
  net_next : Ref[Int32]
  net_completed : Array[String]
  net_buffers : Map[Int32, Bytes]
  net_tasks : Map[Int32, @Foundation.NSURLSessionDataTask]
  net_last_err : Ref[String]
  io_next : Ref[Int32]
  io_events : Array[String]
  io_blobs : Map[Int32, Bytes]
  io_next_blob : Ref[Int32]
  io_ws : Map[Int32, @Foundation.NSURLSessionWebSocketTask]
  io_receipts : Map[Int32, String]
  io_next_receipt : Ref[Int32]
}

///|
fn VisionOsCoreBridge::new(app_id : String) -> VisionOsCoreBridge {
  {
    kv_pref: "caps.visionos.kv.\{app_id}.",
    kv_index_key: "caps.visionos.kv.\{app_id}.__keys__",
    kc_service: "caps.visionos.\{app_id}",
    net_next: Ref(1),
    net_completed: [],
    net_buffers: Map([]),
    net_tasks: Map([]),
    net_last_err: Ref(""),
    io_next: Ref(1),
    io_events: [],
    io_blobs: Map([]),
    io_next_blob: Ref(1),
    io_ws: Map([]),
    io_receipts: Map([]),
    io_next_receipt: Ref(1),
  }
}

///|
fn VisionOsCoreBridge::save_kv_keys(
  self : VisionOsCoreBridge,
  keys : Array[String],
) -> Unit {
  let arr : Array[Json] = keys.map(fn(k) { Json::string(k) })
  let ud = @Foundation.NSUserDefaults::standard_user_defaults()
  ud.set_string(Json::array(arr).stringify(), self.kv_index_key)
  ignore(ud.synchronize())
}

///|
fn VisionOsCoreBridge::pump_ws_recv(
  self : VisionOsCoreBridge,
  h : Int32,
  task : @Foundation.NSURLSessionWebSocketTask,
) -> Unit {
  task.receive_message(fn(msg_opt, err_opt) {
    if self.io_ws.get(h) is None {
      return
    }
    match err_opt {
      Some(err) => {
        ignore(self.io_ws.remove(h))
        self.io_events.push(
          "{\"t\":\"close\",\"h\":\{h},\"code\":1006,\"reason\":" +
          @caps_bundle.encode_json_string(err.to_string()) +
          ",\"clean\":false}",
        )
      }
      None => {
        match msg_opt {
          Some(msg) =>
            if msg.type_() ==
              @Foundation.NSURLSessionWebSocketMessageType::string() {
              let txt = msg.string().unwrap_or("")
              self.io_events.push(
                "{\"t\":\"message\",\"h\":\{h},\"data\":" +
                @caps_bundle.encode_json_string(txt) +
                "}",
              )
            } else {
              let b = match msg.data() {
                Some(d) => d.to_bytes()
                None => b""
              }
              let bid = self.io_next_blob.val
              self.io_next_blob.val = bid + 1
              self.io_blobs.set(bid, b)
              self.io_events.push("{\"t\":\"message\",\"h\":\{h},\"x\":\{bid}}")
            }
          None => ()
        }
        self.pump_ws_recv(h, task)
      }
    }
  })
}

///|
impl @caps_bundle.KvStorageDriver for VisionOsCoreBridge with fn kv_get(self, k) {
  @Foundation.NSUserDefaults::standard_user_defaults().get_string(
    self.kv_pref + k,
  )
}

///|
impl @caps_bundle.KvStorageDriver for VisionOsCoreBridge with fn kv_set(
  self,
  k,
  v,
) {
  let ud = @Foundation.NSUserDefaults::standard_user_defaults()
  ud.set_string(v, self.kv_pref + k)
  let keys = @caps_bundle.KvStorageDriver::kv_keys(self)
  if !keys.contains(k) {
    keys.push(k)
    self.save_kv_keys(keys)
  } else {
    ignore(ud.synchronize())
  }
}

///|
impl @caps_bundle.KvStorageDriver for VisionOsCoreBridge with fn kv_remove(
  self,
  k,
) {
  let ud = @Foundation.NSUserDefaults::standard_user_defaults()
  ud.remove(self.kv_pref + k)
  let keys = @caps_bundle.KvStorageDriver::kv_keys(self).filter(fn(x) { x != k })
  self.save_kv_keys(keys)
}

///|
impl @caps_bundle.KvStorageDriver for VisionOsCoreBridge with fn kv_clear(self) {
  let ud = @Foundation.NSUserDefaults::standard_user_defaults()
  for k in @caps_bundle.KvStorageDriver::kv_keys(self) {
    ud.remove(self.kv_pref + k)
  }
  self.save_kv_keys([])
}

///|
impl @caps_bundle.KvStorageDriver for VisionOsCoreBridge with fn kv_keys(self) {
  let ud = @Foundation.NSUserDefaults::standard_user_defaults()
  match ud.get_string(self.kv_index_key) {
    Some(raw) => {
      let parsed : Result[Json, _] = Ok(@json.parse(raw)) catch { e => Err(e) }
      match parsed {
        Ok(Array(arr)) => {
          let out : Array[String] = []
          for item in arr {
            match item {
              String(s) => out.push(s)
              _ => ()
            }
          }
          out
        }
        _ => []
      }
    }
    None => []
  }
}

///|
impl @caps_bundle.SecretStoreDriver for VisionOsCoreBridge with fn secret_get(
  self,
  k,
) {
  try {
    match @Security.keychain_get(self.kc_service, k) {
      Some(b) => Ok(Some(@utf8.decode_lossy(b[:])))
      None => Ok(None)
    }
  } catch {
    err => Err("visionOS Keychain read failed: \{err}")
  }
}

///|
impl @caps_bundle.SecretStoreDriver for VisionOsCoreBridge with fn secret_set(
  self,
  k,
  v,
) {
  try {
    @Security.keychain_set(self.kc_service, k, @utf8.encode(v))
    Ok(())
  } catch {
    err => Err("visionOS Keychain write failed: \{err}")
  }
}

///|
impl @caps_bundle.SecretStoreDriver for VisionOsCoreBridge with fn secret_delete(
  self,
  k,
) {
  Ok(@Security.keychain_delete(self.kc_service, k)) catch {
    err => Err("visionOS Keychain delete failed: \{err}")
  }
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn net_start(
  self,
  meta_json,
  body,
) {
  let (url, meth, headers, timeout_ms) = @caps_bundle.parse_net_meta_json(
    meta_json,
  )
  if url == "" {
    self.net_last_err.val = "invalid_request: empty url"
    return -1
  }
  let ns_url = match @Foundation.NSURL::parse(url) {
    Some(u) => u
    None => {
      self.net_last_err.val = "invalid_request: invalid url \{url}"
      return -1
    }
  }
  let req = @Foundation.NSMutableURLRequest::new_with_url(ns_url)
  req.set_http_method(meth)
  req.set_timeout_interval(timeout_ms.to_double() / 1000.0)
  for pair in headers {
    req.set_value(
      Some(@Foundation.NSString::of(pair.1)),
      for_http_header_field=pair.0,
    )
  }
  if body.length() > 0 && meth != "GET" && meth != "HEAD" {
    req.set_http_body(Some(@Foundation.NSData::from_bytes(body)))
  }
  let h = self.net_next.val
  self.net_next.val = h + 1
  self.net_last_err.val = ""
  let task = @apple_common.main_queue_url_session().data_task_with_request_completion_handler(
    req.as_nsurlrequest(),
    fn(data_opt, resp_opt, err_opt) {
      ignore(self.net_tasks.remove(h))
      match err_opt {
        Some(err) => {
          let msg = err.to_string()
          self.net_last_err.val = "network: \{msg}"
          self.net_completed.push(
            "{\"h\":\{h},\"t\":\"error\",\"code\":\"network\",\"message\":" +
            @caps_bundle.encode_json_string(msg) +
            "}",
          )
        }
        None => {
          let out_bytes = match data_opt {
            Some(d) => d.to_bytes()
            None => b""
          }
          let (status, resp_url, hdrs_json) = visionos_extract_http_resp(
            resp_opt.map(fn(r) { r.as_object() }),
            url,
          )
          self.net_buffers.set(h, out_bytes)
          self.net_completed.push(
            "{\"h\":\{h},\"t\":\"done\",\"status\":\{status},\"url\":" +
            @caps_bundle.encode_json_string(resp_url) +
            ",\"headers\":" +
            hdrs_json +
            ",\"bytes\":\{out_bytes.length()}}",
          )
        }
      }
    },
  )
  self.net_tasks.set(h, task)
  task.as_nsurlsessiontask().resume_()
  h
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn net_poll(self) {
  if self.net_completed.length() == 0 {
    return None
  }
  let out = "[" + self.net_completed.join(",") + "]"
  self.net_completed.clear()
  Some(out)
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn net_take_buffer(
  self,
  h,
) {
  match self.net_buffers.get(h) {
    Some(b) => {
      ignore(self.net_buffers.remove(h))
      Some(b)
    }
    None => None
  }
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn net_cancel(self, h) {
  match self.net_tasks.get(h) {
    Some(task) => {
      task.as_nsurlsessiontask().cancel()
      ignore(self.net_tasks.remove(h))
    }
    None => ()
  }
  ignore(self.net_buffers.remove(h))
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn net_last_error(
  self,
) {
  self.net_last_err.val
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn has_pending_io(
  self,
) {
  self.net_tasks.length() > 0 ||
  self.net_completed.length() > 0 ||
  self.io_events.length() > 0
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_open(
  self,
  kind,
  url,
  _meta,
) {
  if kind != "ws" || url == "" {
    return -1
  }
  let task = match @apple_common.connect_websocket_main_queue(url) {
    Some(t) => t
    None => return -1
  }
  let h = self.io_next.val
  self.io_next.val = h + 1
  self.io_ws.set(h, task)
  self.io_events.push("{\"t\":\"open\",\"h\":\{h}}")
  self.pump_ws_recv(h, task)
  h
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_send_text(
  self,
  h,
  t,
) {
  match self.io_ws.get(h) {
    Some(task) =>
      task.send_message(
        @Foundation.NSURLSessionWebSocketMessage::new_with_string(t),
        fn(_) { () },
      )
    None => ()
  }
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_send_bytes(
  self,
  h,
  b,
) {
  match self.io_ws.get(h) {
    Some(task) =>
      task.send_message(
        @Foundation.NSURLSessionWebSocketMessage::new_with_data(
          @Foundation.NSData::from_bytes(b),
        ),
        fn(_) { () },
      )
    None => ()
  }
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_close(
  self,
  h,
  c,
  r,
) {
  match self.io_ws.get(h) {
    Some(task) => {
      ignore(self.io_ws.remove(h))
      @Foundation.ws_close(task, code=c, reason=@utf8.encode(r))
      self.io_events.push(
        "{\"t\":\"close\",\"h\":\{h},\"code\":\{c},\"reason\":" +
        @caps_bundle.encode_json_string(r) +
        ",\"clean\":true}",
      )
    }
    None => ()
  }
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_poll(self) {
  if self.io_events.length() == 0 {
    return None
  }
  let rid = self.io_next_receipt.val
  self.io_next_receipt.val = rid + 1
  let batch = "[" + self.io_events.join(",") + "]"
  self.io_receipts.set(rid, batch)
  self.io_events.clear()
  Some(batch)
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_consume(self, r) {
  ignore(self.io_receipts.remove(r))
}

///|
impl @caps_bundle.NetIoDriver for VisionOsCoreBridge with fn io_bytes(self, x) {
  match self.io_blobs.get(x) {
    Some(b) => {
      ignore(self.io_blobs.remove(x))
      Some(b)
    }
    None => None
  }
}

///|
fn visionos_core_cap_hooks(
  bridge : VisionOsCoreBridge,
  device : VisionOsDeviceDriver,
  clipboard : &@caps_clipboard.ClipboardDriver,
) -> @caps_bundle.CoreCapHooks {
  @caps_bundle.CoreCapHooks::from_drivers(
    kv=bridge,
    secrets=bridge,
    net_io=bridge,
    clipboard~,
    sys_info=fn() {
      let id = @caps_device.DeviceDriver::device_identity(device)
      let locale = @Foundation.current_locale_identifier()
      let cpu_count = @Foundation.NSProcessInfo::process_info()
        .processor_count()
        .to_int()
        .max(1)
      {
        platform: "visionos",
        arch: "arm64",
        hostname: id.device_name,
        locale: if locale != "" {
          locale
        } else {
          "en-US"
        },
        os_version: id.os_version,
        cpu_count,
      }
    },
  )
}

///|
priv struct VisionOsHeadlessNetIoDriver {
  last_err : Ref[String]
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn net_start(
  self,
  _meta_json,
  _body,
) {
  self.last_err.val = "headless: net transport disabled"
  -1
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn net_poll(
  _self,
) {
  None
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn net_take_buffer(
  _self,
  _h,
) {
  None
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn net_last_error(
  self,
) {
  self.last_err.val
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn has_pending_io(
  _self,
) {
  false
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn io_open(
  self,
  _kind,
  _url,
  _proto,
) {
  self.last_err.val = "headless: io transport disabled"
  -1
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn io_send_text(
  _self,
  _h,
  _txt,
) {
  ()
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn io_send_bytes(
  _self,
  _h,
  _b,
) {
  ()
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn io_close(
  _self,
  _h,
  _c,
  _r,
) {
  ()
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn io_poll(
  _self,
) {
  None
}

///|
impl @caps_bundle.NetIoDriver for VisionOsHeadlessNetIoDriver with fn io_bytes(
  _self,
  _x,
) {
  None
}

///|
/// Build the unified visionOS `NativeCapBundle`.
pub fn visionos_cap_bundle(
  headless~ : Bool = false,
  app_id~ : String = "app.visionos",
  app_links~ : @caps_app_links.DeepLinkHost = @caps_app_links.DeepLinkHost::new(),
) -> @caps_bundle.NativeCapBundle {
  let runtime_available = is_uikit_available()
  let device = VisionOsDeviceDriver::new(headless~)
  let clipboard : &@caps_clipboard.ClipboardDriver = VisionOsClipboardDriver::new(
    headless~,
  )
  let (core, kv_storage, secret_store, net_io) : (
    @caps_bundle.CoreCapHooks,
    &@caps_bundle.KvStorageDriver?,
    &@caps_bundle.SecretStoreDriver?,
    &@caps_bundle.NetIoDriver?,
  ) = if headless {
    let mem_kv = @caps_bundle.MemoryKvStorageDriver::new()
    let mem_secrets = @caps_bundle.MemorySecretStoreDriver::new()
    let mem_net_io : &@caps_bundle.NetIoDriver = (
      { last_err: Ref(""), } : VisionOsHeadlessNetIoDriver)
    let mem_core = @caps_bundle.CoreCapHooks::from_drivers(
      kv=mem_kv,
      secrets=mem_secrets,
      net_io=mem_net_io,
      clipboard~,
      sys_info=fn() {
        {
          platform: "visionos",
          arch: "arm64",
          hostname: "apple-vision-headless",
          locale: "en-US",
          os_version: "visionOS",
          cpu_count: 8,
        }
      },
    )
    (
      mem_core,
      Some((mem_kv : &@caps_bundle.KvStorageDriver)),
      Some((mem_secrets : &@caps_bundle.SecretStoreDriver)),
      Some(mem_net_io),
    )
  } else {
    let bridge = VisionOsCoreBridge::new(app_id)
    (
      visionos_core_cap_hooks(bridge, device, clipboard),
      Some((bridge : &@caps_bundle.KvStorageDriver)),
      Some((bridge : &@caps_bundle.SecretStoreDriver)),
      Some((bridge : &@caps_bundle.NetIoDriver)),
    )
  }
  let audio_out = @WebAudio.NullAudioOutputDriver::new()
  let audio_codec = @WebAudioApple.AppleAudioCodec::new()
  let audio_input = @WebAudio.NullAudioInputDriver::new()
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
    window_manager=VisionOsWindowManager::new(headless~),
    tray=@caps_tray.NoopTrayDriver::new(),
    hotkeys=@caps_hotkeys.NoopHotkeyDriver::new(),
    audio=make_audio(),
    audio_factory=Some(make_audio),
    audio_pcm=@caps_audio_wa.WebAudioPcmDriver::new(audio_out),
    crypto=VisionOsCryptoDriver::new(),
    dialog=@caps_desktop_io.NoopDialogDriver::new(),
    notification=@caps_desktop_io.NoopNotificationDriver::new(),
    dnd_host=@caps_desktop_io.DndHost::new(),
    sqlite=VisionOsSqliteDriver::new(),
    pty=VisionOsUnsupportedPtyDriver::new(),
    clipboard~,
    app_links~,
    menu=@caps_menu.NoopMenuDriver::new(),
    camera=VisionOsUnsupportedCameraDriver::new(),
    biometrics=VisionOsBiometricsDriver::new(headless~),
    haptics=@caps_haptics.NoopHapticsDriver::new(),
    share=VisionOsUnsupportedShareDriver::new(),
    process=VisionOsUnsupportedProcessDriver::new(),
    netproxy=@caps_netproxy.NoopProxyResolverDriver::new(),
    discovery=VisionOsUnsupportedDiscoveryDriver::new(),
    permissions=VisionOsPermissionDriver::new(headless~),
    single_instance=VisionOsSingleInstanceDriver::new(),
    login_item=VisionOsUnsupportedLoginItemDriver::new(),
    sensors=@caps_sensors.NoopSensorDriver::new(),
    eyedropper=@caps_desktop_io.NoopEyedropperProvider::new(
      reason="eyedropper is unsupported on visionOS",
    ),
    updater=@caps_updater.NoopUpdaterDriver::new(),
    iap=VisionOsIapDriver::new(headless~),
    push=VisionOsPushDriver::new(headless~),
    location=@apple_common.AppleLocationDriver::new(
      headless~,
      runtime_available~,
    ),
    auth=VisionOsAuthDriver::new(headless~),
    bluetooth=@apple_common.AppleBleDriver::new(headless~, runtime_available~),
    nfc=VisionOsUnsupportedNfcDriver::new(),
    power=VisionOsPowerDriver::new(headless~),
    background=VisionOsUnsupportedBackgroundDriver::new(),
    speech=@apple_common.AppleSpeechDriver::new(headless~, runtime_available~),
    now_playing=@apple_common.AppleNowPlayingDriver::new(
      headless~,
      runtime_available~,
    ),
    vision=@apple_common.AppleVisionDriver::new(headless~, runtime_available~),
    gamepad=@apple_common.AppleGamepadDriver::new(headless~, runtime_available~),
    cloud_sync=@apple_common.AppleCloudSyncDriver::new(
      headless~,
      runtime_available~,
    ),
    diagnostics=VisionOsDiagnosticsDriver::new(headless~),
    compliance=VisionOsComplianceDriver::new(headless~),
    extensions=VisionOsUnsupportedExtensionsDriver::new(),
    recorder=VisionOsUnsupportedRecorderDriver::new(),
    launcher=@caps_desktop_io.NoopLauncherDriver::new(),
    pim=VisionOsUnsupportedPimDriver::new(),
    health=VisionOsUnsupportedHealthDriver::new(),
    device~,
    print_pdf=VisionOsUnsupportedPrintPdfDriver::new(),
    gameservices=@apple_common.AppleGameServicesDriver::new(
      headless~,
      runtime_available~,
    ),
    webrtc=@apple_common.AppleWebRtcDriver::new(headless~),
    maps=VisionOsUnsupportedMapsDriver::new(),
    photos=@caps_photos.UnsupportedPhotosDriver::new(),
    imageedit=@apple_common.AppleImageEditDriver::new(headless~),
    analytics=VisionOsAnalyticsDriver::new(headless~),
    recent_docs=@caps_desktop_io.NoopRecentDocsDriver::new(),
    companion=@caps_companion.UnsupportedCompanionDriver::new(),
    kv_storage~,
    secret_store~,
    net_io~,
  )
}
