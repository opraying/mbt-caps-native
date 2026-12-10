///|
/// Platform implementation of `opraying/caps/Companion` (IosCompanionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit iOS companion driver (`IosCompanionDriver`) over Apple
/// `WatchConnectivity` (`WCSession` + `WCSessionDelegate` via
/// `opraying/objc2/WatchConnectivity` and `@Objc2Runtime` dynamic class lookup).
///
/// Because `WatchConnectivity.framework` is absent on macOS hosts, every live
/// session call checks `@WatchConnectivity.WCSession::static_class() is Some(_)`
/// and `WCSession::is_supported()` dynamically without hard-linking the
/// framework. When unavailable on a host or unsupported device (e.g. iPad) with
/// `headless=false`, the driver returns honest `supported=false` / `Err(...)`.
/// `MemoryCompanionDriver` is only used when `headless == true`.

///|
let ios_companion_class_seq : Ref[Int32] = { val: 0, }

///|
fn ios_next_companion_class_name(prefix : String) -> String {
  ios_companion_class_seq.val += 1
  "\{prefix}_\{ios_companion_class_seq.val}"
}

///|
fn ios_companion_now_ms() -> Int64 {
  (@Foundation.NSDate::date().time_interval_since1970() * 1000.0).to_int64()
}

///|
fn ios_companion_json_to_nsdictionary(
  json_str : String,
) -> @Foundation.NSDictionary {
  let bytes = @utf8.encode(json_str)
  let data = @Foundation.NSData::from_bytes(bytes)
  try @Foundation.NSJSONSerialization::json_object_with_data(data) catch {
    _ =>
      @Foundation.NSDictionary::of_pairs([
        (
          @Foundation.NSString::of("payload"),
          @Foundation.NSString::of(json_str),
        ),
      ])
  } noraise {
    obj =>
      match (@Objc2Runtime.cast(obj) : @Foundation.NSDictionary?) {
        Some(dict) => dict
        None =>
          @Foundation.NSDictionary::of_pairs([
            (
              @Foundation.NSString::of("payload"),
              @Foundation.NSString::of(json_str),
            ),
          ])
      }
  }
}

///|
fn ios_companion_nsdictionary_to_json(
  dict : @Foundation.NSDictionary,
) -> String {
  if dict.count() == 0UL {
    return "{}"
  }
  let obj = dict.as_nsobject()
  if !@Foundation.NSJSONSerialization::is_valid_json_object(obj) {
    return Json::object({ "description": Json::string(dict.description()) }).stringify()
  }
  try @Foundation.NSJSONSerialization::data_with_json_object(obj) catch {
    _ => "{}"
  } noraise {
    data =>
      try @utf8.decode(data.to_bytes()) catch {
        _ => "{}"
      } noraise {
        s => s
      }
  }
}

///|
fn ios_companion_dict_string(
  dict : @Foundation.NSDictionary,
  key : String,
) -> String? {
  match dict.object_for_key(@Foundation.NSString::of(key).as_nsobject()) {
    None => None
    Some(obj) =>
      match (@Objc2Runtime.cast(obj) : @Foundation.NSString?) {
        Some(ns) => Some(ns.to_string())
        None => obj.description()
      }
  }
}

///|
/// Native iOS `WatchConnectivity` (`WCSession`) companion driver.
pub struct IosCompanionDriver {
  headless : Bool
  priv mem : @caps_companion.MemoryCompanionDriver
  priv mut delegate : @WatchConnectivity.WCSessionDelegate?
  priv mut activated : Bool
  priv mut next_msg_seq : Int32
  priv mut next_listener_id : Int32
  priv inbox_messages : Array[@caps_companion.CompanionMessage]
  priv inbox_user_info : Array[String]
  priv inbox_files : Array[@caps_companion.CompanionTransferredFile]
  priv pending_reply_handlers : Map[String, (@Foundation.NSDictionary?) -> Unit]
  priv mut cached_app_context : String
  priv message_listeners : Map[
    Int32,
    (@caps_companion.CompanionMessage) -> Unit,
  ]
  priv reply_listeners : Map[Int32, (String, String) -> Unit]
  priv context_listeners : Map[Int32, (String) -> Unit]
  priv file_listeners : Map[
    Int32,
    (@caps_companion.CompanionTransferredFile) -> Unit,
  ]
  priv reachability_listeners : Map[
    Int32,
    (@caps_companion.CompanionStatus) -> Unit,
  ]
}

