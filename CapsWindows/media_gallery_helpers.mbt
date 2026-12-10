///|
/// Wave 5 Windows media gallery, image editing, analytics, and recent-documents
/// drivers over real `opraying/win32` bindings (`Shlobj_core::known_folder_path`,
/// `Knownfolders`, `Fileapi::read_dir` / `read_file_bytes` / `write_file_bytes`,
/// `Bcrypt::random_bytes`).
///
/// Native-First & Honest-Feedback mandate:
/// - `Memory*Driver` is ONLY used when `headless == true` (tests).
/// - When `headless == false`, real Win32 file/known-folder APIs run and
///   genuinely unbound/unsupported OS features return explicit honest `Err(...)` / `false`.

///|
fn win_media_lowercase(s : String) -> String {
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
fn win_media_classify_filename(
  name : String,
) -> (@caps_photos.MediaAssetKind, String)? {
  let lower = win_media_lowercase(name)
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
fn win_media_kind_matches(
  filter : @caps_photos.MediaAssetKind,
  actual : @caps_photos.MediaAssetKind,
) -> Bool {
  match filter {
    All => true
    _ => filter == actual
  }
}

///|
fn win_media_join_path(dir : String, name : String) -> String {
  if dir.has_suffix("\\") || dir.has_suffix("/") {
    dir + name
  } else {
    dir + "\\" + name
  }
}

///|
fn win_user_profile_dir() -> String? {
  if win_desktop_supported() {
    let kf : String? = Some(
      @Shlobj_core.known_folder_path(@Knownfolders.folderid_profile()),
    ) catch {
      _ => None
    }
    match kf {
      Some(p) if p != "" => return Some(p)
      _ => ()
    }
  }
  match @env.get_env_var("USERPROFILE") {
    Some(p) if p != "" => Some(p)
    _ => None
  }
}

///|
fn win_media_folder_for(
  col : @caps_photos.SaveTargetCollection,
  root_override : String?,
) -> String? {
  let profile = match root_override {
    Some(r) if r != "" => Some(r)
    _ => win_user_profile_dir()
  }
  match profile {
    Some(base) => {
      let sub = match col {
        Photos | Pictures => "Pictures"
        Videos => "Videos"
        Downloads => "Downloads"
        Music => "Music"
      }
      Some(win_media_join_path(base, sub))
    }
    None => None
  }
}

///|
fn win_enumerate_media_dir(
  dir_path : String,
  kind_filter : @caps_photos.MediaAssetKind,
  include_screenshots : Bool,
  out : Array[@caps_photos.PhotoAsset],
) -> Unit {
  let entries = @Fileapi.read_dir(dir_path) catch { _ => return }
  for e in entries {
    if e.is_dir {
      continue
    }
    match win_media_classify_filename(e.name) {
      Some((kind, mime_type)) if win_media_kind_matches(kind_filter, kind) => {
        let lower = win_media_lowercase(e.name)
        let is_screenshot = lower.contains("screenshot")
        if !include_screenshots && is_screenshot {
          continue
        }
        let full_path = win_media_join_path(dir_path, e.name)
        out.push(
          @caps_photos.PhotoAsset::new(
            full_path,
            kind,
            e.name,
            is_screenshot~,
            mime_type~,
          ),
        )
      }
      _ => ()
    }
  }
}
