///|
/// Platform implementation of `opraying/caps/ImageEdit` (WatchOsImageEditDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsImageEditDriver {
  _unused : Unit
}

///|
pub fn WatchOsImageEditDriver::new() -> WatchOsImageEditDriver {
  { _unused: (), }
}

///|
pub impl @caps_imageedit.ImageEditDriver for WatchOsImageEditDriver with fn is_native_codec_available(
  _self,
) {
  true
}

///|
pub impl @caps_imageedit.ImageEditDriver for WatchOsImageEditDriver with fn edit_image_file(
  _self,
  src_path,
  dst_path,
  ops,
  format,
) {
  let src_url = @Foundation.NSURL::file_url_with_path(src_path)
  let raw_bytes = match @Foundation.NSData::data_with_contents_of_url(src_url) {
    Some(d) => d.to_bytes()
    None => return Err("Failed to read source image file: \{src_path}")
  }
  let img = match
    @ImageIO.cg_image_source_decode_rgba(
      raw_bytes,
      max_side=0,
      premultiplied=false,
      srgb=true,
    ) {
    Some((w, h, rgba)) =>
      match @caps_imageedit.RgbaImage::new(w, h, rgba) {
        Ok(i) => i
        Err(e) => return Err(e)
      }
    None =>
      match @caps_imageedit.decode_stored_rgba_png(raw_bytes) {
        Ok(i) => i
        Err(_) => return Err("ImageIO failed to decode image: \{src_path}")
      }
  }
  let edited = match @caps_imageedit.apply_image_ops(img, ops) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let encoded = match watchos_encode_rgba_with_imageio(edited, format) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let dst_url = @Foundation.NSURL::file_url_with_path(dst_path)
  if !@Foundation.NSData::from_bytes(encoded).write_to_url_atomically(
      dst_url, true,
    ) {
    return Err("Failed to write edited image to: \{dst_path}")
  }
  Ok((edited.width, edited.height))
}

///|
pub impl @caps_imageedit.ImageEditDriver for WatchOsImageEditDriver with fn video_frame_thumbnail(
  _self,
  _video_path,
  _time_sec,
  _max_size,
) {
  Err(
    "watchOS does not include AVPlayerViewController/video thumbnail extraction",
  )
}

// ============================================================================
// 16. Media: Honest Unsupported WebView & Video Drivers on watchOS
// ============================================================================

///|
