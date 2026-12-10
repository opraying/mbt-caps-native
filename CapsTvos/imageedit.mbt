///|
/// Platform implementation of `opraying/caps/ImageEdit` (TvOsImageEditDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsImageEditDriver {
  priv mem : @caps_imageedit.MemoryImageEditDriver?
}

///|
pub fn TvOsImageEditDriver::new(
  headless~ : Bool = false,
) -> TvOsImageEditDriver {
  let mem = if headless {
    Some(@caps_imageedit.MemoryImageEditDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_imageedit.ImageEditDriver for TvOsImageEditDriver with fn is_native_codec_available(
  self,
) {
  match self.mem {
    Some(m) => @caps_imageedit.ImageEditDriver::is_native_codec_available(m)
    None => true
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for TvOsImageEditDriver with fn edit_image_file(
  self,
  src_path,
  dst_path,
  ops,
  format,
) {
  match self.mem {
    Some(m) =>
      return @caps_imageedit.ImageEditDriver::edit_image_file(
        m, src_path, dst_path, ops, format,
      )
    None => ()
  }
  let src_url = @Foundation.NSURL::file_url_with_path(src_path)
  let raw_bytes = match @Foundation.NSData::data_with_contents_of_url(src_url) {
    Some(d) => d.to_bytes()
    None => return Err("Failed to read source image file: \{src_path}")
  }
  let (w, h, rgba) = match
    @ImageIO.cg_image_source_decode_rgba(
      raw_bytes,
      max_side=0,
      premultiplied=false,
      srgb=true,
    ) {
    Some(decoded) => decoded
    None => return Err("ImageIO failed to decode image: \{src_path}")
  }
  let img = match @caps_imageedit.RgbaImage::new(w, h, rgba) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let edited = match @caps_imageedit.apply_image_ops(img, ops) {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let encoded = match tvos_encode_rgba_with_imageio(edited, format) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let resolved_dst = tvos_resolve_caches_path(dst_path)
  let dst_url = @Foundation.NSURL::file_url_with_path(resolved_dst)
  if !@Foundation.NSData::from_bytes(encoded).write_to_url_atomically(
      dst_url, true,
    ) {
    return Err("Failed to write edited image to: \{resolved_dst}")
  }
  Ok((edited.width, edited.height))
}

///|
pub impl @caps_imageedit.ImageEditDriver for TvOsImageEditDriver with fn video_frame_thumbnail(
  self,
  video_path,
  time_sec,
  max_size,
) {
  match self.mem {
    Some(m) =>
      return @caps_imageedit.ImageEditDriver::video_frame_thumbnail(
        m, video_path, time_sec, max_size,
      )
    None => ()
  }
  if time_sec.is_nan() || time_sec.is_inf() || time_sec < 0.0 {
    return Err("Invalid thumbnail timestamp: \{time_sec}")
  }
  let ns_url = match tvos_av_url_from_src(video_path) {
    Some(u) => u
    None => return Err("Invalid video path/URL: \{video_path}")
  }
  let asset = @AVFoundation.AVURLAsset::url_asset_with_url(ns_url).as_avasset()
  let gen = @AVFoundation.AVAssetImageGenerator::asset_image_generator_with_asset(
    asset,
  )
  gen.set_applies_preferred_track_transform(true)
  if max_size > 0 {
    gen.set_maximum_size(
      @CoreFoundation.CGSize::new(max_size.to_double(), max_size.to_double()),
    )
  }
  let ms = (time_sec * 1000.0).to_int64()
  let (cg_img, _actual) = gen.copy_cg_image_at_time_actual_time(
    @CoreMedia.CMTime::new(ms, 1000),
  ) catch {
    err => return Err(err.to_string())
  }
  defer @CoreGraphics.cg_image_release(Some(cg_img))
  match @ImageIO.cg_image_encode_to_bytes(cg_img, "public.png") {
    Some(png) => Ok(png)
    None => Err("ImageIO failed to encode video frame thumbnail PNG")
  }
}

// ============================================================================
// 11. TvOsSpeechDriver (`AVFAudio` TTS; STT -> Unavailable)
// ============================================================================

///|

///|
fn tvos_av_url_from_src(src : String) -> @Foundation.NSURL? {
  if src.has_prefix("/") {
    Some(@Foundation.NSURL::file_url_with_path(src))
  } else {
    @Foundation.NSURL::url_with_string(src)
  }
}
