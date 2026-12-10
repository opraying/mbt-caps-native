///|
/// Browser `desktop_io` drivers: honest `WebDialogDriver`, `WebEyedropperProvider`,
/// `WebLauncherDriver`, and async `web_pick_open_file` / `web_pick_save_file`
/// helpers backed by File System Access API / `<input type="file">` / Blob download.

///|
extern "js" fn js_web_has_window_dialog() -> Bool =
  #| () => typeof window !== "undefined" && typeof window.confirm === "function" && typeof window.alert === "function"

///|
extern "js" fn js_web_confirm(msg : String) -> Bool =
  #| (m) => { try { return Boolean(window.confirm(String(m))); } catch { return false; } }

///|
extern "js" fn js_web_alert(msg : String) -> Unit =
  #| (m) => { try { window.alert(String(m)); } catch {} }

///|
pub struct WebDialogDriver(Unit)

///|
pub fn WebDialogDriver::new() -> WebDialogDriver {
  WebDialogDriver(())
}

///|
pub impl @caps_desktop_io.DialogDriver for WebDialogDriver with fn show_dialog(
  _self,
  spec,
) {
  match spec {
    OpenFile(_) | SaveFile(_) =>
      raise @caps_desktop_io.DesktopIoError::DriverError(
        "caps-web: browser file pickers are asynchronous; use CoreCapHooks pick_open_file / pick_save_file",
      )
    MessageBox(mb) => {
      if !js_web_has_window_dialog() {
        raise @caps_desktop_io.DesktopIoError::DriverError(
          "caps-web: browser modal dialog APIs are unavailable outside a window context",
        )
      }
      let text = if mb.detail is Some(d) && d != "" {
        "\{mb.title}\n\n\{mb.message}\n\n\{d}"
      } else if mb.title != "" {
        "\{mb.title}\n\n\{mb.message}"
      } else {
        mb.message
      }
      if mb.buttons.length() <= 1 {
        js_web_alert(text)
        @caps_desktop_io.DialogResult::ButtonIndex(0)
      } else if js_web_confirm(text) {
        @caps_desktop_io.DialogResult::ButtonIndex(0)
      } else {
        @caps_desktop_io.DialogResult::ButtonIndex(1)
      }
    }
  }
}

///|
extern "js" fn js_web_has_eyedropper() -> Bool =
  #| () => typeof globalThis !== "undefined" && typeof globalThis.EyeDropper === "function"

