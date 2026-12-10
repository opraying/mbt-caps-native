///|
/// Platform implementation of `opraying/caps/Clipboard` for the web platform.
/// Supports text, HTML (`ClipboardItem`), RGBA8 images (via `<canvas>` PNG blob),
/// file names from DOM paste events, and permission-checked background refresh
/// from `navigator.clipboard.readText()`.

///|
extern "js" fn js_web_clipboard_write_text(text : String) -> Unit =
  #| (t) => {
  #|   try {
  #|     if (typeof navigator !== "undefined" && navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
  #|       Promise.resolve(navigator.clipboard.writeText(String(t))).catch(() => {});
  #|     }
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_clipboard_write_rich(
  text : String,
  html : String,
  has_html : Bool,
) -> Unit =
  #| (text, html, hasHtml) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.clipboard) return;
  #|     if (hasHtml && typeof navigator.clipboard.write === "function" && typeof ClipboardItem === "function" && typeof Blob === "function") {
  #|       const item = new ClipboardItem({
  #|         "text/plain": new Blob([String(text)], { type: "text/plain" }),
  #|         "text/html": new Blob([String(html)], { type: "text/html" }),
  #|       });
  #|       Promise.resolve(navigator.clipboard.write([item])).catch(() => {
  #|         if (typeof navigator.clipboard.writeText === "function") {
  #|           Promise.resolve(navigator.clipboard.writeText(String(text))).catch(() => {});
  #|         }
  #|       });
  #|       return;
  #|     }
  #|     if (typeof navigator.clipboard.writeText === "function") {
  #|       Promise.resolve(navigator.clipboard.writeText(String(text))).catch(() => {});
  #|     }
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_clipboard_can_write_image() -> Bool =
  #| () => {
  #|   try {
  #|     return typeof navigator !== "undefined" &&
  #|       !!navigator.clipboard &&
  #|       typeof navigator.clipboard.write === "function" &&
  #|       typeof ClipboardItem === "function" &&
  #|       typeof document !== "undefined" &&
  #|       typeof document.createElement === "function";
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_clipboard_write_image_rgba(
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Bool =
  #| (w, h, rgba) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.clipboard || typeof navigator.clipboard.write !== "function" || typeof ClipboardItem !== "function" || typeof document === "undefined") {
  #|       return false;
  #|     }
  #|     const canvas = document.createElement("canvas");
  #|     canvas.width = w | 0;
  #|     canvas.height = h | 0;
  #|     const ctx = canvas.getContext("2d");
  #|     if (!ctx) return false;
  #|     const imgData = new ImageData(new Uint8ClampedArray(rgba.buffer, rgba.byteOffset, rgba.byteLength), w | 0, h | 0);
  #|     ctx.putImageData(imgData, 0, 0);
  #|     if (typeof canvas.toBlob !== "function") return false;
  #|     canvas.toBlob((blob) => {
  #|       if (!blob) return;
  #|       try {
  #|         const item = new ClipboardItem({ "image/png": blob });
  #|         Promise.resolve(navigator.clipboard.write([item])).catch(() => {});
  #|       } catch {}
  #|     }, "image/png");
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_clipboard_refresh_if_granted(
  on_text : (String) -> Unit,
) -> Unit =
  #| (onText) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.clipboard || typeof navigator.clipboard.readText !== "function") return;
  #|     if (navigator.permissions && typeof navigator.permissions.query === "function") {
  #|       Promise.resolve(navigator.permissions.query({ name: "clipboard-read" }))
  #|         .then((st) => {
  #|           if (st && st.state === "granted") {
  #|             return Promise.resolve(navigator.clipboard.readText()).then((t) => {
  #|               if (typeof t === "string") onText(t);
  #|             });
  #|           }
  #|         })
  #|         .catch(() => {});
  #|     }
  #|   } catch {}
  #| }

///|
pub struct WebClipboardDriver {
  mut text : String
  mut html : String?
  mut image : @caps_clipboard.ClipboardImageRgba?
  mut files : Array[String]
}

///|
pub fn WebClipboardDriver::new() -> WebClipboardDriver {
  { text: "", html: None, image: None, files: [], }
}

///|
/// Synchronize external OS clipboard payloads delivered by DOM `paste` / `copy` / `cut`
/// events into the synchronous driver cache.
pub fn WebClipboardDriver::sync_external(
  self : WebClipboardDriver,
  text~ : String,
  html~ : String? = None,
  files~ : Array[String] = [],
) -> Unit {
  self.text = text
  self.html = html
  if files.length() > 0 {
    self.files = files.copy()
  }
}

///|
/// Best-effort refresh of plain-text clipboard from `navigator.clipboard.readText()`
/// ONLY when `navigator.permissions.query({ name: "clipboard-read" })` is already `"granted"`
/// (never triggers an unsolicited browser permission popup).
pub fn WebClipboardDriver::refresh_if_permitted(
  self : WebClipboardDriver,
) -> Unit {
  js_web_clipboard_refresh_if_granted(fn(t) { self.text = t })
}

///|
pub extend WebClipboardDriver with @caps_clipboard.ClipboardDriver::{
  has_text,
  has_image,
  has_html,
  has_files,
  read_text,
  write_text,
  read_html,
  write_item,
  read_image_rgba,
  write_image_rgba,
  read_files,
  write_files,
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn has_text(
  self,
) {
  self.text != ""
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn has_image(
  self,
) {
  self.image is Some(_)
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn has_html(
  self,
) {
  match self.html {
    Some(h) => h != ""
    None => false
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn has_files(
  self,
) {
  self.files.length() > 0
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn read_text(
  self,
) {
  self.text
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn write_text(
  self,
  s,
) {
  self.text = s
  self.html = None
  js_web_clipboard_write_text(s)
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn read_html(
  self,
) {
  self.html
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn write_item(
  self,
  s,
  html~,
) {
  self.text = s
  self.html = html
  match html {
    Some(h) => js_web_clipboard_write_rich(s, h, true)
    None => js_web_clipboard_write_text(s)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn read_image_rgba(
  self,
) {
  self.image
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn write_image_rgba(
  self,
  img,
) {
  if !js_web_clipboard_can_write_image() {
    return Err(
      "caps-web: image clipboard requires browser ClipboardItem and Canvas APIs",
    )
  }
  if js_web_clipboard_write_image_rgba(img.width, img.height, img.rgba) {
    self.image = Some(img)
    Ok(())
  } else {
    Err("caps-web: failed to encode or write RGBA image to browser clipboard")
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn read_files(
  self,
) {
  self.files.copy()
}

///|
pub impl @caps_clipboard.ClipboardDriver for WebClipboardDriver with fn write_files(
  _self,
  _paths,
) {
  ()
}
