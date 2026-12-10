///|
/// Platform implementation of `opraying/caps/Vision` (AndroidVisionDriver).
/// Uses built-in `android.graphics.BitmapFactory` + `android.media.FaceDetector`
/// for on-device face detection, and probes ML Kit BarcodeScanning honestly
/// without ever fabricating barcode or OCR results.

///|
let f_android_bitmap_config_rgb565 : @JniRuntime.FieldCell = @JniRuntime.FieldCell::make(
  b"android/graphics/Bitmap$Config", b"RGB_565", b"Landroid/graphics/Bitmap$Config;",
  true,
)

///|
let m_android_bitmap_copy : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/graphics/Bitmap", b"copy", b"(Landroid/graphics/Bitmap$Config;Z)Landroid/graphics/Bitmap;",
  false,
)

///|
let m_android_bitmap_recycle : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/graphics/Bitmap", b"recycle", b"()V", false,
)

///|
let m_android_array_new_instance : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/lang/reflect/Array", b"newInstance", b"(Ljava/lang/Class;I)Ljava/lang/Object;",
  true,
)

///|
let m_android_array_get : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"java/lang/reflect/Array", b"get", b"(Ljava/lang/Object;I)Ljava/lang/Object;",
  true,
)

///|
let m_android_face_detector_find : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/media/FaceDetector", b"findFaces", b"(Landroid/graphics/Bitmap;[Landroid/media/FaceDetector$Face;)I",
  false,
)

///|
let m_android_face_midpoint : @JniRuntime.MemberCell = @JniRuntime.MemberCell::make(
  b"android/media/FaceDetector$Face", b"getMidPoint", b"(Landroid/graphics/PointF;)V",
  false,
)

///|
pub struct AndroidVisionDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_vision.MemoryVisionDriver
}

///|
pub fn AndroidVisionDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidVisionDriver {
  {
    headless,
    context,
    mem: @caps_vision.MemoryVisionDriver::new(supported=true),
  }
}

///|
pub fn AndroidVisionDriver::queue_analysis(
  self : AndroidVisionDriver,
  analysis : @caps_vision.VisionAnalysis,
) -> Unit {
  self.mem.queue_analysis(analysis)
}

///|
pub impl @caps_vision.VisionDriver for AndroidVisionDriver with fn is_supported(
  self,
) {
  if self.headless {
    @caps_vision.VisionDriver::is_supported(self.mem)
  } else {
    @JniRuntime.is_android()
  }
}

