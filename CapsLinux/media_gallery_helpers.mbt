///|
/// Wave 5 Linux media gallery, image editing, analytics, and recent-documents
/// drivers over real `opraying/linux` bindings (`GLib.get_user_special_dir`,
/// `GLib.Dir`, `GLib.file_get_contents`/`file_set_contents`, `GdkPixbuf.Pixbuf`,
/// `Gtk.RecentManager`, `GLib.BookmarkFile`).
///
/// Native-First & Honest-Feedback mandate:
/// - `Memory*Driver` is ONLY used when `headless == true` (tests).
/// - When `headless == false`, real Linux/GTK/GLib/GdkPixbuf bindings run and
///   unsupported capabilities return explicit honest `Err(...)` / `false`.

///|
fn lin_media_lowercase(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn lin_media_classify_filename(
  name : String,
) -> (@caps_photos.MediaAssetKind, String)? {
  let lower = lin_media_lowercase(name)
  if lower.has_suffix(".png") {
    Some((@caps_photos.MediaAssetKind::Photo, "image/png"))
  } else if lower.has_suffix(".jpg") || lower.has_suffix(".jpeg") {
    Some((@caps_photos.MediaAssetKind::Photo, "image/jpeg"))
  } else if lower.has_suffix(".webp") {
    Some((@caps_photos.MediaAssetKind::Photo, "image/webp"))
  } else if lower.has_suffix(".gif") {
    Some((@caps_photos.MediaAssetKind::Photo, "image/gif"))
  } else if lower.has_suffix(".bmp") {
    Some((@caps_photos.MediaAssetKind::Photo, "image/bmp"))
  } else if lower.has_suffix(".mp4") {
    Some((@caps_photos.MediaAssetKind::Video, "video/mp4"))
  } else if lower.has_suffix(".mov") {
    Some((@caps_photos.MediaAssetKind::Video, "video/quicktime"))
  } else if lower.has_suffix(".webm") {
    Some((@caps_photos.MediaAssetKind::Video, "video/webm"))
  } else if lower.has_suffix(".mkv") {
    Some((@caps_photos.MediaAssetKind::Video, "video/x-matroska"))
  } else if lower.has_suffix(".mp3") {
    Some((@caps_photos.MediaAssetKind::Audio, "audio/mpeg"))
  } else if lower.has_suffix(".wav") {
    Some((@caps_photos.MediaAssetKind::Audio, "audio/wav"))
  } else if lower.has_suffix(".flac") {
    Some((@caps_photos.MediaAssetKind::Audio, "audio/flac"))
  } else if lower.has_suffix(".ogg") {
    Some((@caps_photos.MediaAssetKind::Audio, "audio/ogg"))
  } else if lower.has_suffix(".m4a") {
    Some((@caps_photos.MediaAssetKind::Audio, "audio/mp4"))
  } else {
    None
  }
}

///|
fn lin_media_kind_matches(
  filter : @caps_photos.MediaAssetKind,
  actual : @caps_photos.MediaAssetKind,
) -> Bool {
  match filter {
    All => true
    _ => filter == actual
  }
}

///|
fn lin_media_join_path(dir : String, name : String) -> String {
  if dir.has_suffix("/") {
    dir + name
  } else {
    dir + "/" + name
  }
}

///|
fn lin_special_dir(col : @caps_photos.SaveTargetCollection) -> String? {
  if !linux_ecosystem_native_host() {
    return None
  }
  let ud = match col {
    Photos | Pictures => @GLib.UserDirectory::DirectoryPictures
    Videos => @GLib.UserDirectory::DirectoryVideos
    Downloads => @GLib.UserDirectory::DirectoryDownload
    Music => @GLib.UserDirectory::DirectoryMusic
  }
  match @GLib.get_user_special_dir(ud) {
    Some(d) if d != "" => Some(d)
    _ =>
      match @env.get_env_var("HOME") {
        Some(h) if h != "" => {
          let sub = match col {
            Photos | Pictures => "Pictures"
            Videos => "Videos"
            Downloads => "Downloads"
            Music => "Music"
          }
          Some(lin_media_join_path(h, sub))
        }
        _ => None
      }
  }
}

///|
fn lin_enumerate_media_dir(
  dir_path : String,
  kind_filter : @caps_photos.MediaAssetKind,
  include_screenshots : Bool,
  out : Array[@caps_photos.PhotoAsset],
) -> Unit {
  let d = @GLib.Dir::open_(dir_path, 0U) catch { _ => return }
  defer d.close()
  while true {
    match d.read_name() {
      None => break
      Some(name) =>
        match lin_media_classify_filename(name) {
          Some((kind, mime_type)) if lin_media_kind_matches(kind_filter, kind) => {
            let lower = lin_media_lowercase(name)
            let is_screenshot = lower.contains("screenshot")
            if !include_screenshots && is_screenshot {
              continue
            }
            let full_path = lin_media_join_path(dir_path, name)
            out.push(
              @caps_photos.PhotoAsset::new(
                full_path,
                kind,
                name,
                is_screenshot~,
                mime_type~,
              ),
            )
          }
          _ => ()
        }
    }
  }
}

///|
fn lin_pixbuf_to_rgba_image(
  pb : @GdkPixbuf.Pixbuf,
) -> Result[@caps_imageedit.RgbaImage, String] {
  let rgba_pb = if @GdkPixbuf.IsPixbuf::has_alpha(pb) {
    pb
  } else {
    match @GdkPixbuf.IsPixbuf::add_alpha(pb, false, b'\x00', b'\x00', b'\x00') {
      Some(p) => p
      None => return Err("gdk_pixbuf_add_alpha returned NULL")
    }
  }
  let w = @GdkPixbuf.IsPixbuf::width(rgba_pb)
  let h = @GdkPixbuf.IsPixbuf::height(rgba_pb)
  let stride = @GdkPixbuf.IsPixbuf::rowstride(rgba_pb)
  let raw = @GdkPixbuf.IsPixbuf::read_pixel_bytes(rgba_pb)
  match linux_tight_rgba_from_stride(w, h, raw, stride) {
    Some(tight) => @caps_imageedit.RgbaImage::new(w, h, tight)
    None =>
      Err(
        "invalid GdkPixbuf pixel buffer dimensions (\{w}x\{h}, stride=\{stride})",
      )
  }
}
