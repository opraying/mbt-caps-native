///|
/// Platform implementation of `opraying/caps/ImageEdit` (WindowsImageEditDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsImageEditDriver {
  priv headless : Bool
  priv fallback : @caps_imageedit.MemoryImageEditDriver
}

///|
pub fn WindowsImageEditDriver::new(
  headless~ : Bool = false,
) -> WindowsImageEditDriver {
  { headless, fallback: @caps_imageedit.MemoryImageEditDriver::new(), }
}

///|
pub fn WindowsImageEditDriver::fallback(
  self : WindowsImageEditDriver,
) -> @caps_imageedit.MemoryImageEditDriver {
  self.fallback
}

///|
pub impl @caps_imageedit.ImageEditDriver for WindowsImageEditDriver with fn is_native_codec_available(
  self,
) {
  if self.headless {
    @caps_imageedit.ImageEditDriver::is_native_codec_available(self.fallback)
  } else {
    false
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for WindowsImageEditDriver with fn edit_image_file(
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
  match format {
    @caps_imageedit.ImageOutputFormat::Jpeg(_) =>
      return Err("native WIC/MF codec not bound for JPEG output")
    @caps_imageedit.ImageOutputFormat::Png => ()
  }
  if !win_desktop_supported() {
    return Err(
      "Windows file-based image editing requires a Windows desktop host",
    )
  }
  let raw = match win_fs_read_all(src_path) {
    Ok(b) => b
    Err(e) => return Err("failed to read source image \{src_path}: \{e}")
  }
  let img = match @caps_imageedit.decode_stored_rgba_png(raw) {
    Ok(v) => v
    Err(e) => return Err("native WIC/MF codec not bound: \{e}")
  }
  let edited = match @caps_imageedit.apply_image_ops(img, ops) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out_bytes = @caps_imageedit.encode_rgba_png(edited)
  match win_fs_write_all(dest_path, out_bytes) {
    Ok(_) => Ok((edited.width, edited.height))
    Err(e) => Err("failed to write edited PNG \{dest_path}: \{e}")
  }
}

///|
pub impl @caps_imageedit.ImageEditDriver for WindowsImageEditDriver with fn video_frame_thumbnail(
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
  Err("native WIC/MF codec not bound for video frame extraction")
}

// ---------------------------------------------------------------------------
// 3. WindowsAnalyticsDriver
// ---------------------------------------------------------------------------

///|
fn win_analytics_random_id() -> String {
  let crypto = WindowsCryptoDriver::new()
  let bytes = @caps_crypto.CryptoDriver::fill_random(crypto, 16) catch {
    _ => Bytes::makei(16, fn(i) { ((i * 31 + 13) & 0xFF).to_byte() })
  }
  "win-" + win_bytes_to_hex(bytes)
}

///|
fn win_analytics_state_dir(app_id : String) -> String {
  let clean_app = win_sanitize_path_component(app_id)
  if win_desktop_supported() {
    let kf : String? = Some(
      @Shlobj_core.known_folder_path(@Knownfolders.folderid_local_app_data()),
    ) catch {
      _ => None
    }
    match kf {
      Some(base) if base != "" => return win_media_join_path(base, clean_app)
      _ => ()
    }
  }
  win_local_app_data_dir(clean_app)
}

///|
/// Windows analytics driver persisting app instance ID, enabled flag, consent,
/// and user ID under `%LOCALAPPDATA%\<app_id>\analytics.json` and building GA4
/// Measurement Protocol JSON batches via `@caps_analytics.build_ga4_mp_payload_json`.
/// Uses `MemoryAnalyticsDriver` ONLY when `headless == true`.
