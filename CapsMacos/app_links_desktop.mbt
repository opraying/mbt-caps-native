///|
/// macOS desktop `SingleInstanceDriver` (PID-guarded lockfile in
/// `NSTemporaryDirectory()` + `NSDistributedNotificationCenter` IPC) and
/// `LoginItemDriver` (`ServiceManagement.SMAppService.mainAppService`).

///|
fn macos_sanitize_lock_id(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' ||
      ch == '.' {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  let s = sb.to_string()
  if s == "" {
    "app"
  } else {
    s
  }
}

///|
fn macos_lock_path(app_id : String) -> String {
  let tmp = @Foundation.ns_temporary_directory()
  let sep = if tmp.has_suffix("/") { "" } else { "/" }
  "\{tmp}\{sep}single-instance-\{macos_sanitize_lock_id(app_id)}.lock"
}

///|
fn macos_inbox_path(app_id : String) -> String {
  let tmp = @Foundation.ns_temporary_directory()
  let sep = if tmp.has_suffix("/") { "" } else { "/" }
  "\{tmp}\{sep}single-instance-\{macos_sanitize_lock_id(app_id)}.inbox.json"
}

///|
fn macos_parse_pid(s : String) -> Int32? {
  let t = s.trim().to_owned()
  if t == "" {
    return None
  }
  let mut acc = 0
  for ch in t {
    if ch >= '0' && ch <= '9' {
      acc = acc * 10 + (ch.to_int() - '0'.to_int())
    } else {
      return None
    }
  }
  if acc > 0 {
    Some(acc)
  } else {
    None
  }
}

///|
pub struct MacosSingleInstanceDriver {
  priv mem : @caps_app_links.MemorySingleInstanceDriver?
  priv held : Map[String, String]
}

///|
pub fn MacosSingleInstanceDriver::new(
  headless~ : Bool = false,
) -> MacosSingleInstanceDriver {
  let mem = if headless {
    Some(@caps_app_links.MemorySingleInstanceDriver::new())
  } else {
    None
  }
  { mem, held: Map([]), }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for MacosSingleInstanceDriver with fn try_acquire_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.SingleInstanceDriver::try_acquire_lock(m, app_id)
    None => ()
  }
  if self.held.contains(app_id) {
    return false
  }
  let path = macos_lock_path(app_id)
  let fm = @Foundation.NSFileManager::default_manager()
  let my_pid = @Foundation.NSProcessInfo::process_info().process_identifier()
  if fm.file_exists_at_path(path) {
    let existing_pid = match
      @Foundation.NSData::data_with_contents_of_file(path) {
      Some(d) => macos_parse_pid(@utf8.decode_lossy(d.to_bytes()[:]))
      None => None
    }
    match existing_pid {
      Some(pid) if pid == my_pid => return false
      Some(pid) =>
        match
          @AppKit.NSRunningApplication::running_application_with_process_identifier(
            pid,
          ) {
          Some(_) => return false
          None => {
            let url = @Foundation.NSURL::file_url_with_path(path)
            fm.remove_item_at_url(url) catch {
              _ => ()
            }
          }
        }
      None => ()
    }
  }
  let url = @Foundation.NSURL::file_url_with_path(path)
  let ok = @Foundation.NSData::from_bytes(@utf8.encode(my_pid.to_string())).write_to_url_atomically(
    url, true,
  )
  if ok {
    self.held.set(app_id, path)
  }
  ok
}

///|
pub impl @caps_app_links.SingleInstanceDriver for MacosSingleInstanceDriver with fn send_to_primary(
  self,
  app_id,
  payload,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.SingleInstanceDriver::send_to_primary(
        m, app_id, payload,
      )
    None => ()
  }
  let lock_p = macos_lock_path(app_id)
  let fm = @Foundation.NSFileManager::default_manager()
  if !fm.file_exists_at_path(lock_p) {
    return Err("no primary instance lock found for: \{app_id}")
  }
  let args_json : Array[Json] = []
  for a in payload.args {
    args_json.push(Json::string(a))
  }
  let obj : Map[String, Json] = Map([])
  obj.set("args", Json::array(args_json))
  obj.set("cwd", Json::string(payload.cwd))
  match payload.activation_token {
    Some(tok) => obj.set("activation_token", Json::string(tok))
    None => ()
  }
  let inbox = macos_inbox_path(app_id)
  let inbox_url = @Foundation.NSURL::file_url_with_path(inbox)
  if !@Foundation.NSData::from_bytes(
      @utf8.encode(Json::object(obj).stringify()),
    ).write_to_url_atomically(inbox_url, true) {
    return Err("failed to write second-instance payload inbox")
  }
  let center = @Foundation.NSDistributedNotificationCenter::default_center()
  let note_name = "dev.example.single_instance.\{macos_sanitize_lock_id(app_id)}"
  center
  .as_nsnotificationcenter()
  .post_name(note_name, Some(@Foundation.NSString::of(inbox).as_nsobject()))
  Ok(())
}

///|
pub impl @caps_app_links.SingleInstanceDriver for MacosSingleInstanceDriver with fn release_lock(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => {
      @caps_app_links.SingleInstanceDriver::release_lock(m, app_id)
      return
    }
    None => ()
  }
  match self.held.get(app_id) {
    Some(path) => {
      self.held.remove(app_id)
      let url = @Foundation.NSURL::file_url_with_path(path)
      @Foundation.NSFileManager::default_manager().remove_item_at_url(url) catch {
        _ => ()
      }
    }
    None => ()
  }
}

///|
pub struct MacosLoginItemDriver {
  priv mem : @caps_app_links.MemoryLoginItemDriver?
}

///|
pub fn MacosLoginItemDriver::new(
  headless~ : Bool = false,
) -> MacosLoginItemDriver {
  let mem = if headless {
    Some(@caps_app_links.MemoryLoginItemDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_app_links.LoginItemDriver for MacosLoginItemDriver with fn is_enabled(
  self,
  app_id,
) {
  match self.mem {
    Some(m) => return @caps_app_links.LoginItemDriver::is_enabled(m, app_id)
    None => ()
  }
  if !@apple_common.apple_has_app_bundle() ||
    @ServiceManagement.SMAppService::static_class() is None {
    return false
  }
  let st = @ServiceManagement.SMAppService::main_app_service().status()
  // SMAppServiceStatusEnabled == 1
  @Objc2Runtime.enum_to_i64(st) == 1L
}

///|
pub impl @caps_app_links.LoginItemDriver for MacosLoginItemDriver with fn set_enabled(
  self,
  app_id,
  enabled,
) {
  match self.mem {
    Some(m) =>
      return @caps_app_links.LoginItemDriver::set_enabled(m, app_id, enabled)
    None => ()
  }
  if !@apple_common.apple_has_app_bundle() {
    return Err("macOS SMAppService login item requires a signed .app bundle")
  }
  if @ServiceManagement.SMAppService::static_class() is None {
    return Err("ServiceManagement SMAppService is unavailable")
  }
  let svc = @ServiceManagement.SMAppService::main_app_service()
  try {
    if enabled {
      svc.register()
    } else {
      svc.unregister()
    }
    Ok(())
  } catch {
    e => Err("SMAppService login item update failed: \{e}")
  }
}