///|
pub impl @caps_vision.VisionDriver for AndroidVisionDriver with fn analyze_image(
  self,
  image_bytes,
  mime_type,
) {
  if self.headless {
    return @caps_vision.VisionDriver::analyze_image(
      self.mem,
      image_bytes,
      mime_type,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android Vision requires Android JNI runtime")
  }
  if image_bytes.length() == 0 {
    return Err("image_bytes must not be empty")
  }
  let jbytes = match @JniRuntime.JByteArray::from_bytes(image_bytes) {
    Some(arr) => arr
    None => return Err("failed to allocate JNI byte array for Vision decode")
  }
  let decoded = match
    @AndroidGraphics.BitmapFactory::decode_byte_array(
      jbytes,
      0,
      image_bytes.length(),
    ) {
    Some(bmp) => bmp
    None => return Err("BitmapFactory failed to decode image (\{mime_type})")
  }
  let width = decoded.width()
  let height = decoded.height()
  if width <= 0 || height <= 0 {
    m_android_bitmap_recycle.invoke_void_0(decoded.as_jobject())
    return Err("decoded image has non-positive dimensions")
  }
  // FaceDetector requires RGB_565; copy decoded bitmap into RGB_565.
  let rgb565_cfg = match f_android_bitmap_config_rgb565.get_static_obj() {
    Some(cfg) => cfg
    None => {
      m_android_bitmap_recycle.invoke_void_0(decoded.as_jobject())
      return Err("Bitmap.Config.RGB_565 unavailable")
    }
  }
  let copy_args = m_android_bitmap_copy.borrow_args(2)
  copy_args.set_obj(0, rgb565_cfg)
  copy_args.set_bool(1, false)
  let rgb_obj_opt = m_android_bitmap_copy.invoke_obj(
    decoded.as_jobject(),
    copy_args,
  )
  m_android_bitmap_copy.release_args()
  @JniRuntime.keepalive(rgb565_cfg)
  m_android_bitmap_recycle.invoke_void_0(decoded.as_jobject())
  let rgb_obj = match rgb_obj_opt {
    Some(o) => o
    None => return Err("Bitmap.copy(RGB_565) returned null")
  }
  let max_faces = 16
  let face_cls = match
    @JniRuntime.cached_class(b"android/media/FaceDetector$Face") {
    Some(c) => c
    None => {
      m_android_bitmap_recycle.invoke_void_0(rgb_obj)
      return Err("android.media.FaceDetector$Face class unavailable")
    }
  }
  let arr_args = m_android_array_new_instance.borrow_args(2)
  arr_args.set_obj(0, face_cls)
  arr_args.set_i32(1, max_faces)
  let faces_arr_opt = m_android_array_new_instance.invoke_static_obj(arr_args)
  m_android_array_new_instance.release_args()
  @JniRuntime.keepalive(face_cls)
  let faces_arr = match faces_arr_opt {
    Some(a) => a
    None => {
      m_android_bitmap_recycle.invoke_void_0(rgb_obj)
      return Err("failed to allocate FaceDetector.Face[] array")
    }
  }
  let detector = @AndroidMedia.FaceDetector::new(width, height, max_faces)
  let find_args = m_android_face_detector_find.borrow_args(2)
  find_args.set_obj(0, rgb_obj)
  find_args.set_obj(1, faces_arr)
  let count = m_android_face_detector_find.invoke_i32(
    detector.as_jobject(),
    find_args,
  )
  m_android_face_detector_find.release_args()
  @JniRuntime.keepalive(rgb_obj)
  @JniRuntime.keepalive(faces_arr)
  m_android_bitmap_recycle.invoke_void_0(rgb_obj)
  @JniRuntime.check_jni() catch {
    err => return Err("Android FaceDetector.findFaces failed: \{err}")
  }
  let faces : Array[@caps_vision.DetectedFace] = []
  let w_d = width.to_double()
  let h_d = height.to_double()
  let midpoint = @AndroidGraphics.PointF::new()
  for i = 0; i < count; i = i + 1 {
    let get_args = m_android_array_get.borrow_args(2)
    get_args.set_obj(0, faces_arr)
    get_args.set_i32(1, i)
    let elem = m_android_array_get.invoke_static_obj(get_args)
    m_android_array_get.release_args()
    match elem {
      Some(face_obj) => {
        let face = @AndroidMedia.FaceDetector_Face::from_jobject(face_obj)
        let mp_args = m_android_face_midpoint.borrow_args(1)
        let held_mp = midpoint.as_jobject()
        mp_args.set_obj(0, held_mp)
        m_android_face_midpoint.invoke_void(face_obj, mp_args)
        m_android_face_midpoint.release_args()
        @JniRuntime.keepalive(held_mp)
        let cx = midpoint.get_x().to_double()
        let cy = midpoint.get_y().to_double()
        let eye_dist = face.eyes_distance().to_double()
        let box_w = eye_dist * 2.2
        let box_h = eye_dist * 2.6
        let nx = (cx - box_w * 0.5) / w_d
        let ny = (cy - box_h * 0.5) / h_d
        let nw = box_w / w_d
        let nh = box_h / h_d
        let roll_deg = face.pose(2).to_double() // EULER_Z
        let yaw_deg = face.pose(1).to_double() // EULER_Y
        faces.push({
          bounds: @caps_vision.VisionRect::new(nx, ny, nw, nh),
          roll_deg,
          yaw_deg,
        })
      }
      None => ()
    }
  }
  Ok({ barcodes: [], text_blocks: [], faces, })
}

///|
pub impl @caps_vision.VisionDriver for AndroidVisionDriver with fn scan_barcodes(
  self,
  image_bytes,
  symbologies,
) {
  if self.headless {
    return @caps_vision.VisionDriver::scan_barcodes(
      self.mem,
      image_bytes,
      symbologies,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android barcode scanning requires Android JNI runtime")
  }
  if image_bytes.length() == 0 {
    return Err("image_bytes must not be empty")
  }
  match
    @JniRuntime.cached_class(b"com/google/mlkit/vision/barcode/BarcodeScanning") {
    None =>
      Err(
        "Android barcode scanning requires com.google.mlkit:barcode-scanning on classpath",
      )
    Some(_) =>
      Err(
        "Android ML Kit BarcodeScanning async Task bridge is not bound in native JNI mode",
      )
  }
}
