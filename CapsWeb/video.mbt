///|
/// Browser implementation of `opraying/caps/Video`: an
/// `HTMLVideoElement` per source (transport via element APIs) plus
/// a cached 2D `<canvas>` for synchronous frame readback
/// (`drawImage` -> `getImageData` -> RGBA8 bytes), mirroring the
/// `CapsApple/video.mbt` AVFoundation driver structure.
///
/// `Bytes` sources are wrapped in a `Blob` object URL; `Url` and
/// `File` (a path/URL string on web) go straight to `src`. Media
/// metadata loads asynchronously on the web platform, so `info`
/// reports 0 dimensions until `loadedmetadata`, and `frame_rgba`
/// returns `None` until the element has current frame data
/// (`readyState >= HAVE_CURRENT_DATA`). Cross-origin sources
/// without CORS taint the canvas; readback then fails honestly
/// with `None`.

///|
priv struct WebVideoSource {
  el : @JsRuntime.Any
  canvas : @JsRuntime.Any
  blob_url : String
  looping : Bool
}

///|
pub struct WebVideoDriver {
  priv mut next_id : Int32
  priv sources : Map[Int32, WebVideoSource]
  priv mut error : String
}

///|
pub fn WebVideoDriver::new() -> WebVideoDriver {
  {
    next_id: 1,
    sources: Map([]),
    error: "",
  }
}

///|
extern "js" fn js_video_supported() -> Bool =
  #| () => {
  #|   try {
  #|     return typeof document !== "undefined" && !!document &&
  #|       typeof document.createElement === "function" &&
  #|       !!document.createElement("video");
  #|   } catch { return false; }
  #| }

///|
extern "js" fn js_video_is_null(v : @JsRuntime.Any) -> Bool =
  #| (v) => v === null || v === undefined

///|
extern "js" fn js_video_create(src_url : String) -> @JsRuntime.Any =
  #| (srcUrl) => {
  #|   if (typeof document === "undefined" || !document) return null;
  #|   try {
  #|     const el = document.createElement("video");
  #|     el.muted = true;
  #|     el.playsInline = true;
  #|     el.preload = "auto";
  #|     el.src = String(srcUrl || "");
  #|     return el;
  #|   } catch { return null; }
  #| }

///|
extern "js" fn js_video_blob_url(bytes : Bytes) -> String =
  #| (bytes) => {
  #|   try {
  #|     if (typeof URL === "undefined" || typeof Blob === "undefined") return "";
  #|     const blob = new Blob([bytes], { type: "video/mp4" });
  #|     return URL.createObjectURL(blob);
  #|   } catch { return ""; }
  #| }

///|
extern "js" fn js_video_revoke_url(url : String) -> Unit =
  #| (url) => {
  #|   try {
  #|     if (url && typeof URL !== "undefined" && URL.revokeObjectURL) {
  #|       URL.revokeObjectURL(String(url));
  #|     }
  #|   } catch {}
  #| }

///|
extern "js" fn js_video_create_canvas() -> @JsRuntime.Any =
  #| () => {
  #|   if (typeof document === "undefined" || !document) return null;
  #|   try { return document.createElement("canvas"); } catch { return null; }
  #| }

///|
extern "js" fn js_video_play(el : @JsRuntime.Any) -> Bool =
  #| (el) => {
  #|   if (!el || typeof el.play !== "function") return false;
  #|   try {
  #|     const p = el.play();
  #|     if (p && typeof p.catch === "function") p.catch(() => {});
  #|     return true;
  #|   } catch { return false; }
  #| }

///|
extern "js" fn js_video_pause(el : @JsRuntime.Any) -> Bool =
  #| (el) => {
  #|   if (!el || typeof el.pause !== "function") return false;
  #|   try { el.pause(); return true; } catch { return false; }
  #| }

