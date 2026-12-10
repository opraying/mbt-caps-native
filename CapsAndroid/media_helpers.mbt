///|
/// Pure-MoonBit Android `<WebView>` (`android.webkit.WebView`, `CookieManager`,
/// `WebStorage`) and `<Video>` (`android.media.MediaPlayer`,
/// `android.media.MediaMetadataRetriever`) drivers over `opraying/jni`
/// with zero `.c`/`.kt`/`.java` glue.

// ============================================================================
// Shared JNI media / bitmap / header helpers
// ============================================================================

///|
fn android_headers_to_java_map(
  headers : Array[(String, String)],
) -> @JavaUtil.HashMap[@JavaLang.JString, @JavaLang.JString] {
  let map : @JavaUtil.HashMap[@JavaLang.JString, @JavaLang.JString] = @JavaUtil.HashMap::new()
  for pair in headers {
    let k = @JavaLang.JString::new_string(pair.0)
    let v = @JavaLang.JString::new_string(pair.1)
    ignore(map.put(k, v))
  }
  map
}

///|
fn android_jstring_array(
  items : Array[String],
) -> @JniRuntime.JObjectArray[@JavaLang.JString]? {
  let arr : Array[@JavaLang.JString?] = []
  for item in items {
    arr.push(@JniRuntime.jstring(item).map(@JavaLang.JString::from_jobject))
  }
  @JniRuntime.JObjectArray::from_array(arr[:])
}

///|
fn android_bitmap_to_png_bytes(bmp : @AndroidGraphics.Bitmap) -> Bytes? {
  let baos = @JavaIo.ByteArrayOutputStream::new()
  let ok = bmp.compress(
    @AndroidGraphics.Bitmap_CompressFormat::get_png(),
    100,
    baos,
  )
  @JniRuntime.check_jni() catch {
    _ => return None
  }
  if !ok {
    return None
  }
  let bytes = baos.to_byte_array().to_bytes()
  baos.close() catch {
    _ => ()
  }
  Some(bytes)
}

///|
fn android_bitmap_to_jpeg_bytes(
  bmp : @AndroidGraphics.Bitmap,
  quality : Int32,
) -> Bytes? {
  let q = if quality < 1 { 1 } else if quality > 100 { 100 } else { quality }
  let baos = @JavaIo.ByteArrayOutputStream::new()
  let ok = bmp.compress(
    @AndroidGraphics.Bitmap_CompressFormat::get_jpeg(),
    q,
    baos,
  )
  @JniRuntime.check_jni() catch {
    _ => return None
  }
  if !ok {
    return None
  }
  let bytes = baos.to_byte_array().to_bytes()
  baos.close() catch {
    _ => ()
  }
  Some(bytes)
}

///|
fn android_extract_video_frame_png_native(
  src : String,
  time_sec : Double,
  headers : Array[(String, String)],
  max_size : Int32?,
) -> Result[Bytes, String] {
  if !@JniRuntime.is_android() {
    return Err("Android MediaMetadataRetriever requires Android runtime")
  }
  let mmr = @AndroidMedia.MediaMetadataRetriever::new()
  if headers.is_empty() {
    mmr.set_data_source_string(src)
  } else {
    let map = android_headers_to_java_map(headers)
    mmr.set_data_source_string_map(src, map)
  }
  @JniRuntime.check_jni() catch {
    err => {
      mmr.release() catch {
        _ => ()
      }
      return Err("MediaMetadataRetriever.setDataSource failed: \{err}")
    }
  }
  let time_us = (time_sec * 1000000.0).to_int64()
  let frame_opt = mmr.get_frame_at_time(time_us)
  let jni_err : String? = try {
    @JniRuntime.check_jni()
    None
  } catch {
    err => Some("\{err}")
  }
  mmr.release() catch {
    _ => ()
  }
  match jni_err {
    Some(e) => return Err("MediaMetadataRetriever.getFrameAtTime failed: \{e}")
    None => ()
  }
  match frame_opt {
    None => Err("MediaMetadataRetriever returned null frame at \{time_sec}s")
    Some(bmp) => {
      let mut target = bmp
      let mut scaled_owned = false
      match max_size {
        Some(ms) if ms > 0 => {
          let w = bmp.width()
          let h = bmp.height()
          let longest = if w > h { w } else { h }
          if longest > ms && w > 0 && h > 0 {
            let scale = ms.to_double() / longest.to_double()
            let nw = (w.to_double() * scale).to_int()
            let nh = (h.to_double() * scale).to_int()
            let dw = if nw < 1 { 1 } else { nw }
            let dh = if nh < 1 { 1 } else { nh }
            target = @AndroidGraphics.Bitmap::create_scaled_bitmap(
              bmp, dw, dh, true,
            )
            scaled_owned = true
          }
        }
        _ => ()
      }
      let encoded = android_bitmap_to_png_bytes(target)
      if scaled_owned {
        target.recycle()
      }
      bmp.recycle()
      match encoded {
        Some(bytes) => Ok(bytes)
        None => Err("Bitmap.compress(PNG) failed for video frame")
      }
    }
  }
}
