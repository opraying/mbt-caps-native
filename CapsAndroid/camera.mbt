///|
/// Platform implementation of `opraying/caps/Camera` (AndroidCameraDriver).
/// Uses Android Camera2 (`CameraManager`, `CameraDevice`, `CameraCaptureSession`)
/// + `ImageReader(ImageFormat.JPEG)` for real JPEG still capture persisted to
/// `<cacheDir>/caps_photo_<handle>_<seq>.jpg`.

///|
let m_android_cam_open : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/hardware/camera2/CameraManager", b"openCamera", b"(Ljava/lang/String;Landroid/hardware/camera2/CameraDevice$StateCallback;Landroid/os/Handler;)V",
  false,
)

///|
let m_android_cam_create_session : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/hardware/camera2/CameraDevice", b"createCaptureSession", b"(Ljava/util/List;Landroid/hardware/camera2/CameraCaptureSession$StateCallback;Landroid/os/Handler;)V",
  false,
)

///|
let m_android_cam_session_capture : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/hardware/camera2/CameraCaptureSession", b"capture", b"(Landroid/hardware/camera2/CaptureRequest;Landroid/hardware/camera2/CameraCaptureSession$CaptureCallback;Landroid/os/Handler;)I",
  false,
)

///|
let m_android_cam_session_close : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/hardware/camera2/CameraCaptureSession", b"close", b"()V", false,
)

///|
let m_android_cam_req_build : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/hardware/camera2/CaptureRequest$Builder", b"build", b"()Landroid/hardware/camera2/CaptureRequest;",
  false,
)

///|
let m_android_cam_chars_get : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/hardware/camera2/CameraCharacteristics", b"get", b"(Landroid/hardware/camera2/CameraCharacteristics$Key;)Ljava/lang/Object;",
  false,
)

///|
let m_android_arraylist_new : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/ArrayList", b"<init>", b"()V", false,
)

///|
let m_android_arraylist_add : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/util/ArrayList", b"add", b"(Ljava/lang/Object;)Z", false,
)

///|
let m_android_buf_remaining : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/nio/Buffer", b"remaining", b"()I", false,
)

///|
let m_android_file_abs_path : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/io/File", b"getAbsolutePath", b"()Ljava/lang/String;", false,
)

///|
priv struct AndroidCameraSessionState {
  camera_id : String
  cfg : @caps_camera.CameraConfig
  image_reader : @AndroidMedia.ImageReader
  mut device : @AndroidHardwareCamera2.CameraDevice?
  mut session : @AndroidHardwareCamera2.CameraCaptureSession?
  mut device_cb : @AndroidHardwareCamera2.CameraDevice_StateCallback?
  mut session_cb : @AndroidHardwareCamera2.CameraCaptureSession_StateCallback?
  mut last_error : String?
}

///|
priv struct AndroidCameraCaptureSessionTarget {
  state : AndroidCameraSessionState
}

///|
impl @AndroidHardwareCamera2.CameraCaptureSession_StateCallbackImpl for AndroidCameraCaptureSessionTarget with fn on_configured(
  self,
  _host,
  session,
) {
  self.state.session = Some(session)
  self.state.last_error = None
}

///|
impl @AndroidHardwareCamera2.CameraCaptureSession_StateCallbackImpl for AndroidCameraCaptureSessionTarget with fn on_configure_failed(
  self,
  _host,
  _session,
) {
  self.state.session = None
  self.state.last_error = Some("Camera2 capture session configuration failed")
}

///|
priv struct AndroidCameraDeviceTarget {
  state : AndroidCameraSessionState
}

