///|
/// Shared Apple-family helpers used by the macOS, iOS, watchOS, tvOS and
/// visionOS drivers. This package is an implementation module,
/// not a public platform identity (`ios` / `macos` / `watchos` / `tvos` /
/// `visionos` stay the platform names).

///|
let apple_class_seq : Ref[Int32] = { val: 0, }

///|
pub fn apple_next_class_name(prefix : String) -> String {
  apple_class_seq.val += 1
  "\{prefix}_\{apple_class_seq.val}"
}

///|
pub fn apple_vision_rect_from_cg(
  rect : @CoreFoundation.CGRect,
) -> @caps_vision.VisionRect {
  @caps_vision.VisionRect::new(
    rect.origin.x,
    rect.origin.y,
    rect.size.width,
    rect.size.height,
  )
}

///|
pub fn apple_vision_symbology(raw : String) -> @caps_vision.BarcodeSymbology {
  let lower = raw.to_lower()
  if lower.contains("qr") {
    @caps_vision.BarcodeSymbology::Qr
  } else if lower.contains("ean13") {
    @caps_vision.BarcodeSymbology::Ean13
  } else if lower.contains("ean8") {
    @caps_vision.BarcodeSymbology::Ean8
  } else if lower.contains("upce") || lower.contains("upca") {
    @caps_vision.BarcodeSymbology::UpcA
  } else if lower.contains("code128") {
    @caps_vision.BarcodeSymbology::Code128
  } else if lower.contains("code39") {
    @caps_vision.BarcodeSymbology::Code39
  } else if lower.contains("datamatrix") {
    @caps_vision.BarcodeSymbology::DataMatrix
  } else if lower.contains("pdf417") {
    @caps_vision.BarcodeSymbology::Pdf417
  } else if lower.contains("aztec") {
    @caps_vision.BarcodeSymbology::Aztec
  } else {
    @caps_vision.BarcodeSymbology::Other(raw)
  }
}

///|
pub fn apple_coords_from_cl(
  loc : @CoreLocation.CLLocation,
) -> @caps_location.Coordinates {
  let coord = loc.coordinate()
  @caps_location.Coordinates::new(
    coord.latitude,
    coord.longitude,
    altitude=loc.altitude(),
    accuracy_m=loc.horizontal_accuracy(),
    speed_mps=loc.speed(),
    heading_deg=loc.course(),
  )
}

///|
pub fn apple_hex_encode(data : Bytes) -> String {
  let digits = "0123456789abcdef"
  let buf = StringBuilder(capacity=data.length() * 2)
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    let hi = (b >> 4) & 0x0f
    let lo = b & 0x0f
    buf.write_char(digits[hi].to_int().unsafe_to_char())
    buf.write_char(digits[lo].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
pub fn apple_av_url_from_src(src : String) -> @Foundation.NSURL? {
  if src.has_prefix("/") {
    Some(@Foundation.NSURL::file_url_with_path(src))
  } else {
    @Foundation.NSURL::url_with_string(src)
  }
}

///|
pub fn apple_has_app_bundle() -> Bool {
  @Foundation.NSBundle::main_bundle().bundle_identifier() is Some(_)
}

///|
/// Wall-clock milliseconds via `NSDate` (not a monotonic clock).
pub fn apple_now_ms_wall() -> Int64 {
  (@Foundation.NSDate::date().time_interval_since1970() * 1000.0).to_int64()
}

///|
let apple_store_class_seq : Ref[Int32] = { val: 0, }

///|
pub fn apple_next_store_class_name(prefix : String) -> String {
  apple_store_class_seq.val += 1
  "\{prefix}_\{apple_store_class_seq.val}"
}

///|
pub fn apple_decode_utf8_lossy(bytes : Bytes) -> String {
  try @utf8.decode(bytes) catch {
    _ => ""
  } noraise {
    s => s
  }
}

///|
pub fn apple_truncate_str(s : String, max_len : Int32) -> String {
  if s.length() <= max_len {
    s
  } else {
    s[0:max_len].to_owned()
  }
}

///|
pub fn apple_parent_dir(path : String) -> String? {
  let parts : Array[String] = []
  for seg in path.split("/") {
    parts.push(seg.to_owned())
  }
  if parts.length() <= 1 {
    return None
  }
  let buf = StringBuilder()
  for i = 0; i < parts.length() - 1; i = i + 1 {
    if i > 0 {
      buf.write_char('/')
    }
    buf.write_string(parts[i])
  }
  let out = buf.to_string()
  if out == "" {
    if path.has_prefix("/") {
      Some("/")
    } else {
      None
    }
  } else {
    Some(out)
  }
}

///|
pub fn apple_ensure_dir(dir : String) -> Result[Unit, String] {
  if dir == "" || dir == "/" {
    return Ok(())
  }
  let fm = @Foundation.NSFileManager::default_manager()
  try
    fm.create_directory_at_path_with_intermediate_directories(dir, true)
  catch {
    err => Err("failed to create directory \{dir}: \{err}")
  } noraise {
    _ => Ok(())
  }
}

///|
pub fn apple_write_bytes_atomic(
  path : String,
  bytes : Bytes,
) -> Result[Unit, String] {
  match apple_parent_dir(path) {
    Some(dir) =>
      match apple_ensure_dir(dir) {
        Err(msg) => return Err(msg)
        Ok(_) => ()
      }
    None => ()
  }
  let data = @Foundation.NSData::from_bytes(bytes)
  if data.write_to_file_atomically(path, true) {
    Ok(())
  } else {
    Err("failed to write file: \{path}")
  }
}

///|
pub fn apple_trim_trailing_slash(path : String) -> String {
  let mut end = path.length()
  while end > 1 && path[end - 1] == '/' {
    end -= 1
  }
  path[0:end].to_owned()
}

///|
pub fn apple_is_safe_segment(seg : String) -> Bool {
  let trimmed = seg.trim().to_owned()
  if trimmed == "" ||
    trimmed == "." ||
    trimmed == ".." ||
    trimmed.contains("/") ||
    trimmed.contains("\\") ||
    trimmed.contains("\u0000") {
    return false
  }
  true
}

///|
pub fn apple_is_safe_rel_path(path : String) -> Bool {
  let trimmed = path.trim().to_owned()
  if trimmed == "" || trimmed.contains("\u0000") {
    return false
  }
  if trimmed.has_prefix("/") || trimmed.has_prefix("\\") {
    return false
  }
  for part in trimmed.split("/") {
    if part == ".." {
      return false
    }
  }
  for part in trimmed.split("\\") {
    if part == ".." {
      return false
    }
  }
  true
}

// ============================================================================
// 1. Diagnostics (`MetricKit`: MXMetricManager + local crash/hang buffer)
// ============================================================================

///|
pub fn apple_classify_mx_crash_kind(
  reason : String,
) -> @caps_diagnostics.ExitReasonKind {
  let lower = reason.to_lower()
  if lower.contains("watchdog") || lower.contains("8badf00d") {
    @caps_diagnostics.ExitReasonKind::Watchdog
  } else if lower.contains("jetsam") ||
    lower.contains("memory") ||
    lower.contains("oom") {
    @caps_diagnostics.ExitReasonKind::LowMemory
  } else if lower.contains("cpu") ||
    lower.contains("disk") ||
    lower.contains("resource") {
    @caps_diagnostics.ExitReasonKind::ExcessiveResourceUsage
  } else {
    @caps_diagnostics.ExitReasonKind::NativeCrash
  }
}