///|
extern "js" fn js_video_seek(el : @JsRuntime.Any, t : Double) -> Bool =
  #| (el, t) => {
  #|   if (!el) return false;
  #|   try {
  #|     const dur = Number(el.duration);
  #|     let target = Number(t);
  #|     if (!Number.isFinite(target) || target < 0) target = 0;
  #|     if (Number.isFinite(dur) && dur > 0 && target > dur) target = dur;
  #|     el.currentTime = target;
  #|     return true;
  #|   } catch { return false; }
  #| }

///|
extern "js" fn js_video_set_looping(el : @JsRuntime.Any, on : Bool) -> Bool =
  #| (el, on) => {
  #|   if (!el) return false;
  #|   try { el.loop = !!on; return true; } catch { return false; }
  #| }

///|
extern "js" fn js_video_set_muted(el : @JsRuntime.Any, on : Bool) -> Bool =
  #| (el, on) => {
  #|   if (!el) return false;
  #|   try { el.muted = !!on; return true; } catch { return false; }
  #| }

///|
extern "js" fn js_video_set_volume(el : @JsRuntime.Any, v : Double) -> Bool =
  #| (el, v) => {
  #|   if (!el) return false;
  #|   try {
  #|     let vol = Number(v);
  #|     if (!Number.isFinite(vol) || vol < 0) vol = 0;
  #|     if (vol > 1) vol = 1;
  #|     el.volume = vol;
  #|     return true;
  #|   } catch { return false; }
  #| }

///|
extern "js" fn js_video_current_time(el : @JsRuntime.Any) -> Double =
  #| (el) => {
  #|   if (!el) return 0;
  #|   const t = Number(el.currentTime);
  #|   return Number.isFinite(t) ? t : 0;
  #| }

///|
extern "js" fn js_video_duration(el : @JsRuntime.Any) -> Double =
  #| (el) => {
  #|   if (!el) return 0;
  #|   const d = Number(el.duration);
  #|   return Number.isFinite(d) && d > 0 ? d : 0;
  #| }

///|
extern "js" fn js_video_is_paused(el : @JsRuntime.Any) -> Bool =
  #| (el) => !!el && !!el.paused

///|
extern "js" fn js_video_is_ended(el : @JsRuntime.Any) -> Bool =
  #| (el) => !!el && !!el.ended

///|
extern "js" fn js_video_dims(
  el : @JsRuntime.Any,
  out_meta : FixedArray[Int32],
) -> Unit =
  #| (el, outMeta) => {
  #|   outMeta[0] = 0;
  #|   outMeta[1] = 0;
  #|   outMeta[2] = 0;
  #|   if (!el) return;
  #|   outMeta[0] = el.videoWidth | 0;
  #|   outMeta[1] = el.videoHeight | 0;
  #|   outMeta[2] = (el.readyState | 0) >= 2 ? 1 : 0;
  #| }

///|
extern "js" fn js_video_frame_rgba(
  el : @JsRuntime.Any,
  canvas : @JsRuntime.Any,
  out_meta : FixedArray[Int32],
) -> Bytes =
  #| (el, canvas, outMeta) => {
  #|   outMeta[0] = 0;
  #|   outMeta[1] = 0;
  #|   if (!el || !canvas) return new Uint8Array(0);
  #|   const w = el.videoWidth | 0;
  #|   const h = el.videoHeight | 0;
  #|   if (w <= 0 || h <= 0 || (el.readyState | 0) < 2) return new Uint8Array(0);
  #|   try {
  #|     if (canvas.width !== w || canvas.height !== h) {
  #|       canvas.width = w;
  #|       canvas.height = h;
  #|     }
  #|     const ctx = canvas.getContext("2d");
  #|     if (!ctx) return new Uint8Array(0);
  #|     ctx.drawImage(el, 0, 0, w, h);
  #|     const img = ctx.getImageData(0, 0, w, h);
  #|     outMeta[0] = w;
  #|     outMeta[1] = h;
  #|     return new Uint8Array(img.data.buffer, img.data.byteOffset, img.data.byteLength);
  #|   } catch { return new Uint8Array(0); }
  #| }

///|
extern "js" fn js_video_error(el : @JsRuntime.Any) -> String =
  #| (el) => {
  #|   if (!el || !el.error) return "";
  #|   try {
  #|     const msg = el.error.message || el.error.code;
  #|     return msg ? String(msg) : "video element error";
  #|   } catch { return "video element error"; }
  #| }

