///|
/// File panel save / info / read / write helpers for `LinuxCapBridge`.

///|
pub fn LinuxCapBridge::file_panel_save(
  self : LinuxCapBridge,
  mode_json : String,
) -> String {
  self.files_paths.clear()
  self.files_save_mode.val = true
  match @env.get_env_var("CAPS_MOCK_FILE_PANEL_PATH") {
    Some(p) if p != "" => {
      self.files_paths.push(p)
      self.files_status.val = "ready"
      self.files_done_queue.push("ready")
      (self.wake)()
      return "{\"opened\":true}"
    }
    _ => ()
  }
  if self.headless {
    return "{\"opened\":false}"
  }
  match self.scope_ref.val {
    Some(scope) => {
      self.files_status.val = "pending"
      let win = (self.window_fn)()
      let mut title_opt : String? = None
      let mut name_opt : String? = None
      let parsed : Result[Json, _] = Ok(@json.parse(mode_json)) catch {
        e => Err(e)
      }
      match parsed {
        Ok(Object(m)) => {
          if m.get("title") is Some(String(t)) {
            if t != "" {
              title_opt = Some(t)
            }
          }
          if m.get("defaultName") is Some(String(n)) {
            if n != "" {
              name_opt = Some(n)
            }
          }
        }
        _ => ()
      }
      scope.spawn_bg(async fn() {
        let dlg = @Gtk.FileDialog::new()
        match title_opt {
          Some(t) => dlg.set_title(t)
          None => ()
        }
        match name_opt {
          Some(n) => dlg.set_initial_name(Some(n))
          None => ()
        }
        try {
          let gfile = match win {
            Some(w) => dlg.save_async(Some(w))
            None => dlg.save_async(None)
          }
          match gfile.path() {
            Some(p) if p != "" => {
              self.files_paths.push(p)
              self.files_status.val = "ready"
              self.files_done_queue.push("ready")
            }
            _ => {
              self.files_status.val = "cancelled"
              self.files_done_queue.push("cancelled")
            }
          }
        } catch {
          _ => {
            self.files_status.val = "cancelled"
            self.files_done_queue.push("cancelled")
          }
        }
        (self.wake)()
      })
      "{\"opened\":true}"
    }
    None => "{\"opened\":false}"
  }
}

///|
pub fn LinuxCapBridge::file_panel_info(self : LinuxCapBridge) -> String {
  if self.files_status.val != "ready" {
    return self.files_status.val
  }
  let sb = StringBuilder()
  sb.write_string("{\"items\":[")
  for i = 0; i < self.files_paths.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let p = self.files_paths[i]
    let sz = if !self.files_save_mode.val {
      @GLib.file_get_contents(p).length() catch {
        _ => 0
      }
    } else {
      0
    }
    sb.write_string("{\"name\":")
    sb.write_string(@caps_bundle.encode_json_string(lin_file_name(p)))
    sb.write_string(",\"path\":")
    sb.write_string(@caps_bundle.encode_json_string(p))
    sb.write_string(
      ",\"size\":\{sz},\"directory\":false,\"downloading\":false}",
    )
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
pub fn LinuxCapBridge::file_panel_read_bytes(
  self : LinuxCapBridge,
  index : Int32,
  offset : Int32,
  length : Int32,
) -> Bytes {
  if index < 0 ||
    index >= self.files_paths.length() ||
    offset < 0 ||
    length <= 0 {
    return b""
  }
  let bytes = @GLib.file_get_contents(self.files_paths[index]) catch {
    _ => return b""
  }
  if offset >= bytes.length() {
    b""
  } else {
    let end = (offset + length).min(bytes.length())
    bytes[offset:end].to_owned()
  }
}

///|
pub fn LinuxCapBridge::file_panel_write(
  self : LinuxCapBridge,
  index : Int32,
  offset : Int32,
  src : Bytes,
) -> Int32 {
  if index < 0 || index >= self.files_paths.length() || offset < 0 {
    return -1
  }
  let p = self.files_paths[index]
  let out_bytes = if offset == 0 {
    src
  } else {
    let existing = @GLib.file_get_contents(p) catch { _ => b"" }
    let total = existing.length().max(offset + src.length())
    Bytes::makei(total, fn(i) {
      if i >= offset && i < offset + src.length() {
        src[i - offset]
      } else if i < existing.length() {
        existing[i]
      } else {
        b'\x00'
      }
    })
  }
  let ok = @GLib.file_set_contents(p, out_bytes) catch { _ => false }
  if ok {
    src.length()
  } else {
    -1
  }
}

///|
pub fn LinuxCapBridge::file_panel_poll_done(self : LinuxCapBridge) -> String? {
  if self.files_done_queue.length() == 0 {
    None
  } else {
    Some(self.files_done_queue.remove(0))
  }
}