///|
/// Creates a new `IosCompanionDriver`. `MemoryCompanionDriver` is only active
/// when `headless == true`.
pub fn IosCompanionDriver::new(headless~ : Bool = false) -> IosCompanionDriver {
  {
    headless,
    mem: @caps_companion.MemoryCompanionDriver::new(),
    delegate: None,
    activated: false,
    next_msg_seq: 0,
    next_listener_id: 1,
    inbox_messages: [],
    inbox_user_info: [],
    inbox_files: [],
    pending_reply_handlers: Map([]),
    cached_app_context: "{}",
    message_listeners: Map([]),
    reply_listeners: Map([]),
    context_listeners: Map([]),
    file_listeners: Map([]),
    reachability_listeners: Map([]),
  }
}

///|
/// Returns the headless `MemoryCompanionDriver` backing `headless == true` runs.
pub fn IosCompanionDriver::fallback(
  self : IosCompanionDriver,
) -> @caps_companion.MemoryCompanionDriver {
  self.mem
}

///|
/// Returns `true` when `WCSession` is dynamically resolvable in the ObjC runtime
/// and `WCSession.isSupported` reports `true` (always `false` on macOS host).
pub fn IosCompanionDriver::is_wc_available(self : IosCompanionDriver) -> Bool {
  if self.headless {
    return false
  }
  @WatchConnectivity.WCSession::static_class() is Some(_) &&
  @WatchConnectivity.WCSession::is_supported()
}

///|
/// Returns `true` when the `WCSessionDelegate` instance has been registered.
pub fn IosCompanionDriver::has_delegate(self : IosCompanionDriver) -> Bool {
  self.delegate is Some(_)
}

///|
fn IosCompanionDriver::next_msg_id(self : IosCompanionDriver) -> String {
  self.next_msg_seq += 1
  "wc_msg_\{self.next_msg_seq}"
}

///|
fn IosCompanionDriver::alloc_listener_id(self : IosCompanionDriver) -> Int32 {
  let id = self.next_listener_id
  self.next_listener_id += 1
  id
}

///|
fn IosCompanionDriver::status_from_session(
  session : @WatchConnectivity.WCSession,
) -> @caps_companion.CompanionStatus {
  @caps_companion.CompanionStatus::new(
    supported=true,
    paired=session.is_paired(),
    companion_app_installed=session.is_watch_app_installed(),
    reachable=session.is_reachable(),
  )
}

///|
fn IosCompanionDriver::notify_reachability(
  self : IosCompanionDriver,
  session : @WatchConnectivity.WCSession,
) -> Unit {
  let st = IosCompanionDriver::status_from_session(session)
  self.reachability_listeners.each(fn(_id, cb) { cb(st) })
}

///|
fn IosCompanionDriver::handle_incoming_message(
  self : IosCompanionDriver,
  dict : @Foundation.NSDictionary,
  reply_handler : ((@Foundation.NSDictionary?) -> Unit)?,
) -> Unit {
  let msg_id = match ios_companion_dict_string(dict, "id") {
    Some(id) if id.trim().to_owned() != "" => id
    _ => self.next_msg_id()
  }
  let text = match ios_companion_dict_string(dict, "text") {
    Some(t) => t
    None => ios_companion_nsdictionary_to_json(dict)
  }
  let wants_reply = reply_handler is Some(_)
  match reply_handler {
    Some(handler) => self.pending_reply_handlers.set(msg_id, handler)
    None => ()
  }
  let msg = @caps_companion.CompanionMessage::new(
    msg_id,
    text,
    wants_reply~,
    timestamp_ms=ios_companion_now_ms(),
  )
  self.inbox_messages.push(msg)
  self.message_listeners.each(fn(_id, cb) { cb(msg) })
}

