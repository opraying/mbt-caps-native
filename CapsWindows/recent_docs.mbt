///|
/// Platform implementation of `opraying/caps` (recent_docs) (`WindowsRecentDocsDriver`)
/// synchronizing app `recent_docs.json` with Windows Explorer / Taskbar JumpList
/// via `SHAddToRecentDocs` (`SHARD_PATHW = 3`).

///|
#cfg(platform="windows")
extern "C" fn win32_sh_add_to_recent_docs(
  u_flags : UInt32,
  pv : UInt64,
) -> Unit = "SHAddToRecentDocs"

///|
#cfg(platform="windows")
fn win32_sh_add_to_recent_docs_pathw(u_flags : UInt32, path_w : Bytes) -> Unit {
  defer @Win32Runtime.keep_alive(path_w)
  win32_sh_add_to_recent_docs(u_flags, @Win32Runtime.wide_cstr_ptr(path_w))
}

///|
#cfg(not(platform="windows"))
fn win32_sh_add_to_recent_docs_pathw(
  _u_flags : UInt32,
  _path_w : Bytes,
) -> Unit {
  ()
}

///|
#cfg(platform="windows")
fn win32_sh_clear_recent_docs(u_flags : UInt32, pv : UInt64) -> Unit {
  win32_sh_add_to_recent_docs(u_flags, pv)
}

///|
#cfg(not(platform="windows"))
fn win32_sh_clear_recent_docs(_u_flags : UInt32, _pv : UInt64) -> Unit {
  ()
}

///|
fn win_recent_utf16le_nul(s : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in s {
    let cp = ch.to_int()
    if cp <= 0xFFFF {
      out.push((cp & 0xFF).to_byte())
      out.push(((cp >> 8) & 0xFF).to_byte())
    } else {
      let adj = cp - 0x10000
      let hi = 0xD800 + (adj >> 10)
      let lo = 0xDC00 + (adj & 0x3FF)
      out.push((hi & 0xFF).to_byte())
      out.push(((hi >> 8) & 0xFF).to_byte())
      out.push((lo & 0xFF).to_byte())
      out.push(((lo >> 8) & 0xFF).to_byte())
    }
  }
  out.push(b'\x00')
  out.push(b'\x00')
  Bytes::from_array(out[:])
}

///|
pub struct WindowsRecentDocsDriver {
  priv headless : Bool
  priv index_path : String
  priv entries : Array[@caps_desktop_io.RecentDocumentEntry]
}

///|
pub fn WindowsRecentDocsDriver::new(
  headless~ : Bool = false,
  app_id~ : String = "app",
) -> WindowsRecentDocsDriver {
  let dir = win_analytics_state_dir(app_id)
  let index_path = win_media_join_path(dir, "recent_docs.json")
  let drv : WindowsRecentDocsDriver = { headless, index_path, entries: [], }
  if !headless && win_desktop_supported() {
    drv.load_index()
  }
  drv
}

///|
fn WindowsRecentDocsDriver::load_index(self : WindowsRecentDocsDriver) -> Unit {
  let raw = match win_fs_read_all(self.index_path) {
    Ok(b) => b
    Err(_) => return
  }
  let text = @utf8.decode(raw) catch { _ => return }
  let parsed = @json.parse(text) catch { _ => return }
  match parsed {
    Json::Array(arr) =>
      for item in arr {
        match item {
          Json::Object(obj) => {
            let path = match obj.get("path") {
              Some(Json::String(s)) => s
              _ => ""
            }
            if path == "" {
              continue
            }
            let display_name = match obj.get("display_name") {
              Some(Json::String(s)) => s
              _ => win_file_name(path)
            }
            let mime_type = match obj.get("mime_type") {
              Some(Json::String(s)) if s != "" => Some(s)
              _ => None
            }
            let last_opened_ms = match obj.get("last_opened_ms") {
              Some(Json::Number(n, ..)) => n.to_int64()
              _ => 0L
            }
            self.entries.push(
              @caps_desktop_io.RecentDocumentEntry::new(
                path,
                display_name~,
                mime_type~,
                last_opened_ms~,
              ),
            )
          }
          _ => ()
        }
      }
    _ => ()
  }
}

