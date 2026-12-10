///|
/// Pure-MoonBit Android Wave 5 media, gallery, image-editing, and analytics drivers
/// over `opraying/jni`:
/// 1. `AndroidPhotosDriver` (`@caps_photos.PhotosDriver`): `android.provider.MediaStore`
///    (`Images`, `Video`, `Audio`, `Downloads`) via `ContentResolver::{query,insert,delete}`
///    and `ContentResolver::load_thumbnail` / `open_input_stream` / `open_output_stream`.
/// 2. `AndroidImageEditDriver` (`@caps_imageedit.ImageEditDriver`): `BitmapFactory::decode_file`,
///    `Bitmap::create_scaled_bitmap`, `Matrix` rotate/flip, `Bitmap::compress` (PNG/JPEG),
///    `@caps_imageedit.{apply_image_ops,encode_rgba_png}`, and `MediaMetadataRetriever`
///    for video frame thumbnails.
/// 3. `AndroidAnalyticsDriver` (`@caps_analytics.AnalyticsDriver`): `SharedPreferences`-backed
///    app instance ID, Consent Mode v2 state, and offline GA4 Measurement Protocol queue.
///
/// Native-First & Honest-Feedback Invariant:
/// - `Memory*Driver` is ONLY used when `headless == true` (unit tests).
/// - When `headless == false` and the Android runtime or `Context` is unavailable,
///   every method returns explicit honest feedback (`Unsupported`, `Err(...)`, `false`, `-1`).

// ============================================================================
// Shared stream / path helpers
// ============================================================================

///|
fn mg_live_ctx(
  headless : Bool,
  context : @AndroidContent.Context?,
  activity : @AndroidApp.Activity?,
) -> @AndroidContent.Context? {
  if headless || !@JniRuntime.is_android() {
    None
  } else {
    resolve_android_context(context, activity)
  }
}

///|
fn mg_basename(path : String) -> String {
  let mut last_slash = -1
  let mut idx = 0
  for ch in path {
    if ch == '/' || ch == '\\' {
      last_slash = idx
    }
    idx += 1
  }
  if last_slash >= 0 && last_slash + 1 < path.length() {
    path[last_slash + 1:].to_owned()
  } else if path == "" {
    "media.bin"
  } else {
    path
  }
}

///|
fn mg_copy_streams(
  input : @JavaIo.InputStream,
  output : @JavaIo.OutputStream,
) -> Result[Int64, String] {
  match @JniRuntime.JByteArray::make(8192) {
    None => Err("Failed to allocate JNI copy buffer")
    Some(buf) => {
      let mut total = 0L
      while true {
        let n = input.read_array_byte(buf) catch {
          err => return Err("InputStream.read failed: \{err}")
        }
        if n <= 0 {
          break
        }
        output.write_int_int(buf, 0, n) catch {
          err => return Err("OutputStream.write failed: \{err}")
        }
        total += n.to_int64()
      }
      output.flush() catch {
        _ => ()
      }
      Ok(total)
    }
  }
}

///|
fn mg_write_bytes_to_file(path : String, bytes : Bytes) -> Result[Unit, String] {
  let fos = @JavaIo.FileOutputStream::new_string(path) catch {
    err => return Err("FileOutputStream open failed for \{path}: \{err}")
  }
  match @JniRuntime.JByteArray::from_bytes(bytes) {
    None => {
      fos.close() catch {
        _ => ()
      }
      Err("Failed to allocate JByteArray for output file")
    }
    Some(jbytes) => {
      fos.write(jbytes) catch {
        err => {
          fos.close() catch {
            _ => ()
          }
          return Err("FileOutputStream.write failed: \{err}")
        }
      }
      fos.flush() catch {
        _ => ()
      }
      fos.close() catch {
        _ => ()
      }
      Ok(())
    }
  }
}

///|
fn mg_read_all_stream_bytes(
  input : @JavaIo.InputStream,
) -> Result[Bytes, String] {
  let baos = @JavaIo.ByteArrayOutputStream::new()
  match @JniRuntime.JByteArray::make(8192) {
    None => Err("Failed to allocate JNI read buffer")
    Some(buf) => {
      while true {
        let n = input.read_array_byte(buf) catch {
          err => return Err("InputStream.read failed: \{err}")
        }
        if n <= 0 {
          break
        }
        baos.write_int_int(buf, 0, n)
      }
      let out = baos.to_byte_array().to_bytes()
      baos.close() catch {
        _ => ()
      }
      Ok(out)
    }
  }
}
