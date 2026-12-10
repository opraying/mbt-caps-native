///|
/// Platform implementation of `opraying/caps/ImageEdit` (AndroidImageEditDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidImageEditDriver {
  headless : Bool
  priv mem : @caps_imageedit.MemoryImageEditDriver
}

///|
pub fn AndroidImageEditDriver::new(
  headless~ : Bool = false,
) -> AndroidImageEditDriver {
  { headless, mem: @caps_imageedit.MemoryImageEditDriver::new(available=true), }
}

///|
/// Seeds an in-memory RGBA image for headless host tests.
pub fn AndroidImageEditDriver::seed_headless_image(
  self : AndroidImageEditDriver,
  path : String,
  img : @caps_imageedit.RgbaImage,
) -> Unit {
  if self.headless {
    self.mem.seed_image(path, img)
  }
}

///|
/// Seeds an in-memory video frame for headless host tests.
pub fn AndroidImageEditDriver::seed_headless_video_frame(
  self : AndroidImageEditDriver,
  path : String,
  img : @caps_imageedit.RgbaImage,
) -> Unit {
  if self.headless {
    self.mem.seed_video_frame(path, img)
  }
}

///|
/// Reads a processed image in headless mode for host tests.
pub fn AndroidImageEditDriver::read_headless_image(
  self : AndroidImageEditDriver,
  path : String,
) -> @caps_imageedit.RgbaImage? {
  if self.headless {
    self.mem.read_image(path)
  } else {
    None
  }
}

///|
fn mg_bitmap_to_rgba(
  bmp : @AndroidGraphics.Bitmap,
) -> Result[@caps_imageedit.RgbaImage, String] {
  let w = bmp.width()
  let h = bmp.height()
  if w <= 0 || h <= 0 {
    return Err("Invalid Bitmap dimensions \{w}x\{h}")
  }
  let count = w * h
  let jints = match @JniRuntime.JIntArray::make(count) {
    Some(a) => a
    None => return Err("Failed to allocate JIntArray for Bitmap pixels")
  }
  bmp.get_pixels(jints, 0, w, 0, 0, w, h)
  @JniRuntime.check_jni() catch {
    err => return Err("Bitmap.getPixels failed: \{err}")
  }
  let argb = jints.to_array()
  let rgba = FixedArray::make(count * 4, b'\x00')
  for i = 0; i < count; i = i + 1 {
    let px = argb[i]
    let a = ((px >> 24) & 0xFF).to_byte()
    let r = ((px >> 16) & 0xFF).to_byte()
    let g = ((px >> 8) & 0xFF).to_byte()
    let b = (px & 0xFF).to_byte()
    let off = i * 4
    rgba[off] = r
    rgba[off + 1] = g
    rgba[off + 2] = b
    rgba[off + 3] = a
  }
  @caps_imageedit.RgbaImage::new(w, h, Bytes::from_array(rgba))
}

///|
fn mg_rgba_to_bitmap(
  img : @caps_imageedit.RgbaImage,
) -> Result[@AndroidGraphics.Bitmap, String] {
  let count = img.width * img.height
  let argb = FixedArray::make(count, 0)
  for i = 0; i < count; i = i + 1 {
    let off = i * 4
    let r = img.pixels[off].to_int() & 0xFF
    let g = img.pixels[off + 1].to_int() & 0xFF
    let b = img.pixels[off + 2].to_int() & 0xFF
    let a = img.pixels[off + 3].to_int() & 0xFF
    argb[i] = (a << 24) | (r << 16) | (g << 8) | b
  }
  let jints = match @JniRuntime.JIntArray::from_array(argb) {
    Some(a) => a
    None => return Err("Failed to create JIntArray for Bitmap")
  }
  let bmp = @AndroidGraphics.Bitmap::create_bitmap_array_int_int_int_config(
    jints,
    img.width,
    img.height,
    @AndroidGraphics.Bitmap_Config::get_argb_8888(),
  )
  @JniRuntime.check_jni() catch {
    err => return Err("Bitmap.createBitmap failed: \{err}")
  }
  Ok(bmp)
}

