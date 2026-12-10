///|
/// Platform implementation of `opraying/caps` (recent_docs) (MacosRecentDocsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosRecentDocsDriver {
  headless : Bool
  mem_entries : Array[@caps_desktop_io.RecentDocumentEntry]
}

///|
pub fn MacosRecentDocsDriver::new(
  headless~ : Bool = false,
) -> MacosRecentDocsDriver {
  { headless, mem_entries: [], }
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for MacosRecentDocsDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for MacosRecentDocsDriver with fn add_recent(
  self,
  entry,
) {
  if entry.path == "" {
    return false
  }
  if self.headless {
    let filtered : Array[@caps_desktop_io.RecentDocumentEntry] = [entry]
    for e in self.mem_entries {
      if e.path != entry.path {
        filtered.push(e)
      }
    }
    self.mem_entries.clear()
    for e in filtered {
      self.mem_entries.push(e)
    }
    return true
  }
  let url = @Foundation.NSURL::file_url_with_path(entry.path)
  @AppKit.NSDocumentController::shared_document_controller().note_new_recent_document_url(
    url,
  )
  true
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for MacosRecentDocsDriver with fn list_recent(
  self,
  limit,
) {
  let max_n = if limit <= 0 { 20 } else { limit }
  if self.headless {
    let out : Array[@caps_desktop_io.RecentDocumentEntry] = []
    for i = 0; i < self.mem_entries.length() && out.length() < max_n; i = i + 1 {
      out.push(self.mem_entries[i])
    }
    return out
  }
  let urls = @AppKit.NSDocumentController::shared_document_controller()
    .recent_document_urls()
    .as_nsarray()
    .to_objects()
  let out : Array[@caps_desktop_io.RecentDocumentEntry] = []
  for obj in urls {
    if out.length() >= max_n {
      break
    }
    match (@Objc2Runtime.cast(obj) : @Foundation.NSURL?) {
      Some(u) =>
        match u.path_str() {
          Some(path) if path != "" => {
            let name = u.last_path_component().unwrap_or(path)
            out.push(
              @caps_desktop_io.RecentDocumentEntry::new(path, display_name=name),
            )
          }
          _ => ()
        }
      None => ()
    }
  }
  out
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for MacosRecentDocsDriver with fn clear_recent(
  self,
) {
  if self.headless {
    self.mem_entries.clear()
    return true
  }
  @AppKit.NSDocumentController::shared_document_controller().clear_recent_documents()
  true
}

// ============================================================================
// Host-safe inline tests (headless + honest non-headless paths)
// ============================================================================

///|
test "MacosPhotosDriver, MacosImageEditDriver, MacosAnalyticsDriver, MacosRecentDocsDriver" {
  // Photos headless + honest macOS manage_limited_library Err
  let photos_h_drv = MacosPhotosDriver::new(headless=true)
  let photos_h = @caps_photos.PhotosHost::new(photos_h_drv)
  assert_eq(
    photos_h.access_status(),
    @caps_photos.PhotoAccessStatus::Authorized,
  )
  photos_h_drv
  .fallback()
  .set_access_status(@caps_photos.PhotoAccessStatus::Limited)
  assert_true(photos_h.manage_limited_library() is Ok(_))
  let photos_nat = @caps_photos.PhotosHost::new(
    MacosPhotosDriver::new(headless=false),
  )
  assert_eq(
    photos_nat.manage_limited_library(),
    Err("limited library picker is iOS-only"),
  )

  // ImageEdit real CoreGraphics + ImageIO PNG/JPEG round-trip on disk
  let ie_nat = @caps_imageedit.ImageEditHost::new(
    macos_image_edit_driver(headless=false),
  )
  assert_true(ie_nat.is_native_codec_available())
  let src_png = match
    @caps_imageedit.RgbaImage::solid(4, 4, b'\xFF', b'\x40', b'\x20', b'\xFF') {
    Ok(img) => @caps_imageedit.encode_rgba_png(img)
    Err(_) => b""
  }
  let src_path = "/tmp/app-macos-ie-src.png"
  let dst_png = "/tmp/app-macos-ie-dst.png"
  let dst_jpg = "/tmp/app-macos-ie-dst.jpg"
  assert_true(
    @Foundation.NSData::from_bytes(src_png).write_to_url_atomically(
      @Foundation.NSURL::file_url_with_path(src_path),
      true,
    ),
  )
  assert_eq(
    ie_nat.edit_image_file(
      src_path,
      dst_png,
      [@caps_imageedit.ImageEditOp::Crop(0, 0, 2, 3)],
      @caps_imageedit.ImageOutputFormat::Png,
    ),
    Ok((2, 3)),
  )
  assert_eq(
    ie_nat.edit_image_file(
      src_path,
      dst_jpg,
      [@caps_imageedit.ImageEditOp::Rotate90(1)],
      @caps_imageedit.ImageOutputFormat::Jpeg(85),
    ),
    Ok((4, 4)),
  )
  let fm = @Foundation.NSFileManager::default_manager()
  ignore(fm.remove_item_at_path(src_path)) catch {
    _ => ()
  }
  ignore(fm.remove_item_at_path(dst_png)) catch {
    _ => ()
  }
  ignore(fm.remove_item_at_path(dst_jpg)) catch {
    _ => ()
  }

  // Analytics real NSUserDefaults-backed persistence & GA4 flush
  let prefix = "app.test.macos.analytics."
  let ana = @caps_analytics.AnalyticsHost::new(
    MacosAnalyticsDriver::new(headless=false, defaults_prefix=prefix),
  )
  assert_true(ana.app_instance_id() is Some(_))
  assert_true(ana.set_user_id(Some("mac-u1")))
  assert_true(
    ana.set_consent(
      @caps_analytics.AnalyticsConsent::new(
        analytics_storage=@caps_analytics.ConsentState::Granted,
      ),
    ),
  )
  assert_true(
    ana.log_event(@caps_analytics.AnalyticsEvent::new("doc_opened")) is Ok(_),
  )
  let payload = ana.flush_ga4_payload()
  assert_true(
    match payload {
      Ok(j) => j.contains("doc_opened") && j.contains("mac-u1")
      Err(_) => false
    },
  )
  let defs = @Foundation.NSUserDefaults::standard_user_defaults()
  defs.remove(prefix + "app_instance_id")
  defs.remove(prefix + "user_id")
  defs.remove(prefix + "enabled")
  defs.remove(prefix + "consent.analytics_storage")
  defs.remove(prefix + "consent.ad_storage")
  defs.remove(prefix + "consent.ad_user_data")
  defs.remove(prefix + "consent.ad_personalization")

  // RecentDocs headless round-trip
  let rd = @caps_desktop_io.RecentDocsHost::new(
    MacosRecentDocsDriver::new(headless=true),
  )
  assert_true(rd.is_supported())
  assert_true(
    rd.add_recent(
      @caps_desktop_io.RecentDocumentEntry::new(
        "/tmp/a.txt",
        display_name="a.txt",
      ),
    ),
  )
  assert_eq(rd.list_recent(5).length(), 1)
  assert_true(rd.clear_recent())
  assert_eq(rd.list_recent(5).length(), 0)
}

///|
test "MacosShareDriver, MacosAuthDriver Google, MacosDeviceDriver honest non-headless behavior" {
  // Share headless + honest macOS SMS Unavailable
  let sh_h = @caps_share.ShareHost::new(MacosShareDriver::new(headless=true))
  assert_true(sh_h.can_compose_mail())
  assert_true(
    sh_h.open_in_app_browser(
      @caps_share.InAppBrowserSpec::new("https://example.com"),
    )
    is Ok(_),
  )
  let sh_nat_drv = MacosShareDriver::new(headless=false)
  let sh_nat = @caps_share.ShareHost::new(sh_nat_drv)
  assert_true(sh_nat.can_compose_mail())
  assert_false(sh_nat.can_compose_message())
  assert_eq(
    sh_nat.compose_message(@caps_share.MessageComposeSpec::new(body="sms")),
    @caps_share.ComposeOutcome::Unavailable(
      "SMS composer is not supported on macOS",
    ),
  )
  assert_false(sh_nat.close_in_app_browser())
  sh_nat_drv.push_inbound_share(
    @caps_share.SharedInboundItem::new(
      @caps_share.InboundShareKind::Url,
      url=Some("https://example.com"),
    ),
  )
  assert_eq(sh_nat.drain_inbound_shares().length(), 1)

  // Auth Google headless + missing client ID honest Unavailable
  let auth_h = @caps_auth.AuthHost::new(MacosAuthDriver::new(headless=true))
  let mut got_h : @caps_auth.GoogleAuthResult? = None
  auth_h.sign_in_with_google(
    @caps_auth.GoogleSignInRequest::new(
      @caps_auth.GoogleAuthClients::new(
        desktop_client_id=Some("456.apps.googleusercontent.com"),
      ),
    ),
    fn(r) { got_h = Some(r) },
  )
  assert_true(got_h is Some(@caps_auth.GoogleAuthResult::SignedIn(_)))
  assert_true(auth_h.sign_out_google() is Ok(_))

  let auth_nat = @caps_auth.AuthHost::new(MacosAuthDriver::new(headless=false))
  let mut got_nat : @caps_auth.GoogleAuthResult? = None
  auth_nat.sign_in_with_google(
    @caps_auth.GoogleSignInRequest::new(@caps_auth.GoogleAuthClients::new()),
    fn(r) { got_nat = Some(r) },
  )
  assert_true(got_nat is Some(@caps_auth.GoogleAuthResult::Unavailable(_)))

  // Device honest non-headless macOS silent no-ops
  let dev_nat = @caps_device.DeviceHost::new(
    MacosDeviceDriver::new(headless=false),
  )
  assert_false(dev_nat.hold_splash_screen())
  assert_false(dev_nat.hide_splash_screen())
  assert_false(dev_nat.is_splash_held())
  assert_false(dev_nat.set_system_bars(@caps_device.SystemBarsSpec::default()))
  let fold = dev_nat.fold_info()
  assert_eq(fold.posture, @caps_device.DevicePosture::Flat)
  assert_eq(fold.hinge_rect, None)
}
