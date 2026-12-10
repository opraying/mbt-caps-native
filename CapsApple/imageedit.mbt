///|
/// Shared Apple-family implementation of `opraying/caps/ImageEdit`.
/// iOS and macOS construct this type from a thin adapter; the public
/// platform identity stays `ios` / `macos` (not this module's name).
pub struct AppleImageEditDriver {
  headless : Bool
  mem : @caps_imageedit.MemoryImageEditDriver
  fb : &@caps_imageedit.ImageEditDriver
}

///|
pub fn AppleImageEditDriver::new(
  headless~ : Bool = false,
) -> AppleImageEditDriver {
  let mem = @caps_imageedit.MemoryImageEditDriver::new()
  { headless, mem, fb: mem, }
}

///|
pub fn AppleImageEditDriver::fallback(
  self : AppleImageEditDriver,
) -> @caps_imageedit.MemoryImageEditDriver {
  self.mem
}

///|
fn apple_encode_cg_jpeg(
  image : @CoreGraphics.CGImage,
  quality : Int32,
) -> Bytes? {
  let q_clamped = if quality < 1 {
    1
  } else if quality > 100 {
    100
  } else {
    quality
  }
  let q_f = q_clamped.to_double() / 100.0
  let mut_data = match @CoreFoundation.cf_data_create_mutable(0L) {
    Some(d) => d
    None => return None
  }
  let uti_cf = match @CoreFoundation.cfstring_from_string("public.jpeg") {
    Some(s) => s
    None => return None
  }
  let props_opt = match
    (
      @ImageIO.k_cg_image_destination_lossy_compression_quality(),
      @CoreFoundation.cf_number_f64(q_f),
    ) {
    (Some(k), Some(n)) =>
      @CoreFoundation.cf_dictionary_from_pairs([(k, n.as_cftype())])
    _ => None
  }
  mut_data.with_raw(fn(md) {
    let dest = match
      uti_cf.with_raw(fn(u) {
        @ImageIO.cg_image_destination_create_with_data(md, u, 1UL, None)
      }) {
      Some(d) => d
      None => return None
    }
    let ok = dest.with_raw(fn(d) {
      match props_opt {
        Some(p) =>
          p.with_raw(fn(raw_p) {
            @ImageIO.cg_image_destination_add_image(d, image, Some(raw_p))
          })
        None => @ImageIO.cg_image_destination_add_image(d, image, None)
      }
      @ImageIO.cg_image_destination_finalize(d)
    })
    if ok {
      Some(@CoreFoundation.cf_data_to_bytes(md))
    } else {
      None
    }
  })
}

///|
fn apple_encode_rgba_with_imageio(
  img : @caps_imageedit.RgbaImage,
  format : @caps_imageedit.ImageOutputFormat,
) -> Result[Bytes, String] {
  match format {
    @caps_imageedit.ImageOutputFormat::Png =>
      match
        @CoreGraphics.CGImage::create_rgba8_zero_copy(
          img.width,
          img.height,
          img.pixels,
          premultiplied=false,
          srgb=true,
        ) {
        Some(cg) =>
          match
            cg.with_raw(fn(raw) {
              @ImageIO.cg_image_encode_to_bytes(raw, "public.png")
            }) {
            Some(bytes) => Ok(bytes)
            None => Ok(@caps_imageedit.encode_rgba_png(img))
          }
        None => Ok(@caps_imageedit.encode_rgba_png(img))
      }
    @caps_imageedit.ImageOutputFormat::Jpeg(quality) =>
      match
        @CoreGraphics.CGImage::create_rgba8_zero_copy(
          img.width,
          img.height,
          img.pixels,
          premultiplied=false,
          srgb=true,
        ) {
        Some(cg) =>
          match cg.with_raw(fn(raw) { apple_encode_cg_jpeg(raw, quality) }) {
            Some(bytes) => Ok(bytes)
            None => Err("ImageIO JPEG encoding failed")
          }
        None => Err("CoreGraphics failed to create CGImage for JPEG encoding")
      }
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for AppleImageEditDriver with fn is_native_codec_available(
  self,
) {
  if self.headless {
    self.fb.is_native_codec_available()
  } else {
    true
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for AppleImageEditDriver with fn edit_image_file(
  self,
  src_path,
  dst_path,
  ops,
  format,
) {
  if self.headless {
    return self.fb.edit_image_file(src_path, dst_path, ops, format)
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
  let encoded = match apple_encode_rgba_with_imageio(edited, format) {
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
pub impl @caps_imageedit.ImageEditDriver for AppleImageEditDriver with fn video_frame_thumbnail(
  self,
  video_path,
  time_sec,
  max_size,
) {
  if self.headless {
    return self.fb.video_frame_thumbnail(video_path, time_sec, max_size)
  }
  if time_sec.is_nan() || time_sec.is_inf() || time_sec < 0.0 {
    return Err("Invalid thumbnail timestamp: \{time_sec}")
  }
  let ns_url = match apple_av_url_from_src(video_path) {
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
// 3. Analytics (`NSUserDefaults`-backed app instance ID, consent & GA4 queue)
// ============================================================================

///|