///|
fn mg_apply_native_bitmap_op(
  bmp : @AndroidGraphics.Bitmap,
  op : @caps_imageedit.ImageEditOp,
) -> Result[@AndroidGraphics.Bitmap, String] {
  let w = bmp.width()
  let h = bmp.height()
  match op {
    @caps_imageedit.ImageEditOp::Crop(x, y, cw, ch) => {
      if x < 0 || y < 0 || cw <= 0 || ch <= 0 || x + cw > w || y + ch > h {
        return Err("Crop rect (\{x},\{y},\{cw},\{ch}) out of bounds \{w}x\{h}")
      }
      let out = @AndroidGraphics.Bitmap::create_bitmap_int_int_int_int(
        bmp, x, y, cw, ch,
      )
      Ok(out)
    }
    @caps_imageedit.ImageEditOp::Resize(nw, nh) => {
      if nw <= 0 || nh <= 0 {
        return Err("Resize dimensions must be positive, got \{nw}x\{nh}")
      }
      let out = @AndroidGraphics.Bitmap::create_scaled_bitmap(bmp, nw, nh, true)
      Ok(out)
    }
    @caps_imageedit.ImageEditOp::Rotate90(turns) => {
      let norm = (turns % 4 + 4) % 4
      if norm == 0 {
        return Ok(@AndroidGraphics.Bitmap::create_bitmap(bmp))
      }
      let matrix = @AndroidGraphics.Matrix::new()
      ignore(matrix.post_rotate(Float::from_double((norm * 90).to_double())))
      let out = @AndroidGraphics.Bitmap::create_bitmap_int_int_int_int_matrix_bool(
        bmp,
        0,
        0,
        w,
        h,
        Some(matrix),
        true,
      )
      Ok(out)
    }
    @caps_imageedit.ImageEditOp::Flip(horiz, vert) => {
      if !horiz && !vert {
        return Ok(@AndroidGraphics.Bitmap::create_bitmap(bmp))
      }
      let matrix = @AndroidGraphics.Matrix::new()
      let sx : Float = if horiz { -1.0 } else { 1.0 }
      let sy : Float = if vert { -1.0 } else { 1.0 }
      ignore(matrix.post_scale(sx, sy))
      let out = @AndroidGraphics.Bitmap::create_bitmap_int_int_int_int_matrix_bool(
        bmp,
        0,
        0,
        w,
        h,
        Some(matrix),
        true,
      )
      Ok(out)
    }
    @caps_imageedit.ImageEditOp::ExifOrient(_)
    | @caps_imageedit.ImageEditOp::Pixelate(_, _, _, _, _)
    | @caps_imageedit.ImageEditOp::FillRect(_, _, _, _, _, _, _, _) =>
      match mg_bitmap_to_rgba(bmp) {
        Err(e) => Err(e)
        Ok(rgba) =>
          match @caps_imageedit.apply_image_ops(rgba, [op]) {
            Err(e) => Err(e)
            Ok(edited) => mg_rgba_to_bitmap(edited)
          }
      }
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for AndroidImageEditDriver with fn is_native_codec_available(
  self,
) {
  if self.headless {
    return @caps_imageedit.ImageEditDriver::is_native_codec_available(self.mem)
  }
  @JniRuntime.is_android()
}

///|
pub impl @caps_imageedit.ImageEditDriver for AndroidImageEditDriver with fn edit_image_file(
  self,
  src_path,
  dst_path,
  ops,
  format,
) {
  if self.headless {
    return @caps_imageedit.ImageEditDriver::edit_image_file(
      self.mem,
      src_path,
      dst_path,
      ops,
      format,
    )
  }
  if !@JniRuntime.is_android() {
    return Err("Android BitmapFactory/Bitmap codec requires Android runtime")
  }
  let mut cur = match @AndroidGraphics.BitmapFactory::decode_file(src_path) {
    Some(b) => b
    None => return Err("BitmapFactory.decodeFile returned null for \{src_path}")
  }
  for op in ops {
    match mg_apply_native_bitmap_op(cur, op) {
      Ok(next) => {
        if next != cur {
          cur.recycle()
        }
        cur = next
      }
      Err(e) => {
        cur.recycle()
        return Err(e)
      }
    }
  }
  let out_w = cur.width()
  let out_h = cur.height()
  let encoded : Bytes? = match format {
    @caps_imageedit.ImageOutputFormat::Png =>
      match android_bitmap_to_png_bytes(cur) {
        Some(b) => Some(b)
        None =>
          match mg_bitmap_to_rgba(cur) {
            Ok(rgba) => Some(@caps_imageedit.encode_rgba_png(rgba))
            Err(_) => None
          }
      }
    @caps_imageedit.ImageOutputFormat::Jpeg(q) =>
      android_bitmap_to_jpeg_bytes(cur, q)
  }
  cur.recycle()
  match encoded {
    None => Err("Bitmap.compress failed for output \{dst_path}")
    Some(bytes) =>
      match mg_write_bytes_to_file(dst_path, bytes) {
        Ok(_) => Ok((out_w, out_h))
        Err(e) => Err(e)
      }
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for AndroidImageEditDriver with fn video_frame_thumbnail(
  self,
  video_path,
  time_sec,
  max_size,
) {
  if self.headless {
    return @caps_imageedit.ImageEditDriver::video_frame_thumbnail(
      self.mem,
      video_path,
      time_sec,
      max_size,
    )
  }
  android_extract_video_frame_png_native(
    video_path,
    time_sec,
    [],
    Some(max_size),
  )
}

// ============================================================================
// 3. AndroidAnalyticsDriver (`SharedPreferences` + GA4 Measurement Protocol)
// ============================================================================

///|