///|
extern "js" fn js_web_open_eyedropper_async(
  on_hex : (String) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (onHex, onErr) => {
  #|   try {
  #|     if (typeof globalThis === "undefined" || typeof globalThis.EyeDropper !== "function") {
  #|       onErr("EyeDropper API unsupported in this browser");
  #|       return;
  #|     }
  #|     const ed = new globalThis.EyeDropper();
  #|     Promise.resolve(ed.open()).then((res) => {
  #|       if (res && typeof res.sRGBHex === "string") onHex(res.sRGBHex);
  #|       else onErr("cancelled");
  #|     }).catch((e) => {
  #|       onErr(String(e && e.message ? e.message : e));
  #|     });
  #|   } catch (e) {
  #|     onErr(String(e && e.message ? e.message : e));
  #|   }
  #| }

///|
fn parse_hex_nibble(ch : Char) -> Int32? {
  let c = ch.to_int()
  if c >= '0'.to_int() && c <= '9'.to_int() {
    Some(c - '0'.to_int())
  } else if c >= 'a'.to_int() && c <= 'f'.to_int() {
    Some(c - 'a'.to_int() + 10)
  } else if c >= 'A'.to_int() && c <= 'F'.to_int() {
    Some(c - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
fn parse_srgb_hex_sample(hex : String) -> @caps_desktop_io.ScreenColorSample? {
  let s = if hex.has_prefix("#") { hex[1:].to_owned() } else { hex }
  if s.length() != 6 {
    return None
  }
  let cs = s.to_array()
  let vals : Array[Int32] = []
  let mut i = 0
  while i < 6 {
    match (parse_hex_nibble(cs[i]), parse_hex_nibble(cs[i + 1])) {
      (Some(hi), Some(lo)) => vals.push(hi * 16 + lo)
      _ => return None
    }
    i += 2
  }
  Some(
    @caps_desktop_io.ScreenColorSample::new(
      vals[0].to_double() / 255.0,
      vals[1].to_double() / 255.0,
      vals[2].to_double() / 255.0,
    ),
  )
}

///|
pub struct WebEyedropperProvider {
  priv mut pending_sample : @caps_desktop_io.ScreenColorSample?
}

///|
pub fn WebEyedropperProvider::new() -> WebEyedropperProvider {
  { pending_sample: None, }
}

///|
pub fn WebEyedropperProvider::pick_color_async(
  self : WebEyedropperProvider,
  on_done : (@caps_desktop_io.EyedropperResult) -> Unit,
) -> Unit {
  if !js_web_has_eyedropper() {
    on_done(
      @caps_desktop_io.EyedropperResult::Unavailable(
        "caps-web: EyeDropper API is unavailable in this browser",
      ),
    )
    return
  }
  js_web_open_eyedropper_async(
    fn(hex) {
      match parse_srgb_hex_sample(hex) {
        Some(sample) => {
          self.pending_sample = Some(sample)
          on_done(@caps_desktop_io.EyedropperResult::Picked(sample))
        }
        None => on_done(@caps_desktop_io.EyedropperResult::Cancelled)
      }
    },
    fn(err) {
      if err == "cancelled" || err.contains("AbortError") {
        on_done(@caps_desktop_io.EyedropperResult::Cancelled)
      } else {
        on_done(@caps_desktop_io.EyedropperResult::Unavailable(err))
      }
    },
  )
}

///|
pub impl @caps_desktop_io.EyedropperProvider for WebEyedropperProvider with fn is_supported(
  _self,
) {
  js_web_has_eyedropper()
}

///|
pub impl @caps_desktop_io.EyedropperProvider for WebEyedropperProvider with fn pick_color(
  self,
) {
  if !js_web_has_eyedropper() {
    return @caps_desktop_io.EyedropperResult::Unavailable(
      "caps-web: EyeDropper API is unavailable in this browser",
    )
  }
  match self.pending_sample {
    Some(sample) => {
      self.pending_sample = None
      @caps_desktop_io.EyedropperResult::Picked(sample)
    }
    None =>
      @caps_desktop_io.EyedropperResult::Unavailable(
        "caps-web: browser EyeDropper requires an asynchronous user gesture (pick_color_async)",
      )
  }
}

///|
pub impl @caps_desktop_io.EyedropperProvider for WebEyedropperProvider with fn cancel(
  self,
) {
  self.pending_sample = None
}

///|
extern "js" fn js_web_open_url_blank(url : String) -> Bool =
  #| (url) => {
  #|   try {
  #|     if (typeof window === "undefined" || typeof window.open !== "function") return false;
  #|     const w = window.open(String(url), "_blank", "noopener,noreferrer");
  #|     return w !== null && w !== undefined;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
pub struct WebLauncherDriver {
  priv mut unsaved_documents : Bool
}

///|
pub fn WebLauncherDriver::new() -> WebLauncherDriver {
  { unsaved_documents: false, }
}

///|
pub fn WebLauncherDriver::set_has_unsaved_documents(
  self : WebLauncherDriver,
  dirty : Bool,
) -> Unit {
  self.unsaved_documents = dirty
}

///|
pub fn WebLauncherDriver::has_unsaved_documents(
  self : WebLauncherDriver,
) -> Bool {
  self.unsaved_documents
}

///|
pub impl @caps_desktop_io.LauncherDriver for WebLauncherDriver with fn is_supported(
  _self,
) {
  js_has_window_open()
}

///|
pub impl @caps_desktop_io.LauncherDriver for WebLauncherDriver with fn list_installed_apps(
  _self,
) {
  []
}

///|
pub impl @caps_desktop_io.LauncherDriver for WebLauncherDriver with fn launch_app(
  _self,
  target,
) {
  if !js_has_window_open() {
    return Err("caps-web: window.open is unavailable outside a browser context")
  }
  let t = target.trim().to_owned()
  if !(t.has_prefix("https://") ||
    t.has_prefix("http://") ||
    t.has_prefix("mailto:") ||
    t.has_prefix("tel:")) {
    return Err(
      "caps-web: browser launcher only supports http/https/mailto/tel URLs, cannot launch native app '\{t}'",
    )
  }
  if js_web_open_url_blank(t) {
    Ok(())
  } else {
    Err("caps-web: browser blocked opening URL '\{t}'")
  }
}

///|
pub impl @caps_desktop_io.LauncherDriver for WebLauncherDriver with fn frontmost_app(
  _self,
) {
  None
}

///|
extern "js" fn js_web_pick_open_file_async(
  on_file : (String, Bytes) -> Unit,
  on_cancel : () -> Unit,
) -> Unit =
  #| (onFile, onCancel) => {
  #|   try {
  #|     if (typeof window !== "undefined" && typeof window.showOpenFilePicker === "function") {
  #|       Promise.resolve(window.showOpenFilePicker({ multiple: false }))
  #|         .then(async (handles) => {
  #|           if (!handles || !handles.length) { onCancel(); return; }
  #|           const file = await handles[0].getFile();
  #|           const bytes = new Uint8Array(await file.arrayBuffer());
  #|           onFile(String(file.name || "import.bin"), bytes);
  #|         })
  #|         .catch(() => onCancel());
  #|       return;
  #|     }
  #|     if (typeof document === "undefined" || typeof document.createElement !== "function") {
  #|       onCancel();
  #|       return;
  #|     }
  #|     const input = document.createElement("input");
  #|     input.type = "file";
  #|     input.style.display = "none";
  #|     input.onchange = async () => {
  #|       try {
  #|         const file = input.files && input.files[0];
  #|         if (!file) { onCancel(); return; }
  #|         const bytes = new Uint8Array(await file.arrayBuffer());
  #|         onFile(String(file.name || "import.bin"), bytes);
  #|       } catch {
  #|         onCancel();
  #|       } finally {
  #|         if (input.parentNode) input.parentNode.removeChild(input);
  #|       }
  #|     };
  #|     input.oncancel = () => {
  #|       if (input.parentNode) input.parentNode.removeChild(input);
  #|       onCancel();
  #|     };
  #|     if (document.body) document.body.appendChild(input);
  #|     input.click();
  #|   } catch {
  #|     onCancel();
  #|   }
  #| }

///|
extern "js" fn js_web_pick_save_file_async(
  default_name : String,
  on_path : (String) -> Unit,
  on_cancel : () -> Unit,
) -> Unit =
  #| (defaultName, onPath, onCancel) => {
  #|   try {
  #|     if (typeof window !== "undefined" && typeof window.showSaveFilePicker === "function") {
  #|       Promise.resolve(window.showSaveFilePicker({ suggestedName: String(defaultName || "export.txt") }))
  #|         .then((handle) => {
  #|           if (!handle) { onCancel(); return; }
  #|           onPath(String(handle.name || defaultName || "export.txt"));
  #|         })
  #|         .catch(() => onCancel());
  #|       return;
  #|     }
  #|     if (typeof document !== "undefined" && typeof document.createElement === "function") {
  #|       onPath(String(defaultName || "export.txt"));
  #|       return;
  #|     }
  #|     onCancel();
  #|   } catch {
  #|     onCancel();
  #|   }
  #| }

///|
/// Async browser open-file picker staging the chosen file into `store` under
/// `/imports/<name>` and invoking `cb` + `on_wake()`.
pub fn web_pick_open_file(
  store : WebIndexedDbStore,
  cb : (String?) -> Unit,
  on_wake~ : () -> Unit = fn() { () },
) -> Unit {
  js_web_pick_open_file_async(
    fn(name, bytes) {
      let staged = store.put_bytes("imports/" + name, bytes)
      cb(if staged == "" { None } else { Some(staged) })
      on_wake()
    },
    fn() {
      cb(None)
      on_wake()
    },
  )
}

///|
/// Async browser save-file picker returning `/exports/<name>` (or `None` on cancel / non-DOM).
pub fn web_pick_save_file(
  default_name : String,
  cb : (String?) -> Unit,
  on_wake~ : () -> Unit = fn() { () },
) -> Unit {
  js_web_pick_save_file_async(
    default_name,
    fn(name) {
      let clean = match web_normalize_rel(name) {
        Ok(s) => s
        Err(_) => ""
      }
      cb(if clean == "" { None } else { Some("/exports/" + clean) })
      on_wake()
    },
    fn() {
      cb(None)
      on_wake()
    },
  )
}
