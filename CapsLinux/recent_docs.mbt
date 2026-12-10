///|
/// Platform implementation of `opraying/caps` (recent_docs) (LinuxRecentDocsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxRecentDocsDriver {
  priv headless : Bool
  priv headless_entries : Array[@caps_desktop_io.RecentDocumentEntry]
}

///|
pub fn LinuxRecentDocsDriver::new(
  headless~ : Bool = false,
) -> LinuxRecentDocsDriver {
  { headless, headless_entries: [], }
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for LinuxRecentDocsDriver with fn is_supported(
  self,
) {
  if self.headless {
    true
  } else {
    linux_ecosystem_native_host()
  }
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for LinuxRecentDocsDriver with fn add_recent(
  self,
  entry,
) {
  if self.headless {
    let filtered : Array[@caps_desktop_io.RecentDocumentEntry] = [entry]
    for e in self.headless_entries {
      if e.path != entry.path {
        filtered.push(e)
      }
    }
    self.headless_entries.clear()
    for e in filtered {
      self.headless_entries.push(e)
    }
    return true
  }
  if !linux_ecosystem_native_host() || entry.path == "" {
    return false
  }
  let uri = if entry.path.contains("://") {
    entry.path
  } else {
    let f = @Gio.File::new_for_path(entry.path)
    @Gio.IsFile::uri(f)
  }
  let mgr = @Gtk.RecentManager::get_default()
  @Gtk.IsRecentManager::add_item(mgr, uri)
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for LinuxRecentDocsDriver with fn list_recent(
  self,
  limit,
) {
  if self.headless {
    let max_n = if limit <= 0 { self.headless_entries.length() } else { limit }
    let out : Array[@caps_desktop_io.RecentDocumentEntry] = []
    for i = 0; i < self.headless_entries.length() && i < max_n; i = i + 1 {
      out.push(self.headless_entries[i])
    }
    return out
  }
  if !linux_ecosystem_native_host() {
    return []
  }
  let mgr = @Gtk.RecentManager::get_default()
  let bf = @GLib.BookmarkFile::new()
  let xbel_path = lin_media_join_path(
    @GLib.get_user_data_dir(),
    "recently-used.xbel",
  )
  let loaded = bf.load_from_file(xbel_path) catch { _ => false }
  if !loaded {
    return []
  }
  let uris = bf.uris()
  let max_n = if limit <= 0 { uris.length() } else { limit }
  let out : Array[@caps_desktop_io.RecentDocumentEntry] = []
  for uri in uris {
    if out.length() >= max_n {
      break
    }
    let info_opt : @Gtk.RecentInfo? = Some(
      @Gtk.IsRecentManager::lookup_item(mgr, uri),
    ) catch {
      _ => None
    }
    match info_opt {
      Some(info) => {
        let display_path = info.uri_display().unwrap_or(uri)
        let name = info.display_name()
        let mime = info.mime_type()
        let modified_ms = info.modified().to_unix() * 1000L
        out.push(
          @caps_desktop_io.RecentDocumentEntry::new(
            display_path,
            display_name=name,
            mime_type=if mime == "" { None } else { Some(mime) },
            last_opened_ms=modified_ms,
          ),
        )
      }
      None => ()
    }
  }
  out
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for LinuxRecentDocsDriver with fn clear_recent(
  self,
) {
  if self.headless {
    self.headless_entries.clear()
    return true
  }
  if !linux_ecosystem_native_host() {
    return false
  }
  let mgr = @Gtk.RecentManager::get_default()
  let purged = @Gtk.IsRecentManager::purge_items(mgr) catch { _ => -1 }
  purged >= 0
}

// ---------------------------------------------------------------------------
// Inline tests (headless + honest non-headless behavior)
// ---------------------------------------------------------------------------

///|
test "Wave 5 Linux Photos, ImageEdit, Analytics, RecentDocs headless & honest non-headless" {
  // 1. Headless Photos
  let p_head = LinuxPhotosDriver::new(headless=true)
  let phost = @caps_photos.PhotosHost::new(p_head)
  assert_eq(phost.access_status(), @caps_photos.PhotoAccessStatus::Authorized)
  assert_true(
    phost.save_to_library(
      "/tmp/a.png",
      @caps_photos.SaveTargetCollection::Photos,
    )
    is Ok(_),
  )

  // Honest non-headless Photos (iOS-only limited library & unsupported virtual albums)
  let p_live = LinuxPhotosDriver::new(headless=false)
  let phost_live = @caps_photos.PhotosHost::new(p_live)
  assert_eq(
    phost_live.manage_limited_library(),
    Err("manageLimitedLibrary is iOS-only"),
  )
  assert_eq(
    phost_live.list_albums(),
    Err("albums not supported on Linux filesystem gallery"),
  )
  assert_eq(
    phost_live.create_album("Trips"),
    Err("albums not supported on Linux filesystem gallery"),
  )
  assert_eq(
    phost_live.list_assets(album_id=Some("a1")),
    Err("albums not supported on Linux filesystem gallery"),
  )

  // 2. Headless & honest non-headless ImageEdit
  let ie_head = LinuxImageEditDriver::new(headless=true)
  let img = match
    @caps_imageedit.RgbaImage::solid(4, 4, b'\x10', b'\x20', b'\x30', b'\xFF') {
    Ok(v) => v
    Err(e) => fail(e)
  }
  ie_head.fallback().seed_image("/in.png", img)
  let ihost = @caps_imageedit.ImageEditHost::new(ie_head)
  assert_eq(
    ihost.edit_image_file(
      "/in.png",
      "/out.png",
      [@caps_imageedit.ImageEditOp::Resize(2, 2)],
      @caps_imageedit.ImageOutputFormat::Png,
    ),
    Ok((2, 2)),
  )
  let ie_live = LinuxImageEditDriver::new(headless=false)
  assert_eq(
    @caps_imageedit.ImageEditHost::new(ie_live).video_frame_thumbnail(
      "/clip.mp4", 1.0,
    ),
    Err("video frame extraction requires GStreamer thumbnailer"),
  )

  // 3. Headless & non-headless Analytics GA4 payload
  let a_head = LinuxAnalyticsDriver::new(headless=true)
  let ahost = @caps_analytics.AnalyticsHost::new(a_head)
  assert_true(
    ahost.log_event(@caps_analytics.AnalyticsEvent::new("app_open")) is Ok(_),
  )
  assert_true(ahost.flush_ga4_payload() is Ok(_))

  let a_live = LinuxAnalyticsDriver::new(headless=false, app_id="app-test")
  let ahost_live = @caps_analytics.AnalyticsHost::new(a_live)
  assert_true(ahost_live.app_instance_id() is Some(_))
  assert_true(
    ahost_live.log_event(@caps_analytics.AnalyticsEvent::new("screen_view"))
    is Ok(_),
  )
  match ahost_live.flush_ga4_payload() {
    Ok(payload) => assert_true(payload.contains("screen_view"))
    Err(e) => fail(e)
  }

  // 4. Headless RecentDocs
  let r_head = LinuxRecentDocsDriver::new(headless=true)
  let rhost = @caps_desktop_io.RecentDocsHost::new(r_head)
  assert_true(rhost.is_supported())
  assert_true(
    rhost.add_recent(
      @caps_desktop_io.RecentDocumentEntry::new(
        "/tmp/doc.md",
        display_name="doc.md",
      ),
    ),
  )
  assert_eq(rhost.list_recent(10).length(), 1)
  assert_true(rhost.clear_recent())
  assert_eq(rhost.list_recent(10).length(), 0)
}