///|
impl @AndroidHardwareCamera2.CameraDevice_StateCallbackImpl for AndroidCameraDeviceTarget with fn on_opened(
  self,
  _host,
  device,
) {
  self.state.device = Some(device)
  let surface = match self.state.image_reader.surface() {
    Some(s) => s
    None => {
      self.state.last_error = Some("ImageReader surface unavailable")
      return
    }
  }
  let empty_args = m_android_arraylist_new.borrow_args(0)
  let list_opt = m_android_arraylist_new.invoke_new(empty_args)
  m_android_arraylist_new.release_args()
  let surface_list = match list_opt {
    Some(l) => l
    None => {
      self.state.last_error = Some("failed to allocate Camera2 surface list")
      return
    }
  }
  let add_args = m_android_arraylist_add.borrow_args(1)
  let held_surf = surface.as_jobject()
  add_args.set_obj(0, held_surf)
  ignore(m_android_arraylist_add.invoke_bool(surface_list, add_args))
  m_android_arraylist_add.release_args()
  @JniRuntime.keepalive(held_surf)
  let sess_target : AndroidCameraCaptureSessionTarget = { state: self.state, }
  let sess_cb = @AndroidHardwareCamera2.CameraCaptureSession_StateCallback::from_impl(
    sess_target,
  ) catch {
    err => {
      self.state.last_error = Some(
        "failed to create CameraCaptureSession callback: \{err}",
      )
      return
    }
  }
  self.state.session_cb = Some(sess_cb)
  let c_args = m_android_cam_create_session.borrow_args(3)
  let held_cb = sess_cb.as_jobject()
  c_args.set_obj(0, surface_list)
  c_args.set_obj(1, held_cb)
  c_args.set_obj(2, @JniRuntime.null_object())
  m_android_cam_create_session.invoke_void(device.as_jobject(), c_args)
  m_android_cam_create_session.release_args()
  @JniRuntime.keepalive(surface_list)
  @JniRuntime.keepalive(held_cb)
  @JniRuntime.check_jni() catch {
    err => self.state.last_error = Some("createCaptureSession failed: \{err}")
  }
}

///|
impl @AndroidHardwareCamera2.CameraDevice_StateCallbackImpl for AndroidCameraDeviceTarget with fn on_disconnected(
  self,
  _host,
  device,
) {
  device.close()
  self.state.device = None
  self.state.session = None
  self.state.last_error = Some("Camera2 device disconnected")
}

///|
impl @AndroidHardwareCamera2.CameraDevice_StateCallbackImpl for AndroidCameraDeviceTarget with fn on_error(
  self,
  _host,
  device,
  error_code,
) {
  device.close()
  self.state.device = None
  self.state.session = None
  self.state.last_error = Some("Camera2 device error \{error_code}")
}

///|
pub struct AndroidCameraDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_camera.MemoryCameraDriver
  priv active_cameras : Map[Int32, AndroidCameraSessionState]
  priv mut next_handle : Int32
  priv mut photo_seq : Int64
  priv photo_subs : Array[@JniRuntime.Subscription]
}

///|
pub fn AndroidCameraDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidCameraDriver {
  {
    headless,
    context,
    mem: @caps_camera.MemoryCameraDriver::new(supported=true),
    active_cameras: {},
    next_handle: 1,
    photo_seq: 0L,
    photo_subs: [],
  }
}

///|
fn AndroidCameraDriver::resolved_context(
  self : AndroidCameraDriver,
) -> @AndroidContent.Context? {
  match self.context {
    Some(c) => Some(c)
    None => get_android_context()
  }
}

///|
fn AndroidCameraDriver::camera_manager(
  self : AndroidCameraDriver,
) -> @AndroidHardwareCamera2.CameraManager? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match self.resolved_context() {
    Some(ctx) =>
      match ctx.get_system_service(@AndroidContent.Context_CAMERA_SERVICE) {
        Some(svc) => @AndroidHardwareCamera2.CameraManager::cast(svc)
        None => None
      }
    None => None
  }
}

