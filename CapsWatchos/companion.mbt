///|
/// Native watchOS Companion (`WatchConnectivity` `WCSession`) and WidgetKit
/// Complications (`App Group JSON` + dynamic `WidgetCenter` reload via
/// `Objc2Runtime`) drivers.
///
/// Zero `Memory*Driver` fallbacks: when `WatchConnectivity` is unavailable on
/// the host (e.g. macOS test runner), `WatchOsCompanionDriver` returns honest
/// unsupported status/errors.

///|
let watchos_cc_seq : Ref[Int32] = { val: 0, }

///|
fn watchos_cc_next_class_name(prefix : String) -> String {
  watchos_cc_seq.val += 1
  "\{prefix}_\{watchos_cc_seq.val}"
}

///|
fn watchos_cc_now_ms() -> Int64 {
  (@Foundation.NSDate::date().time_interval_since1970() * 1000.0).to_int64()
}

///|
fn watchos_cc_trim_trailing_slash(path : String) -> String {
  if path.length() > 1 && path.has_suffix("/") {
    path[:path.length() - 1].to_owned()
  } else {
    path
  }
}

///|
fn watchos_cc_is_safe_segment(seg : String) -> Bool {
  let trimmed = seg.trim().to_owned()
  trimmed != "" &&
  !trimmed.contains("/") &&
  !trimmed.contains("\\") &&
  !trimmed.contains("..")
}

///|
fn watchos_cc_write_bytes_atomic(
  path : String,
  bytes : Bytes,
) -> Result[Unit, String] {
  let url = @Foundation.NSURL::file_url_with_path(path)
  match url.url_by_deleting_last_path_component() {
    Some(parent) =>
      try
        @Foundation.NSFileManager::default_manager().create_directory_at_url(
          parent,
          with_intermediate_directories=true,
        )
      catch {
        e => return Err("failed to create container directory: \{e}")
      } noraise {
        _ => ()
      }
    None => ()
  }
  if @Foundation.NSData::from_bytes(bytes).write_to_url_atomically(url, true) {
    Ok(())
  } else {
    Err("failed to write file atomically: \{path}")
  }
}

///|
fn watchos_cc_dict_to_json_string(dict : @Foundation.NSDictionary) -> String {
  let obj : Map[String, Json] = Map([])
  for k, v in dict.iter2() {
    let ks = match @Foundation.NSString::cast(k) {
      Some(s) => s.to_string()
      None => k.description().unwrap_or("")
    }
    if ks != "" {
      let val_json = match @Foundation.NSString::cast(v) {
        Some(s) => Json::string(s.to_string())
        None =>
          match @Objc2Runtime.cast(v) {
            Some(n) => Json::number((n : @Foundation.NSNumber).double_value())
            None => Json::string(v.description().unwrap_or(""))
          }
      }
      obj.set(ks, val_json)
    }
  }
  Json::object(obj).stringify()
}

///|
fn watchos_cc_json_to_nsdict(raw : String) -> @Foundation.NSDictionary {
  let trimmed = raw.trim().to_owned()
  if trimmed == "" {
    return @Foundation.NSDictionary::new()
  }
  let parsed : Result[Json, _] = Ok(@json.parse(trimmed)) catch { e => Err(e) }
  match parsed {
    Ok(Object(map)) => {
      let dict = @Foundation.NSMutableDictionary::new()
      map.each(fn(k, v) {
        let key_obj = @Foundation.NSString::of(k).as_nsobject()
        let val_obj : @Foundation.NSObject = match v {
          String(s) => @Foundation.NSString::of(s).as_nsobject()
          Number(n, ..) =>
            @Foundation.NSNumber::new_with_double(n).as_nsobject()
          True => @Foundation.NSNumber::new_with_bool(true).as_nsobject()
          False => @Foundation.NSNumber::new_with_bool(false).as_nsobject()
          Null => @Foundation.NSString::of("").as_nsobject()
          _ => @Foundation.NSString::of(v.stringify()).as_nsobject()
        }
        dict.set_object_for_key(val_obj, key_obj)
      })
      dict.as_nsdictionary()
    }
    _ =>
      @Foundation.NSDictionary::of_pairs([
        (@Foundation.NSString::of("payload"), @Foundation.NSString::of(raw)),
      ])
  }
}

