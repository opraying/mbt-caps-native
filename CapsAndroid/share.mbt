///|
/// Platform implementation of `opraying/caps/Share` (AndroidShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidShareDriver {
  headless : Bool
  context : @AndroidContent.Context?
  priv mem : @caps_share.MemoryShareDriver
  priv inbound_queue : Array[@caps_share.SharedInboundItem]
  priv inbound_listeners : Map[Int32, (@caps_share.SharedInboundItem) -> Unit]
  priv mut next_inbound_id : Int32
}

///|
pub fn AndroidShareDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
) -> AndroidShareDriver {
  {
    headless,
    context,
    mem: @caps_share.MemoryShareDriver::new(supported=true),
    inbound_queue: [],
    inbound_listeners: {},
    next_inbound_id: 1,
  }
}

///|
/// Delivers an inbound share item (from an Android `ACTION_SEND` /
/// `ACTION_SEND_MULTIPLE` Activity intent) to the queue and active listeners.
pub fn AndroidShareDriver::deliver_inbound_share(
  self : AndroidShareDriver,
  item : @caps_share.SharedInboundItem,
) -> Unit {
  if self.headless {
    self.mem.push_inbound_share(item)
    return
  }
  self.inbound_queue.push(item)
  self.inbound_listeners.each(fn(_id, cb) { cb(item) })
}

///|
fn AndroidShareDriver::live_ctx(
  self : AndroidShareDriver,
) -> @AndroidContent.Context? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  match self.context {
    Some(c) => Some(c)
    None => get_android_context()
  }
}