///|
fn WindowsRecentDocsDriver::save_index(self : WindowsRecentDocsDriver) -> Bool {
  if self.headless || !win_desktop_supported() {
    return false
  }
  let arr : Array[Json] = []
  for e in self.entries {
    arr.push(e.to_json())
  }
  win_fs_write_all(self.index_path, @utf8.encode(Json::array(arr).stringify()))
  is Ok(_)
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for WindowsRecentDocsDriver with fn is_supported(
  self,
) {
  if self.headless {
    true
  } else {
    win_desktop_supported()
  }
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for WindowsRecentDocsDriver with fn add_recent(
  self,
  entry,
) {
  if entry.path == "" {
    return false
  }
  if !self.headless && !win_desktop_supported() {
    return false
  }
  let filtered : Array[@caps_desktop_io.RecentDocumentEntry] = [entry]
  for e in self.entries {
    if e.path != entry.path {
      filtered.push(e)
    }
  }
  self.entries.clear()
  for e in filtered {
    self.entries.push(e)
  }
  if self.headless {
    true
  } else {
    // SHARD_PATHW == 0x00000003
    win32_sh_add_to_recent_docs_pathw(3U, win_recent_utf16le_nul(entry.path))
    self.save_index()
  }
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for WindowsRecentDocsDriver with fn list_recent(
  self,
  limit,
) {
  if !self.headless && !win_desktop_supported() {
    return []
  }
  let max_n = if limit <= 0 { 100 } else { limit }
  let out : Array[@caps_desktop_io.RecentDocumentEntry] = []
  let seen : Map[String, Bool] = Map([])
  for e in self.entries {
    if out.length() >= max_n {
      break
    }
    out.push(e)
    seen.set(e.path, true)
  }
  if !self.headless && out.length() < max_n {
    match win_roaming_recent_dir() {
      Some(rdir) => {
        let dir_entries = @Fileapi.read_dir(rdir) catch { _ => [] }
        for de in dir_entries {
          if out.length() >= max_n {
            break
          }
          if de.is_dir {
            continue
          }
          let full = win_media_join_path(rdir, de.name)
          if seen.get(full) is None {
            out.push(
              @caps_desktop_io.RecentDocumentEntry::new(
                full,
                display_name=de.name,
              ),
            )
            seen.set(full, true)
          }
        }
      }
      None => ()
    }
  }
  out
}

///|
pub impl @caps_desktop_io.RecentDocsDriver for WindowsRecentDocsDriver with fn clear_recent(
  self,
) {
  if !self.headless && !win_desktop_supported() {
    return false
  }
  self.entries.clear()
  if self.headless {
    true
  } else {
    // SHAddToRecentDocs(SHARD_PATHW, NULL) clears the app JumpList recent items.
    win32_sh_clear_recent_docs(3U, 0UL)
    self.save_index()
  }
}

// ---------------------------------------------------------------------------
// Inline tests (headless + honest non-headless behavior)
// ---------------------------------------------------------------------------

///|
test "Wave 5 Windows Photos, ImageEdit, Analytics, RecentDocs headless & honest non-headless" {
  // 1. Headless Photos
  let p_head = WindowsPhotosDriver::new(headless=true)
  let phost = @caps_photos.PhotosHost::new(p_head)
  assert_eq(phost.access_status(), @caps_photos.PhotoAccessStatus::Authorized)
  assert_true(
    phost.save_to_library(
      "C:\\tmp\\a.png",
      @caps_photos.SaveTargetCollection::Photos,
    )
    is Ok(_),
  )

  // Honest non-headless Photos (iOS-only limited library & unsupported virtual albums)
  let p_live = WindowsPhotosDriver::new(headless=false)
  let phost_live = @caps_photos.PhotosHost::new(p_live)
  assert_eq(
    phost_live.manage_limited_library(),
    Err("manageLimitedLibrary is iOS-only"),
  )
  assert_eq(
    phost_live.list_albums(),
    Err("virtual albums are not supported on Windows filesystem gallery"),
  )
  assert_eq(
    phost_live.create_album("Trips"),
    Err("virtual albums are not supported on Windows filesystem gallery"),
  )
  assert_eq(
    phost_live.list_assets(album_id=Some("a1")),
    Err("virtual albums are not supported on Windows filesystem gallery"),
  )

  // 2. Headless & honest non-headless ImageEdit
  let ie_head = WindowsImageEditDriver::new(headless=true)
  let img = match
    @caps_imageedit.RgbaImage::solid(4, 4, b'\x10', b'\x20', b'\x30', b'\xFF') {
    Ok(v) => v
    Err(e) => fail(e)
  }
  ie_head.fallback().seed_image("C:\\in.png", img)
  let ihost = @caps_imageedit.ImageEditHost::new(ie_head)
  assert_eq(
    ihost.edit_image_file(
      "C:\\in.png",
      "C:\\out.png",
      [@caps_imageedit.ImageEditOp::Resize(2, 2)],
      @caps_imageedit.ImageOutputFormat::Png,
    ),
    Ok((2, 2)),
  )
  let ie_live = WindowsImageEditDriver::new(headless=false)
  let ihost_live = @caps_imageedit.ImageEditHost::new(ie_live)
  assert_false(ihost_live.is_native_codec_available())
  assert_eq(
    ihost_live.edit_image_file(
      "C:\\in.png",
      "C:\\out.jpg",
      [],
      @caps_imageedit.ImageOutputFormat::Jpeg(85),
    ),
    Err("native WIC/MF codec not bound for JPEG output"),
  )
  assert_eq(
    ihost_live.video_frame_thumbnail("C:\\clip.mp4", 1.0),
    Err("native WIC/MF codec not bound for video frame extraction"),
  )

  // 3. Headless & non-headless Analytics GA4 payload
  let a_head = WindowsAnalyticsDriver::new(headless=true)
  let ahost = @caps_analytics.AnalyticsHost::new(a_head)
  assert_true(
    ahost.log_event(@caps_analytics.AnalyticsEvent::new("app_open")) is Ok(_),
  )
  assert_true(ahost.flush_ga4_payload() is Ok(_))

  let a_live = WindowsAnalyticsDriver::new(headless=false, app_id="app-test")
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

  // 4. Headless & non-headless RecentDocs
  let r_head = WindowsRecentDocsDriver::new(headless=true)
  let rhost = @caps_desktop_io.RecentDocsHost::new(r_head)
  assert_true(rhost.is_supported())
  assert_true(
    rhost.add_recent(
      @caps_desktop_io.RecentDocumentEntry::new(
        "C:\\docs\\readme.md",
        display_name="readme.md",
      ),
    ),
  )
  assert_eq(rhost.list_recent(10).length(), 1)
  assert_true(rhost.clear_recent())
  assert_eq(rhost.list_recent(10).length(), 0)

  let r_live = WindowsRecentDocsDriver::new(headless=false)
  assert_eq(
    @caps_desktop_io.RecentDocsHost::new(r_live).is_supported(),
    win_desktop_supported(),
  )
}