///|
fn IosCompanionDriver::ensure_activated(
  self : IosCompanionDriver,
) -> @WatchConnectivity.WCSession? {
  if !self.is_wc_available() {
    return None
  }
  let session = @WatchConnectivity.WCSession::default_session()
  if !self.activated {
    let decl = @Objc2Runtime.ClassDecl::new(
      ios_next_companion_class_name("CapsWCSessionDelegate"),
    ).conform("WCSessionDelegate")
    let decl = @WatchConnectivity.WCSessionDelegate::on_activation_did_complete_with_state(
      decl,
      fn(_del, s, _state, _err) { self.notify_reachability(s) },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_session_did_become_inactive(
      decl,
      fn(_del, s) { self.notify_reachability(s) },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_session_did_deactivate(
      decl,
      fn(_del, s) {
        // Re-activate to support switching between multiple paired Apple Watches.
        s.activate_session()
        self.notify_reachability(s)
      },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_session_watch_state_did_change(
      decl,
      fn(_del, s) { self.notify_reachability(s) },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_session_reachability_did_change(
      decl,
      fn(_del, s) { self.notify_reachability(s) },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_session_did_receive_message(
      decl,
      fn(_del, _s, msg_dict) { self.handle_incoming_message(msg_dict, None) },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_message(
      decl,
      fn(_del, _s, msg_dict, reply) {
        self.handle_incoming_message(msg_dict, Some(reply))
      },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_application_context(
      decl,
      fn(_del, _s, ctx_dict) {
        let json_str = ios_companion_nsdictionary_to_json(ctx_dict)
        self.cached_app_context = json_str
        self.context_listeners.each(fn(_id, cb) { cb(json_str) })
      },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_user_info(
      decl,
      fn(_del, _s, user_info_dict) {
        self.inbox_user_info.push(
          ios_companion_nsdictionary_to_json(user_info_dict),
        )
      },
    )
    let decl = @WatchConnectivity.WCSessionDelegate::on_did_receive_file(decl, fn(
      _del,
      _s,
      wc_file,
    ) {
      let path = wc_file.file_url().path().unwrap_or("")
      let meta_json = match wc_file.metadata() {
        Some(m) => ios_companion_nsdictionary_to_json(m.as_nsdictionary())
        None => "{}"
      }
      let item = @caps_companion.CompanionTransferredFile::new(
        path,
        metadata_json=meta_json,
        timestamp_ms=ios_companion_now_ms(),
      )
      self.inbox_files.push(item)
      self.file_listeners.each(fn(_id, cb) { cb(item) })
    })
    match decl.instance() {
      Some(obj) => {
        let del = @WatchConnectivity.WCSessionDelegate::from_object(obj)
        self.delegate = Some(del)
        session.set_delegate(Some(del))
      }
      None => ()
    }
    session.activate_session()
    self.activated = true
  }
  Some(session)
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn status(
  self,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::status(self.mem)
  }
  match self.ensure_activated() {
    Some(session) => IosCompanionDriver::status_from_session(session)
    None => @caps_companion.CompanionStatus::unsupported()
  }
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn send_message(
  self,
  text,
  wants_reply,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::send_message(
      self.mem,
      text,
      wants_reply,
    )
  }
  let session = match self.ensure_activated() {
    Some(s) => s
    None => return Err("WatchConnectivity WCSession unavailable")
  }
  if !session.is_reachable() {
    return Err("WatchConnectivity counterpart is not reachable")
  }
  let msg_id = self.next_msg_id()
  let dict = @Foundation.NSDictionary::of_pairs([
    (@Foundation.NSString::of("id"), @Foundation.NSString::of(msg_id)),
    (@Foundation.NSString::of("text"), @Foundation.NSString::of(text)),
    (
      @Foundation.NSString::of("wants_reply"),
      @Foundation.NSString::of(if wants_reply { "true" } else { "false" }),
    ),
  ])
  session.send_message(
    dict,
    reply_handler=fn(reply_dict) {
      let reply_text = match ios_companion_dict_string(reply_dict, "text") {
        Some(t) => t
        None => ios_companion_nsdictionary_to_json(reply_dict)
      }
      self.reply_listeners.each(fn(_id, cb) { cb(msg_id, reply_text) })
    },
    error_handler=fn(_err) { () },
  )
  Ok(msg_id)
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn reply_to_message(
  self,
  message_id,
  text,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::reply_to_message(
      self.mem,
      message_id,
      text,
    )
  }
  match self.pending_reply_handlers.get(message_id) {
    Some(handler) => {
      ignore(self.pending_reply_handlers.remove(message_id))
      let dict = @Foundation.NSDictionary::of_pairs([
        (@Foundation.NSString::of("id"), @Foundation.NSString::of(message_id)),
        (@Foundation.NSString::of("text"), @Foundation.NSString::of(text)),
      ])
      handler(Some(dict))
      Ok(())
    }
    None =>
      if self.ensure_activated() is None {
        Err("WatchConnectivity WCSession unavailable")
      } else {
        Err(
          "no pending WatchConnectivity reply handler for message: \{message_id}",
        )
      }
  }
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn queue_user_info(
  self,
  payload_json,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::queue_user_info(
      self.mem,
      payload_json,
    )
  }
  let session = match self.ensure_activated() {
    Some(s) => s
    None => return Err("WatchConnectivity WCSession unavailable")
  }
  let dict = ios_companion_json_to_nsdictionary(payload_json)
  ignore(session.transfer_user_info(dict))
  Ok(())
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn drain_user_info(
  self,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::drain_user_info(self.mem)
  }
  let out = self.inbox_user_info.copy()
  self.inbox_user_info.clear()
  out
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn set_application_context(
  self,
  context_json,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::set_application_context(
      self.mem,
      context_json,
    )
  }
  let session = match self.ensure_activated() {
    Some(s) => s
    None => return Err("WatchConnectivity WCSession unavailable")
  }
  let dict = ios_companion_json_to_nsdictionary(context_json)
  try session.update_application_context(dict) catch {
    err => Err("WCSession.updateApplicationContext failed: \{err}")
  } noraise {
    _ => {
      self.cached_app_context = context_json
      Ok(())
    }
  }
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn get_application_context(
  self,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::get_application_context(self.mem)
  }
  match self.ensure_activated() {
    Some(session) => {
      let received = session.received_application_context().as_nsdictionary()
      if received.count() > 0UL {
        let json_str = ios_companion_nsdictionary_to_json(received)
        self.cached_app_context = json_str
        json_str
      } else {
        self.cached_app_context
      }
    }
    None => self.cached_app_context
  }
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn transfer_file(
  self,
  path,
  metadata_json,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::transfer_file(
      self.mem,
      path,
      metadata_json,
    )
  }
  if path.trim().to_owned() == "" {
    return Err("transfer_file path must not be empty")
  }
  let session = match self.ensure_activated() {
    Some(s) => s
    None => return Err("WatchConnectivity WCSession unavailable")
  }
  let url = @Foundation.NSURL::file_path(path)
  if metadata_json.trim().to_owned() == "" ||
    metadata_json.trim().to_owned() == "{}" {
    ignore(session.transfer_file(url))
  } else {
    let meta = ios_companion_json_to_nsdictionary(metadata_json)
    ignore(session.transfer_file(url, metadata=meta))
  }
  Ok(())
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn drain_messages(
  self,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::drain_messages(self.mem)
  }
  let out = self.inbox_messages.copy()
  self.inbox_messages.clear()
  out
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn drain_files(
  self,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::drain_files(self.mem)
  }
  let out = self.inbox_files.copy()
  self.inbox_files.clear()
  out
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn on_message(
  self,
  cb,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::on_message(self.mem, cb)
  }
  ignore(self.ensure_activated())
  let id = self.alloc_listener_id()
  self.message_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn off_message(
  self,
  id,
) {
  if self.headless {
    @caps_companion.CompanionDriver::off_message(self.mem, id)
    return
  }
  ignore(self.message_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn on_reply(
  self,
  cb,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::on_reply(self.mem, cb)
  }
  ignore(self.ensure_activated())
  let id = self.alloc_listener_id()
  self.reply_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn off_reply(
  self,
  id,
) {
  if self.headless {
    @caps_companion.CompanionDriver::off_reply(self.mem, id)
    return
  }
  ignore(self.reply_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn on_application_context(
  self,
  cb,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::on_application_context(self.mem, cb)
  }
  ignore(self.ensure_activated())
  let id = self.alloc_listener_id()
  self.context_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn off_application_context(
  self,
  id,
) {
  if self.headless {
    @caps_companion.CompanionDriver::off_application_context(self.mem, id)
    return
  }
  ignore(self.context_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn on_file_received(
  self,
  cb,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::on_file_received(self.mem, cb)
  }
  ignore(self.ensure_activated())
  let id = self.alloc_listener_id()
  self.file_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn off_file_received(
  self,
  id,
) {
  if self.headless {
    @caps_companion.CompanionDriver::off_file_received(self.mem, id)
    return
  }
  ignore(self.file_listeners.remove(id))
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn on_reachability_change(
  self,
  cb,
) {
  if self.headless {
    return @caps_companion.CompanionDriver::on_reachability_change(self.mem, cb)
  }
  ignore(self.ensure_activated())
  let id = self.alloc_listener_id()
  self.reachability_listeners.set(id, cb)
  id
}

///|
pub impl @caps_companion.CompanionDriver for IosCompanionDriver with fn off_reachability_change(
  self,
  id,
) {
  if self.headless {
    @caps_companion.CompanionDriver::off_reachability_change(self.mem, id)
    return
  }
  ignore(self.reachability_listeners.remove(id))
}