///|
fn WebVideoDriver::web_video_fail(
  self : WebVideoDriver,
  msg : String,
) -> Int32 {
  self.error = msg
  -1
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn is_supported(
  _self,
) {
  js_video_supported()
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn backend_name(
  _self,
) {
  "htmlvideo"
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn last_error(
  self,
) {
  self.error
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn open_source(
  self,
  src,
) {
  if !js_video_supported() {
    return self.web_video_fail("Video: DOM video element unavailable")
  }
  let (url, blob_url) = match src {
    File(path) => (path, "")
    Url(s) => (s, "")
    Bytes(bytes) => {
      let created = js_video_blob_url(bytes)
      if created.length() == 0 {
        return self.web_video_fail("Video: cannot create blob URL")
      }
      (created, created)
    }
  }
  let el = js_video_create(url)
  if js_video_is_null(el) {
    if blob_url.length() > 0 {
      js_video_revoke_url(blob_url)
    }
    return self.web_video_fail("Video: cannot create video element")
  }
  let canvas = js_video_create_canvas()
  if js_video_is_null(canvas) {
    if blob_url.length() > 0 {
      js_video_revoke_url(blob_url)
    }
    return self.web_video_fail("Video: cannot create readback canvas")
  }
  let id = self.next_id
  self.next_id += 1
  self.sources[id] = {
    el,
    canvas,
    blob_url,
    looping: false,
  }
  id
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn close_source(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => {
      ignore(js_video_pause(s.el))
      if s.blob_url.length() > 0 {
        js_video_revoke_url(s.blob_url)
      }
      self.sources.remove(id)
      true
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn info(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => {
      let meta = FixedArray::make(3, 0)
      js_video_dims(s.el, meta)
      Some({
        width: meta[0],
        height: meta[1],
        duration: js_video_duration(s.el),
      })
    }
    None => None
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn play(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => {
      let duration = js_video_duration(s.el)
      if duration > 0.0 && js_video_current_time(s.el) >= duration {
        ignore(js_video_seek(s.el, 0.0))
      }
      js_video_play(s.el)
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn pause(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => js_video_pause(s.el)
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn seek_to(
  self,
  id,
  t,
) {
  match self.sources.get(id) {
    Some(s) => js_video_seek(s.el, t)
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn set_looping(
  self,
  id,
  on,
) {
  match self.sources.get(id) {
    Some(s) => {
      self.sources[id] = { ..s, looping: on }
      js_video_set_looping(s.el, on)
    }
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn set_muted(
  self,
  id,
  on,
) {
  match self.sources.get(id) {
    Some(s) => js_video_set_muted(s.el, on)
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn set_volume(
  self,
  id,
  v,
) {
  match self.sources.get(id) {
    Some(s) => js_video_set_volume(s.el, v)
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn current_time(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => js_video_current_time(s.el)
    None => 0.0
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn is_playing(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => !js_video_is_paused(s.el)
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn is_ended(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => !s.looping && js_video_is_ended(s.el)
    None => false
  }
}

///|
pub impl @caps_video.VideoDriver for WebVideoDriver with fn frame_rgba(
  self,
  id,
) {
  match self.sources.get(id) {
    Some(s) => {
      if s.looping {
        let duration = js_video_duration(s.el)
        if duration > 0.0 && js_video_current_time(s.el) >= duration {
          ignore(js_video_seek(s.el, 0.0))
          ignore(js_video_play(s.el))
        }
      }
      let meta = FixedArray::make(2, 0)
      let bytes = js_video_frame_rgba(s.el, s.canvas, meta)
      let w = meta[0]
      let h = meta[1]
      if w <= 0 || h <= 0 || bytes.length() == 0 {
        let err = js_video_error(s.el)
        if err.length() > 0 {
          self.error = err
        }
        None
      } else {
        Some((w, h, bytes))
      }
    }
    None => None
  }
}