///|
/// True when `WatchConnectivity` `WCSession` is loaded in this process and
/// reports `+[WCSession isSupported] == YES`.
pub fn is_watch_connectivity_available() -> Bool {
  @WatchConnectivity.WCSession::static_class() is Some(_) &&
  @WatchConnectivity.WCSession::is_supported()
}

///|
/// Platform implementation of `opraying/caps/Companion` (WatchOsCompanionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ============================================================================
// 1. WatchOsCompanionDriver (`WatchConnectivity` `WCSession`)
// ============================================================================

///|
/// Native watchOS `WatchConnectivity` (`WCSession`) companion sync driver.
/// Dynamically checks `WCSession::static_class()` so macOS host binaries link
/// and report honest `CompanionStatus::unsupported()` without hard-linking
/// `WatchConnectivity.framework`.
pub struct WatchOsCompanionDriver {
  mut session : @WatchConnectivity.WCSession?
  mut delegate : @WatchConnectivity.WCSessionDelegate?
  mut activated : Bool
  mut next_msg_seq : Int32
  mut next_listener_id : Int32
  mut last_app_context : String
  inbox_messages : Array[@caps_companion.CompanionMessage]
  inbox_user_info : Array[String]
  inbox_files : Array[@caps_companion.CompanionTransferredFile]
  pending_reply_handlers : Map[String, (@Foundation.NSDictionary?) -> Unit]
  message_listeners : Map[Int32, (@caps_companion.CompanionMessage) -> Unit]
  reply_listeners : Map[Int32, (String, String) -> Unit]
  context_listeners : Map[Int32, (String) -> Unit]
  file_listeners : Map[
    Int32,
    (@caps_companion.CompanionTransferredFile) -> Unit,
  ]
  reachability_listeners : Map[Int32, (@caps_companion.CompanionStatus) -> Unit]
}

///|
pub fn WatchOsCompanionDriver::new() -> WatchOsCompanionDriver {
  {
    session: None,
    delegate: None,
    activated: false,
    next_msg_seq: 0,
    next_listener_id: 1,
    last_app_context: "",
    inbox_messages: [],
    inbox_user_info: [],
    inbox_files: [],
    pending_reply_handlers: Map([]),
    message_listeners: Map([]),
    reply_listeners: Map([]),
    context_listeners: Map([]),
    file_listeners: Map([]),
    reachability_listeners: Map([]),
  }
}

///|
fn WatchOsCompanionDriver::snapshot_status(
  self : WatchOsCompanionDriver,
  s : @WatchConnectivity.WCSession,
) -> @caps_companion.CompanionStatus {
  ignore(self)
  let reachable = s.is_reachable()
  let companion_app_installed = s.is_companion_app_installed()
  let paired = s.activation_state() ==
    @WatchConnectivity.WCSessionActivationStateActivated ||
    companion_app_installed ||
    reachable
  @caps_companion.CompanionStatus::new(
    supported=true,
    paired~,
    companion_app_installed~,
    reachable~,
  )
}

///|
fn WatchOsCompanionDriver::emit_reachability(
  self : WatchOsCompanionDriver,
  st : @caps_companion.CompanionStatus,
) -> Unit {
  self.reachability_listeners.each(fn(_id, cb) { cb(st) })
}

