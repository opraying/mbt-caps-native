///|
/// Platform implementation of `opraying/caps/ImageEdit` (LinuxImageEditDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxImageEditDriver {
  priv headless : Bool
  priv fallback : @caps_imageedit.MemoryImageEditDriver
}

///|
pub fn LinuxImageEditDriver::new(
  headless~ : Bool = false,
) -> LinuxImageEditDriver {
  { headless, fallback: @caps_imageedit.MemoryImageEditDriver::new(), }
}

///|
pub fn LinuxImageEditDriver::fallback(
  self : LinuxImageEditDriver,
) -> @caps_imageedit.MemoryImageEditDriver {
  self.fallback
}

///|
pub impl @caps_imageedit.ImageEditDriver for LinuxImageEditDriver with fn is_native_codec_available(
  self,
) {
  if self.headless {
    @caps_imageedit.ImageEditDriver::is_native_codec_available(self.fallback)
  } else {
    linux_ecosystem_native_host()
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for LinuxImageEditDriver with fn edit_image_file(
  self,
  src_path,
  dest_path,
  ops,
  format,
) {
  if self.headless {
    return @caps_imageedit.ImageEditDriver::edit_image_file(
      self.fallback,
      src_path,
      dest_path,
      ops,
      format,
    )
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux GdkPixbuf image editing requires a Linux host")
  }
  let mut pb = @GdkPixbuf.Pixbuf::new_from_file(src_path) catch {
    err => return Err("GdkPixbuf::new_from_file failed: \{err}")
  }
  for op in ops {
    match op {
      @caps_imageedit.ImageEditOp::Crop(x, y, w, h) => {
        let cur_w = @GdkPixbuf.IsPixbuf::width(pb)
        let cur_h = @GdkPixbuf.IsPixbuf::height(pb)
        if x < 0 || y < 0 || w <= 0 || h <= 0 || x + w > cur_w || y + h > cur_h {
          return Err(
            "crop rect (\{x},\{y},\{w},\{h}) out of bounds (\{cur_w}x\{cur_h})",
          )
        }
        pb = @GdkPixbuf.IsPixbuf::new_subpixbuf(pb, x, y, w, h)
      }
      @caps_imageedit.ImageEditOp::Resize(w, h) => {
        if w <= 0 || h <= 0 {
          return Err("resize dimensions must be > 0, got \{w}x\{h}")
        }
        pb = match
          @GdkPixbuf.IsPixbuf::scale_simple(
            pb,
            w,
            h,
            @GdkPixbuf.InterpType::Bilinear,
          ) {
          Some(scaled) => scaled
          None => return Err("GdkPixbuf::scale_simple returned NULL")
        }
      }
      @caps_imageedit.ImageEditOp::Rotate90(turns) => {
        let norm = (turns % 4 + 4) % 4
        let rot = match norm {
          1 => @GdkPixbuf.PixbufRotation::Clockwise
          2 => @GdkPixbuf.PixbufRotation::Upsidedown
          3 => @GdkPixbuf.PixbufRotation::Counterclockwise
          _ => @GdkPixbuf.PixbufRotation::None
        }
        if rot != @GdkPixbuf.PixbufRotation::None {
          pb = match @GdkPixbuf.IsPixbuf::rotate_simple(pb, rot) {
            Some(r) => r
            None => return Err("GdkPixbuf::rotate_simple returned NULL")
          }
        }
      }
      @caps_imageedit.ImageEditOp::Flip(horiz, vert) => {
        if horiz {
          pb = match @GdkPixbuf.IsPixbuf::flip(pb, true) {
            Some(f) => f
            None => return Err("GdkPixbuf::flip(horizontal) returned NULL")
          }
        }
        if vert {
          pb = match @GdkPixbuf.IsPixbuf::flip(pb, false) {
            Some(f) => f
            None => return Err("GdkPixbuf::flip(vertical) returned NULL")
          }
        }
      }
      @caps_imageedit.ImageEditOp::ExifOrient(_)
      | @caps_imageedit.ImageEditOp::Pixelate(_, _, _, _, _)
      | @caps_imageedit.ImageEditOp::FillRect(_, _, _, _, _, _, _, _) => {
        let rgba = match lin_pixbuf_to_rgba_image(pb) {
          Ok(img) => img
          Err(e) => return Err(e)
        }
        let edited = match @caps_imageedit.apply_image_ops(rgba, [op]) {
          Ok(img) => img
          Err(e) => return Err(e)
        }
        pb = @GdkPixbuf.Pixbuf::new_from_bytes(
          edited.pixels,
          @GdkPixbuf.Colorspace::Rgb,
          true,
          8,
          edited.width,
          edited.height,
          edited.width * 4,
        )
      }
    }
  }
  let out_w = @GdkPixbuf.IsPixbuf::width(pb)
  let out_h = @GdkPixbuf.IsPixbuf::height(pb)
  match format {
    @caps_imageedit.ImageOutputFormat::Png => {
      let ok = @GdkPixbuf.IsPixbuf::savev(pb, dest_path, "png") catch {
        _ => false
      }
      if !ok {
        let rgba = match lin_pixbuf_to_rgba_image(pb) {
          Ok(img) => img
          Err(e) => return Err(e)
        }
        let png_bytes = @caps_imageedit.encode_rgba_png(rgba)
        let wrote = @GLib.file_set_contents(dest_path, png_bytes) catch {
          err => return Err("failed to write PNG output \{dest_path}: \{err}")
        }
        if !wrote {
          return Err("failed to save PNG output to \{dest_path}")
        }
      }
      Ok((out_w, out_h))
    }
    @caps_imageedit.ImageOutputFormat::Jpeg(q) => {
      let clamped_q = if q < 1 { 1 } else if q > 100 { 100 } else { q }
      let ok = @GdkPixbuf.IsPixbuf::savev(
        pb,
        dest_path,
        "jpeg",
        option_keys=["quality"],
        option_values=["\{clamped_q}"],
      ) catch {
        err => return Err("GdkPixbuf::savev(jpeg) failed: \{err}")
      }
      if ok {
        Ok((out_w, out_h))
      } else {
        Err("GdkPixbuf::savev(jpeg) returned false")
      }
    }
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for LinuxImageEditDriver with fn video_frame_thumbnail(
  self,
  video_path,
  time_sec,
  max_size,
) {
  if self.headless {
    return @caps_imageedit.ImageEditDriver::video_frame_thumbnail(
      self.fallback,
      video_path,
      time_sec,
      max_size,
    )
  }
  ignore(video_path)
  ignore(time_sec)
  ignore(max_size)
  Err("video frame extraction requires GStreamer thumbnailer")
}

// ---------------------------------------------------------------------------
// 3. LinuxAnalyticsDriver
// ---------------------------------------------------------------------------

///|
fn lin_analytics_random_id() -> String {
  let crypto = LinuxCryptoDriver::new()
  let bytes = @caps_crypto.CryptoDriver::fill_random(crypto, 16) catch {
    _ => Bytes::makei(16, fn(i) { ((i * 29 + 3) & 0xFF).to_byte() })
  }
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  sb.write_string("lin-")
  for i = 0; i < bytes.length(); i = i + 1 {
    let v = bytes[i].to_int()
    let hi = (v >> 4) & 0xF
    let lo = v & 0xF
    sb.write_char(hex[hi].to_int().unsafe_to_char())
    sb.write_char(hex[lo].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Linux analytics driver with XDG state JSON persistence (`$XDG_STATE_HOME/<app>/analytics.json`)
/// and GA4 Measurement Protocol batch JSON builder.
/// Uses `MemoryAnalyticsDriver` ONLY when `headless == true`.
