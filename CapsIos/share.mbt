///|
/// Platform implementation of `opraying/caps/Share` (IosShareDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosShareDriver {
  headless : Bool
  mem : @caps_share.MemoryShareDriver
  fb : &@caps_share.ShareDriver
  mut active_safari : @SafariServices.SFSafariViewController?
  inbound_queue : Array[@caps_share.SharedInboundItem]
  inbound_listeners : Map[Int32, (@caps_share.SharedInboundItem) -> Unit]
  mut next_listener_id : Int32
}

///|
pub fn IosShareDriver::new(headless~ : Bool = false) -> IosShareDriver {
  let mem = @caps_share.MemoryShareDriver::new()
  {
    headless,
    mem,
    fb: mem,
    active_safari: None,
    inbound_queue: [],
    inbound_listeners: {},
    next_listener_id: 1,
  }
}

///|
pub fn IosShareDriver::fallback(
  self : IosShareDriver,
) -> @caps_share.MemoryShareDriver {
  self.mem
}

///|
pub fn IosShareDriver::push_inbound_share(
  self : IosShareDriver,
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
fn ios_share_root_vc() -> @UIKit.UIViewController? {
  if !@UIKit.is_uikit_available() {
    return None
  }
  @UIKit.UIApplication::shared_application()
  .bind(fn(app) { app.active_key_window() })
  .bind(fn(w) { w.root_view_controller() })
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn is_supported(self) {
  if self.headless {
    return self.fb.is_supported()
  }
  @UIKit.is_uikit_available()
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn share(self, content) {
  if self.headless {
    return self.fb.share(content)
  }
  let presenter = match ios_share_root_vc() {
    Some(vc) => vc
    None =>
      return @caps_share.ShareResult::Failed(
        "UIKit root UIViewController unavailable",
      )
  }
  let items = @Foundation.NSMutableArray::array()
  match content.text {
    Some(t) if t != "" =>
      items.add_object(@Foundation.NSString::of(t).as_nsobject())
    _ => ()
  }
  match content.url {
    Some(u) if u != "" =>
      match @Foundation.NSURL::url_with_string(u) {
        Some(ns_u) => items.add_object(ns_u.as_nsobject())
        None => items.add_object(@Foundation.NSString::of(u).as_nsobject())
      }
    _ => ()
  }
  for f in content.files {
    items.add_object(@Foundation.NSURL::file_url_with_path(f).as_nsobject())
  }
  let sheet = @UIKit.UIActivityViewController::alloc().init_with_activity_items(
    items.as_nsarray(),
  )
  presenter.present_view_controller(
    sheet.as_uiviewcontroller(),
    animated=true,
    completion=fn() { () },
  )
  @caps_share.ShareResult::Completed(Some("uikit.activity"))
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn can_compose_mail(
  self,
) {
  if self.headless {
    return self.fb.can_compose_mail()
  }
  if @MessageUI.MFMailComposeViewController::static_class() is Some(_) {
    @MessageUI.MFMailComposeViewController::can_send_mail()
  } else {
    false
  }
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn compose_mail(
  self,
  spec,
) {
  if self.headless {
    return self.fb.compose_mail(spec)
  }
  if !@caps_share.ShareDriver::can_compose_mail(self) {
    return @caps_share.ComposeOutcome::Unavailable(
      "MFMailComposeViewController cannot send mail on this device",
    )
  }
  let presenter = match ios_share_root_vc() {
    Some(vc) => vc
    None =>
      return @caps_share.ComposeOutcome::Unavailable(
        "No root UIViewController available to present mail composer",
      )
  }
  let vc = @MessageUI.MFMailComposeViewController::new()
  if spec.to.length() > 0 {
    vc.set_to_recipients(Some(ios_ns_string_array(spec.to)))
  }
  if spec.cc.length() > 0 {
    vc.set_cc_recipients(Some(ios_ns_string_array(spec.cc)))
  }
  if spec.bcc.length() > 0 {
    vc.set_bcc_recipients(Some(ios_ns_string_array(spec.bcc)))
  }
  vc.set_subject(spec.subject)
  vc.set_message_body(spec.body, is_html=spec.is_html)
  for att in spec.attachments {
    let url = @Foundation.NSURL::file_url_with_path(att.path)
    match @Foundation.NSData::data_with_contents_of_url(url) {
      Some(data) =>
        vc.add_attachment_data(
          data,
          mime_type=att.mime_type,
          file_name=att.filename,
        )
      None => ()
    }
  }
  presenter.present_view_controller(vc.as_uiviewcontroller(), animated=true, completion=fn() {
    ()
  })
  @caps_share.ComposeOutcome::Sent
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn can_compose_message(
  self,
) {
  if self.headless {
    return self.fb.can_compose_message()
  }
  if @MessageUI.MFMessageComposeViewController::static_class() is Some(_) {
    @MessageUI.MFMessageComposeViewController::can_send_text()
  } else {
    false
  }
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn compose_message(
  self,
  spec,
) {
  if self.headless {
    return self.fb.compose_message(spec)
  }
  if !@caps_share.ShareDriver::can_compose_message(self) {
    return @caps_share.ComposeOutcome::Unavailable(
      "MFMessageComposeViewController cannot send text on this device",
    )
  }
  let presenter = match ios_share_root_vc() {
    Some(vc) => vc
    None =>
      return @caps_share.ComposeOutcome::Unavailable(
        "No root UIViewController available to present message composer",
      )
  }
  let vc = @MessageUI.MFMessageComposeViewController::new()
  if spec.recipients.length() > 0 {
    vc.set_recipients(Some(ios_ns_string_array(spec.recipients)))
  }
  if spec.body != "" {
    vc.set_body(Some(@Foundation.NSString::of(spec.body)))
  }
  for att in spec.attachments {
    let url = @Foundation.NSURL::file_url_with_path(att.path)
    ignore(
      vc.add_attachment_url(
        url,
        with_alternate_filename=@Foundation.NSString::of(att.filename),
      ),
    )
  }
  presenter.present_view_controller(vc.as_uiviewcontroller(), animated=true, completion=fn() {
    ()
  })
  @caps_share.ComposeOutcome::Sent
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn open_in_app_browser(
  self,
  spec,
) {
  if self.headless {
    return self.fb.open_in_app_browser(spec)
  }
  if @SafariServices.SFSafariViewController::static_class() is None {
    return Err("SFSafariViewController unavailable on this runtime")
  }
  let url = match @Foundation.NSURL::url_with_string(spec.url) {
    Some(u) => u
    None => return Err("Invalid browser URL: \{spec.url}")
  }
  let presenter = match ios_share_root_vc() {
    Some(vc) => vc
    None =>
      return Err(
        "No root UIViewController available to present SFSafariViewController",
      )
  }
  let cfg = @SafariServices.SFSafariViewControllerConfiguration::new()
  cfg.set_enters_reader_if_available(spec.reader_mode)
  let safari = @SafariServices.SFSafariViewController::alloc().init_with_url_configuration(
    url, cfg,
  )
  let dismiss_style = match spec.dismiss_style {
    @caps_share.BrowserDismissStyle::Done =>
      @SafariServices.SFSafariViewControllerDismissButtonStyle::done()
    @caps_share.BrowserDismissStyle::Close =>
      @SafariServices.SFSafariViewControllerDismissButtonStyle::close()
    @caps_share.BrowserDismissStyle::Cancel =>
      @SafariServices.SFSafariViewControllerDismissButtonStyle::cancel()
  }
  safari.set_dismiss_button_style(dismiss_style)
  self.active_safari = Some(safari)
  presenter.present_view_controller(
    safari.as_uiviewcontroller(),
    animated=true,
    completion=fn() { () },
  )
  Ok(())
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn close_in_app_browser(
  self,
) {
  if self.headless {
    return self.fb.close_in_app_browser()
  }
  match self.active_safari {
    Some(safari) => {
      safari
      .as_uiviewcontroller()
      .dismiss_view_controller_animated(true, fn() { () })
      self.active_safari = None
      true
    }
    None => false
  }
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn drain_inbound_shares(
  self,
) {
  if self.headless {
    return self.fb.drain_inbound_shares()
  }
  let drained = self.inbound_queue.copy()
  self.inbound_queue.clear()
  drained
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn on_inbound_share(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_inbound_share(cb)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.inbound_listeners[id] = cb
  id
}

///|
pub impl @caps_share.ShareDriver for IosShareDriver with fn off_inbound_share(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_inbound_share(id)
  }
  if self.inbound_listeners.contains(id) {
    ignore(self.inbound_listeners.remove(id))
    true
  } else {
    false
  }
}

// ============================================================================
// 3. Bluetooth LE (`CoreBluetooth`: CBCentralManager / CBPeripheralManager)
// ============================================================================

///|