///|
fn WatchOsCompanionDriver::ensure_session(
  self : WatchOsCompanionDriver,
) -> @WatchConnectivity.WCSession? {
  if !is_watch_connectivity_available() {
    return None
  }
  match self.session {
    Some(s) => Some(s)
    None => {
      let s = @WatchConnectivity.WCSession::default_session()
      let decl = @Objc2Runtime.ClassDecl::new(
        watchos_cc_next_class_name("HoltWatchWCSessionDelegate"),
      ).conform("WCSessionDelegate")
      let decl = @WatchConnectivity.WCSessionDelegate::on_activation_did_complete_with_state(
        decl,
        fn(_self, sess, state, _err) {
          self.activated = @Objc2Runtime.enum_to_i64(state) ==
            @WatchConnectivity.WCSessionActivationStateActivated
          self.emit_reachability(self.snapshot_status(sess))
        },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_session_reachability_did_change(
        decl,
        fn(_self, sess) { self.emit_reachability(self.snapshot_status(sess)) },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_session_companion_app_installed_did_change(
        decl,
        fn(_self, sess) { self.emit_reachability(self.snapshot_status(sess)) },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_session_did_receive_message(
        decl,
        fn(_self, _sess, dict) {
          self.next_msg_seq += 1
          let id = "wc_in_\{self.next_msg_seq}"
          let text = match
            dict.object_for_key(@Foundation.NSString::of("text").as_nsobject()) {
            Some(v) =>
              match @Foundation.NSString::cast(v) {
                Some(ns) => ns.to_string()
                None => watchos_cc_dict_to_json_string(dict)
              }
            None => watchos_cc_dict_to_json_string(dict)
          }
          let msg = @caps_companion.CompanionMessage::new(
            id,
            text,
            wants_reply=false,
            timestamp_ms=watchos_cc_now_ms(),
          )
          self.inbox_messages.push(msg)
          self.message_listeners.each(fn(_lid, cb) { cb(msg) })
        },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_message(
        decl,
        fn(_self, _sess, dict, reply_handler) {
          self.next_msg_seq += 1
          let id = "wc_in_\{self.next_msg_seq}"
          let text = match
            dict.object_for_key(@Foundation.NSString::of("text").as_nsobject()) {
            Some(v) =>
              match @Foundation.NSString::cast(v) {
                Some(ns) => ns.to_string()
                None => watchos_cc_dict_to_json_string(dict)
              }
            None => watchos_cc_dict_to_json_string(dict)
          }
          self.pending_reply_handlers.set(id, reply_handler)
          let msg = @caps_companion.CompanionMessage::new(
            id,
            text,
            wants_reply=true,
            timestamp_ms=watchos_cc_now_ms(),
          )
          self.inbox_messages.push(msg)
          self.message_listeners.each(fn(_lid, cb) { cb(msg) })
        },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_application_context(
        decl,
        fn(_self, _sess, dict) {
          let ctx_json = watchos_cc_dict_to_json_string(dict)
          self.last_app_context = ctx_json
          self.context_listeners.each(fn(_lid, cb) { cb(ctx_json) })
        },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_user_info(
        decl,
        fn(_self, _sess, dict) {
          let payload = watchos_cc_dict_to_json_string(dict)
          self.inbox_user_info.push(payload)
        },
      )
      let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_file(
        decl,
        fn(_self, _sess, wc_file) {
          let path = wc_file.file_url().path().unwrap_or("")
          let meta_json = match wc_file.metadata() {
            Some(m) => watchos_cc_dict_to_json_string(m.as_nsdictionary())
            None => "{}"
          }
          let item = @caps_companion.CompanionTransferredFile::new(
            path,
            metadata_json=meta_json,
            timestamp_ms=watchos_cc_now_ms(),
          )
          self.inbox_files.push(item)
          self.file_listeners.each(fn(_lid, cb) { cb(item) })
        },
      )
      match decl.instance() {
        Some(obj) => {
          let del = @WatchConnectivity.WCSessionDelegate::from_object(obj)
          self.delegate = Some(del)
          s.set_delegate(Some(del))
        }
        None => ()
      }
      s.activate_session()
      self.activated = s.activation_state() ==
        @WatchConnectivity.WCSessionActivationStateActivated
      self.session = Some(s)
      Some(s)
    }
  }
}

///|
/// Explicitly activates `WCSession` when available on watchOS. Returns `false`
/// on hosts where `WatchConnectivity` is absent.
pub fn WatchOsCompanionDriver::activate(self : WatchOsCompanionDriver) -> Bool {
  self.ensure_session() is Some(_)
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn status(
  self,
) {
  match self.ensure_session() {
    Some(s) => self.snapshot_status(s)
    None => @caps_companion.CompanionStatus::unsupported()
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn send_message(
  self,
  text,
  wants_reply,
) {
  match self.ensure_session() {
    None => Err("WatchConnectivity WCSession unavailable on this host")
    Some(s) => {
      if !s.is_reachable() {
        return Err("companion device is not reachable via WCSession")
      }
      self.next_msg_seq += 1
      let msg_id = "wc_out_\{self.next_msg_seq}"
      let payload = @Foundation.NSDictionary::of_pairs([
        (@Foundation.NSString::of("id"), @Foundation.NSString::of(msg_id)),
        (@Foundation.NSString::of("text"), @Foundation.NSString::of(text)),
      ])
      s.send_message(
        payload,
        reply_handler=fn(reply_dict) {
          if wants_reply {
            let reply_text = match
              reply_dict.object_for_key(
                @Foundation.NSString::of("text").as_nsobject(),
              ) {
              Some(v) =>
                match @Foundation.NSString::cast(v) {
                  Some(ns) => ns.to_string()
                  None => watchos_cc_dict_to_json_string(reply_dict)
                }
              None => watchos_cc_dict_to_json_string(reply_dict)
            }
            self.reply_listeners.each(fn(_lid, cb) { cb(msg_id, reply_text) })
          }
        },
        error_handler=fn(_err) { () },
      )
      Ok(msg_id)
    }
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn reply_to_message(
  self,
  message_id,
  reply_text,
) {
  match self.pending_reply_handlers.get(message_id) {
    Some(handler) => {
      ignore(self.pending_reply_handlers.remove(message_id))
      let dict = @Foundation.NSDictionary::of_pairs([
        (@Foundation.NSString::of("id"), @Foundation.NSString::of(message_id)),
        (@Foundation.NSString::of("text"), @Foundation.NSString::of(reply_text)),
      ])
      handler(Some(dict))
      Ok(())
    }
    None =>
      if !is_watch_connectivity_available() {
        Err("WatchConnectivity WCSession unavailable on this host")
      } else {
        Err("no pending WCSession reply handler for message: \{message_id}")
      }
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn queue_user_info(
  self,
  user_info_json,
) {
  match self.ensure_session() {
    None => Err("WatchConnectivity WCSession unavailable on this host")
    Some(s) => {
      let dict = watchos_cc_json_to_nsdict(user_info_json)
      ignore(s.transfer_user_info(dict))
      Ok(())
    }
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn drain_user_info(
  self,
) {
  let out = self.inbox_user_info.copy()
  self.inbox_user_info.clear()
  out
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn set_application_context(
  self,
  context_json,
) {
  match self.ensure_session() {
    None => Err("WatchConnectivity WCSession unavailable on this host")
    Some(s) => {
      let dict = watchos_cc_json_to_nsdict(context_json)
      try s.update_application_context(dict) catch {
        e => Err("WCSession updateApplicationContext failed: \{e}")
      } noraise {
        _ => Ok(())
      }
    }
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn get_application_context(
  self,
) {
  match self.ensure_session() {
    None => ""
    Some(s) => {
      let received = s.received_application_context().as_nsdictionary()
      if received.count() > 0UL {
        watchos_cc_dict_to_json_string(received)
      } else {
        self.last_app_context
      }
    }
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn transfer_file(
  self,
  path,
  metadata_json,
) {
  match self.ensure_session() {
    None => Err("WatchConnectivity WCSession unavailable on this host")
    Some(s) => {
      if path.trim().to_owned() == "" {
        return Err("transfer_file path must not be empty")
      }
      let url = @Foundation.NSURL::file_url_with_path(path)
      let meta = if metadata_json.trim().to_owned() == "" {
        None
      } else {
        Some(watchos_cc_json_to_nsdict(metadata_json))
      }
      ignore(
        match meta {
          Some(m) => s.transfer_file(url, metadata=m)
          None => s.transfer_file(url)
        },
      )
      Ok(())
    }
  }
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn drain_messages(
  self,
) {
  let out = self.inbox_messages.copy()
  self.inbox_messages.clear()
  out
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn drain_files(
  self,
) {
  let out = self.inbox_files.copy()
  self.inbox_files.clear()
  out
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn on_message(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.message_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn off_message(
  self,
  id,
) {
  ignore(self.message_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn on_reply(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.reply_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn off_reply(
  self,
  id,
) {
  ignore(self.reply_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn on_application_context(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.context_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn off_application_context(
  self,
  id,
) {
  ignore(self.context_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn on_file_received(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.file_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn off_file_received(
  self,
  id,
) {
  ignore(self.file_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn on_reachability_change(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.reachability_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for WatchOsCompanionDriver with fn off_reachability_change(
  self,
  id,
) {
  ignore(self.reachability_listeners.remove(id))
}

// ============================================================================
// 2. WatchOsExtensionsDriver (WidgetKit Complications + App Group JSON)
// ============================================================================

///|
/// Triggers `WidgetCenter.shared.reloadAllTimelines()` or
/// `WidgetCenter.shared.reloadTimelines(ofKind:)` dynamically via ObjC runtime
/// if `WidgetKit` / `ChronoServices` Objective-C classes are loaded.
/// Safe no-op on macOS test hosts without WidgetKit loaded.
fn watchos_reload_widget_center(kind : String?) -> Bool {
  let cls_opt = match
    @Objc2Runtime.adopt_class(@Objc2Runtime.class_get(b"WidgetCenter")) {
    Some(c) => Some(c)
    None =>
      @Objc2Runtime.adopt_class(@Objc2Runtime.class_get(b"CHSWidgetCenter"))
  }
  guard cls_opt is Some(cls) else { return false }
  let sel_responds = @Objc2Runtime.sel_register(b"respondsToSelector:")
  let sel_shared_center = @Objc2Runtime.sel_register(b"sharedCenter")
  let sel_shared = @Objc2Runtime.sel_register(b"shared")
  let center_opt = if @Objc2Runtime.msg_send_bool_sel_class(
      cls, sel_responds, sel_shared_center,
    ) {
    @Objc2Runtime.msg_send_id(cls, sel_shared_center, @Objc2Runtime.Other)
  } else if @Objc2Runtime.msg_send_bool_sel_class(cls, sel_responds, sel_shared) {
    @Objc2Runtime.msg_send_id(cls, sel_shared, @Objc2Runtime.Other)
  } else {
    None
  }
  guard center_opt is Some(center) else { return false }
  match kind {
    Some(k) if k.trim().to_owned() != "" => {
      let sel_kind = @Objc2Runtime.sel_register(b"reloadTimelinesOfKind:")
      if @Objc2Runtime.msg_send_bool_sel(center, sel_responds, sel_kind) {
        @Objc2Runtime.msg_send_void_id(
          center,
          sel_kind,
          @Foundation.NSString::of(k).as_object(),
        )
        return true
      }
      false
    }
    _ => {
      let sel_all = @Objc2Runtime.sel_register(b"reloadAllTimelines")
      if @Objc2Runtime.msg_send_bool_sel(center, sel_responds, sel_all) {
        @Objc2Runtime.msg_send_void(center, sel_all)
        return true
      }
      false
    }
  }
}

///|
/// Native watchOS 10+ WidgetKit Complications & Smart Stack extensions driver.
/// Persists `Corner` / `Circular` / `Rectangular` / `Inline` / `ExtraLarge`
/// complications and widget timelines to App Group container JSON and reloads
/// `WidgetCenter` via `Objc2Runtime`. Returns honest `Err` for Wear OS tiles
/// and iOS-only Live Activities / Shortcuts / BackgroundAssets.