///|
fn android_share_can_resolve_intent(
  ctx : @AndroidContent.Context,
  intent : @AndroidContent.Intent,
) -> Bool {
  let pm = @AndroidContentPm.PackageManager::from_jobject(ctx.package_manager())
  let res = pm.resolve_activity(intent, 0)
  @JniRuntime.check_jni() catch {
    _ => return false
  }
  res is Some(_)
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn is_supported(
  self,
) {
  if self.headless {
    return @caps_share.ShareDriver::is_supported(self.mem)
  }
  self.live_ctx() is Some(_)
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn share(
  self,
  content,
) {
  if self.headless {
    return @caps_share.ShareDriver::share(self.mem, content)
  }
  match self.live_ctx() {
    Some(ctx) => {
      let body = match (content.text, content.url) {
        (Some(t), Some(u)) if t != "" && u != "" => "\{t}\n\{u}"
        (Some(t), _) if t != "" => t
        (_, Some(u)) if u != "" => u
        _ => ""
      }
      let subject = content.title.unwrap_or("")
      let chooser = if subject != "" { subject } else { "Share" }
      if @AndroidContent.share_text(ctx, body, subject~, chooser_title=chooser) {
        @caps_share.ShareResult::Completed(Some("android.intent.action.SEND"))
      } else {
        @caps_share.ShareResult::Failed("Android share intent failed")
      }
    }
    None =>
      @caps_share.ShareResult::Failed(
        "Android share sheet unavailable: no live Android Context",
      )
  }
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn can_compose_mail(
  self,
) {
  if self.headless {
    return @caps_share.ShareDriver::can_compose_mail(self.mem)
  }
  match self.live_ctx() {
    None => false
    Some(ctx) => {
      let uri = @AndroidNet.Uri::parse("mailto:")
      let intent = @AndroidContent.Intent::new_string_uri(
        @AndroidContent.Intent_ACTION_SENDTO,
        uri,
      )
      android_share_can_resolve_intent(ctx, intent)
    }
  }
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn compose_mail(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::compose_mail(self.mem, spec)
  }
  let ctx = match self.live_ctx() {
    Some(c) => c
    None =>
      return @caps_share.ComposeOutcome::Unavailable(
        "Android mail composer unavailable: no live Android Context",
      )
  }
  let mailto_uri = @caps_share.build_mailto_uri(spec)
  let uri = @AndroidNet.Uri::parse(mailto_uri)
  let intent = @AndroidContent.Intent::new_string_uri(
    @AndroidContent.Intent_ACTION_SENDTO,
    uri,
  )
  if !android_share_can_resolve_intent(ctx, intent) {
    return @caps_share.ComposeOutcome::Unavailable(
      "No Android email app available to handle mailto: intent",
    )
  }
  if !spec.to.is_empty() {
    ignore(
      intent.put_extra_array_string(
        @AndroidContent.Intent_EXTRA_EMAIL,
        android_jstring_array(spec.to),
      ),
    )
  }
  if !spec.cc.is_empty() {
    ignore(
      intent.put_extra_array_string(
        @AndroidContent.Intent_EXTRA_CC,
        android_jstring_array(spec.cc),
      ),
    )
  }
  if !spec.bcc.is_empty() {
    ignore(
      intent.put_extra_array_string(
        @AndroidContent.Intent_EXTRA_BCC,
        android_jstring_array(spec.bcc),
      ),
    )
  }
  if spec.subject != "" {
    ignore(
      intent.put_extra(@AndroidContent.Intent_EXTRA_SUBJECT, Some(spec.subject)),
    )
  }
  if spec.body != "" {
    ignore(intent.put_extra(@AndroidContent.Intent_EXTRA_TEXT, Some(spec.body)))
  }
  ignore(intent.add_flags(@AndroidContent.Intent_FLAG_ACTIVITY_NEW_TASK))
  ctx.start_activity(intent)
  @JniRuntime.check_jni() catch {
    err =>
      return @caps_share.ComposeOutcome::Failed(
        "Android mail compose Intent failed: \{err}",
      )
  }
  @caps_share.ComposeOutcome::Sent
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn can_compose_message(
  self,
) {
  if self.headless {
    return @caps_share.ShareDriver::can_compose_message(self.mem)
  }
  match self.live_ctx() {
    None => false
    Some(ctx) => {
      let uri = @AndroidNet.Uri::parse("smsto:")
      let intent = @AndroidContent.Intent::new_string_uri(
        @AndroidContent.Intent_ACTION_SENDTO,
        uri,
      )
      android_share_can_resolve_intent(ctx, intent)
    }
  }
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn compose_message(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::compose_message(self.mem, spec)
  }
  let ctx = match self.live_ctx() {
    Some(c) => c
    None =>
      return @caps_share.ComposeOutcome::Unavailable(
        "Android SMS composer unavailable: no live Android Context",
      )
  }
  let sms_uri = @caps_share.build_sms_uri(spec)
  let uri = @AndroidNet.Uri::parse(sms_uri)
  let intent = @AndroidContent.Intent::new_string_uri(
    @AndroidContent.Intent_ACTION_SENDTO,
    uri,
  )
  if !android_share_can_resolve_intent(ctx, intent) {
    return @caps_share.ComposeOutcome::Unavailable(
      "No Android messaging app available to handle sms: intent",
    )
  }
  if spec.body != "" {
    ignore(intent.put_extra("sms_body", Some(spec.body)))
  }
  ignore(intent.add_flags(@AndroidContent.Intent_FLAG_ACTIVITY_NEW_TASK))
  ctx.start_activity(intent)
  @JniRuntime.check_jni() catch {
    err =>
      return @caps_share.ComposeOutcome::Failed(
        "Android SMS compose Intent failed: \{err}",
      )
  }
  @caps_share.ComposeOutcome::Sent
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn open_in_app_browser(
  self,
  spec,
) {
  if self.headless {
    return @caps_share.ShareDriver::open_in_app_browser(self.mem, spec)
  }
  let ctx = match self.live_ctx() {
    Some(c) => c
    None =>
      return Err(
        "Android Chrome Custom Tabs unavailable: no live Android Context",
      )
  }
  let builder = @AndroidxBrowserCustomtabs.CustomTabsIntent_Builder::new()
  ignore(builder.set_show_title(true))
  ignore(builder.set_url_bar_hiding_enabled(true))
  match spec.bar_tint_hex {
    Some(hex) if hex != "" => {
      let color = @AndroidGraphics.Color::parse_color(hex)
      let ok = try {
        @JniRuntime.check_jni()
        true
      } catch {
        _ => false
      }
      if ok {
        ignore(builder.set_toolbar_color(color))
      }
    }
    _ => ()
  }
  match spec.control_tint_hex {
    Some(hex) if hex != "" => {
      let color = @AndroidGraphics.Color::parse_color(hex)
      let ok = try {
        @JniRuntime.check_jni()
        true
      } catch {
        _ => false
      }
      if ok {
        ignore(builder.set_navigation_bar_color(color))
      }
    }
    _ => ()
  }
  let custom_tabs = builder.build()
  custom_tabs.open_url(ctx, spec.url) catch {
    err => return Err("Android Custom Tabs launch failed: \{err}")
  }
  Ok(())
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn close_in_app_browser(
  self,
) {
  if self.headless {
    return @caps_share.ShareDriver::close_in_app_browser(self.mem)
  }
  // Chrome Custom Tabs runs in the browser process and cannot be dismissed
  // programmatically by the launching Android app.
  false
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn drain_inbound_shares(
  self,
) {
  if self.headless {
    return @caps_share.ShareDriver::drain_inbound_shares(self.mem)
  }
  let out = self.inbound_queue.copy()
  self.inbound_queue.clear()
  out
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn on_inbound_share(
  self,
  cb,
) {
  if self.headless {
    return @caps_share.ShareDriver::on_inbound_share(self.mem, cb)
  }
  let id = self.next_inbound_id
  self.next_inbound_id += 1
  self.inbound_listeners[id] = cb
  id
}

///|
pub impl @caps_share.ShareDriver for AndroidShareDriver with fn off_inbound_share(
  self,
  id,
) {
  if self.headless {
    return @caps_share.ShareDriver::off_inbound_share(self.mem, id)
  }
  match self.inbound_listeners.get(id) {
    Some(_) => {
      ignore(self.inbound_listeners.remove(id))
      true
    }
    None => false
  }
}

///|
/// Android system proxy resolver reading JVM/Android `http.proxyHost`/`https.proxyHost`
/// system properties (`@JavaLang.System::get_property`).