///|
fn android_pick_camera_id(
  mgr : @AndroidHardwareCamera2.CameraManager,
  facing : @caps_camera.CameraFacing,
) -> String? {
  let ids = mgr.camera_id_list() catch { _ => return None }
  if ids.length() == 0 {
    return None
  }
  let want_facing = match facing {
    @caps_camera.CameraFacing::Front => 0 // LENS_FACING_FRONT
    @caps_camera.CameraFacing::Back => 1 // LENS_FACING_BACK
    @caps_camera.CameraFacing::External => 2 // LENS_FACING_EXTERNAL
  }
  let lens_key = @AndroidHardwareCamera2.CameraCharacteristics::get_lens_facing()
  let mut fallback = ""
  for i = 0; i < ids.length(); i = i + 1 {
    match ids.get(i) {
      Some(id_jstr) => {
        let id = id_jstr.to_string()
        if fallback == "" {
          fallback = id
        }
        let chars_opt = Some(mgr.get_camera_characteristics(id)) catch {
          _ => None
        }
        match chars_opt {
          Some(chars) => {
            let g_args = m_android_cam_chars_get.borrow_args(1)
            let held_k = lens_key.as_jobject()
            g_args.set_obj(0, held_k)
            let val_opt = m_android_cam_chars_get.invoke_obj(
              chars.as_jobject(),
              g_args,
            )
            m_android_cam_chars_get.release_args()
            @JniRuntime.keepalive(held_k)
            match val_opt {
              Some(v) =>
                if @JniRuntime.unbox_int(Some(v)) == want_facing {
                  return Some(id)
                }
              None => ()
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  if fallback != "" {
    Some(fallback)
  } else {
    None
  }
}

///|
pub impl @caps_camera.CameraDriver for AndroidCameraDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_camera.CameraDriver::is_supported(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.camera_manager() {
    Some(mgr) =>
      try mgr.camera_id_list().length() > 0 catch {
        _ => false
      }
    None => false
  }
}

///|
pub impl @caps_camera.CameraDriver for AndroidCameraDriver with fn create_preview(
  self,
  node_id,
  cfg,
) {
  if self.headless {
    return @caps_camera.CameraDriver::create_preview(self.mem, node_id, cfg)
  }
  if !@JniRuntime.is_android() {
    return Err("Android Camera2 requires Android JNI runtime")
  }
  let mgr = match self.camera_manager() {
    Some(m) => m
    None => return Err("no Android CameraManager")
  }
  let chosen = match android_pick_camera_id(mgr, cfg.facing) {
    Some(id) => id
    None => return Err("no Camera2 devices available")
  }
  let w = if cfg.width > 0 { cfg.width } else { 1280 }
  let h = if cfg.height > 0 { cfg.height } else { 720 }
  // ImageFormat.JPEG == 256
  let reader = @AndroidMedia.ImageReader::new_instance(w, h, 256, 2)
  @JniRuntime.check_jni() catch {
    err => return Err("ImageReader.newInstance failed: \{err}")
  }
  let state : AndroidCameraSessionState = {
    camera_id: chosen,
    cfg,
    image_reader: reader,
    device: None,
    session: None,
    device_cb: None,
    session_cb: None,
    last_error: None,
  }
  let dev_target : AndroidCameraDeviceTarget = { state, }
  let dev_cb = @AndroidHardwareCamera2.CameraDevice_StateCallback::from_impl(
    dev_target,
  ) catch {
    err => {
      reader.close()
      return Err("failed to create CameraDevice.StateCallback: \{err}")
    }
  }
  state.device_cb = Some(dev_cb)
  let o_args = m_android_cam_open.borrow_args(3)
  let held_cb = dev_cb.as_jobject()
  o_args.set_string(0, chosen)
  o_args.set_obj(1, held_cb)
  o_args.set_obj(2, @JniRuntime.null_object())
  m_android_cam_open.invoke_void(mgr.as_jobject(), o_args)
  o_args.drop_locals()
  m_android_cam_open.release_args()
  @JniRuntime.keepalive(held_cb)
  @JniRuntime.check_jni() catch {
    err => {
      reader.close()
      return Err("CameraManager.openCamera failed: \{err}")
    }
  }
  if cfg.torch {
    mgr.set_torch_mode(chosen, true) catch {
      _ => ()
    }
  }
  let handle = self.next_handle
  self.next_handle += 1
  self.active_cameras[handle] = state
  Ok(handle)
}

///|
pub impl @caps_camera.CameraDriver for AndroidCameraDriver with fn destroy_preview(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::destroy_preview(self.mem, handle)
    return
  }
  if !@JniRuntime.is_android() {
    return
  }
  match self.active_cameras.get(handle) {
    Some(state) => {
      ignore(self.active_cameras.remove(handle))
      ignore(state.device_cb)
      ignore(state.session_cb)
      state.device_cb = None
      state.session_cb = None
      match state.session {
        Some(sess) =>
          m_android_cam_session_close.invoke_void_0(sess.as_jobject())
        None => ()
      }
      match state.device {
        Some(dev) => dev.close()
        None => ()
      }
      state.image_reader.close()
      if state.cfg.torch {
        match self.camera_manager() {
          Some(mgr) =>
            mgr.set_torch_mode(state.camera_id, false) catch {
              _ => ()
            }
          None => ()
        }
      }
    }
    None => ()
  }
}

///|
pub impl @caps_camera.CameraDriver for AndroidCameraDriver with fn take_photo(
  self,
  handle,
) {
  if self.headless {
    return @caps_camera.CameraDriver::take_photo(self.mem, handle)
  }
  if !@JniRuntime.is_android() {
    return Err("Android Camera2 requires Android JNI runtime")
  }
  let state = match self.active_cameras.get(handle) {
    Some(s) => s
    None => return Err("unknown camera preview handle \{handle}")
  }
  match state.last_error {
    Some(err) => return Err(err)
    None => ()
  }
  let device = match state.device {
    Some(d) => d
    None => return Err("Camera2 device is still opening; retry take_photo")
  }
  let session = match state.session {
    Some(s) => s
    None =>
      return Err(
        "Camera2 capture session is still configuring; retry take_photo",
      )
  }
  let surface = match state.image_reader.surface() {
    Some(s) => s
    None => return Err("Camera2 ImageReader surface unavailable")
  }
  // CameraDevice.TEMPLATE_STILL_CAPTURE == 2
  let req_builder = device.create_capture_request(2) catch {
    err => return Err("CameraDevice.createCaptureRequest failed: \{err}")
  }
  req_builder.add_target(surface)
  let req_obj = match
    m_android_cam_req_build.invoke_obj_0(req_builder.as_jobject()) {
    Some(r) => r
    None => return Err("CaptureRequest.Builder.build() returned null")
  }
  let c_args = m_android_cam_session_capture.borrow_args(3)
  c_args.set_obj(0, req_obj)
  c_args.set_obj(1, @JniRuntime.null_object())
  c_args.set_obj(2, @JniRuntime.null_object())
  ignore(m_android_cam_session_capture.invoke_i32(session.as_jobject(), c_args))
  m_android_cam_session_capture.release_args()
  @JniRuntime.keepalive(req_obj)
  @JniRuntime.check_jni() catch {
    err => return Err("CameraCaptureSession.capture failed: \{err}")
  }
  let img = match state.image_reader.acquire_latest_image() {
    Some(im) => im
    None =>
      return Err(
        "Camera2 JPEG frame not yet available on ImageReader; retry after sensor exposure",
      )
  }
  let width = img.width()
  let height = img.height()
  let jpeg_bytes = match img.planes() {
    Some(planes) if planes.length() > 0 =>
      match planes.get(0) {
        Some(plane) =>
          match plane.buffer() {
            Some(buf) => {
              let rem = m_android_buf_remaining.invoke_i32_0(buf.as_jobject())
              if rem > 0 {
                match @JniRuntime.JByteArray::make(rem) {
                  Some(arr) => {
                    ignore(buf.get_array_byte(arr))
                    arr.to_bytes()
                  }
                  None => b""
                }
              } else {
                b""
              }
            }
            None => b""
          }
        None => b""
      }
    _ => b""
  }
  img.close()
  if jpeg_bytes.length() == 0 {
    return Err("Camera2 ImageReader returned empty JPEG payload")
  }
  self.photo_seq += 1L
  let cache_dir = match self.resolved_context() {
    Some(ctx) => {
      let f = ctx.cache_dir()
      m_android_file_abs_path.invoke_string_0(f.as_jobject()).unwrap_or("/tmp")
    }
    None => "/tmp"
  }
  let out_path = "\{cache_dir}/caps_photo_\{handle}_\{self.photo_seq}.jpg"
  match android_fs_write_all(out_path, jpeg_bytes) {
    Err(e) => return Err("failed to persist captured JPEG to disk: \{e}")
    Ok(_) => ()
  }
  Ok({
    width,
    height,
    mime_type: "image/jpeg",
    bytes: jpeg_bytes,
    path: Some(out_path),
  })
}

///|
pub impl @caps_camera.CameraDriver for AndroidCameraDriver with fn scan_barcodes(
  self,
  handle,
) {
  if self.headless {
    @caps_camera.CameraDriver::scan_barcodes(self.mem, handle)
  } else {
    []
  }
}

///|
pub impl @caps_camera.CameraDriver for AndroidCameraDriver with fn pick_photos(
  self,
  max_count,
) {
  if self.headless {
    @caps_camera.CameraDriver::pick_photos(self.mem, max_count)
  } else {
    []
  }
}

///|
/// Launch the Android 13+ Photo Picker (`ACTION_PICK_IMAGES`) asynchronously
/// via `Activity.start_activity_for_result_callback` (zero `READ_MEDIA_IMAGES`
/// permission needed!) and return `(uri_string, bytes)` pairs.
pub fn AndroidCameraDriver::pick_photos_async(
  self : AndroidCameraDriver,
  activity : @AndroidApp.Activity,
  max_items~ : Int32 = 1,
  on_picked : (Array[(String, Bytes)]) -> Unit,
) -> Unit {
  if self.headless || !@JniRuntime.is_android() {
    on_picked([])
    return
  }
  let intent = @AndroidContent.Intent::new_string(
    "android.provider.action.PICK_IMAGES",
  )
  ignore(intent.set_type(Some("image/*")))
  if max_items > 1 {
    ignore(
      intent.put_extra_int("android.provider.extra.PICK_IMAGES_MAX", max_items),
    )
  }
  let ctx = activity.as_context()
  let sub = activity.start_activity_for_result_callback(intent, fn(code, data) {
    let picked : Array[(String, Bytes)] = []
    if code == @AndroidApp.Activity_RESULT_OK {
      match data {
        Some(res_intent) => {
          match res_intent.clip_data() {
            Some(clip) => {
              let count = clip.item_count()
              for i = 0; i < count; i = i + 1 {
                match clip.get_item_at(i) {
                  Some(item) =>
                    match item.uri() {
                      Some(uri) => {
                        let bytes = @AndroidContent.read_uri_bytes(ctx, uri) catch {
                          _ => b""
                        }
                        picked.push((uri.to_string(), bytes))
                      }
                      None => ()
                    }
                  None => ()
                }
              }
            }
            None => ()
          }
          if picked.length() == 0 {
            match res_intent.data() {
              Some(uri) => {
                let bytes = @AndroidContent.read_uri_bytes(ctx, uri) catch {
                  _ => b""
                }
                picked.push((uri.to_string(), bytes))
              }
              None => ()
            }
          }
        }
        None => ()
      }
    }
    on_picked(picked)
  })
  if sub.is_active() {
    self.photo_subs.push(sub)
  }
}
