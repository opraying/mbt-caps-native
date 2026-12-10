///|
/// Platform implementation of `opraying/caps/Photos` (WindowsPhotosDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. WindowsPhotosDriver
// ---------------------------------------------------------------------------

///|
/// Windows filesystem photo/media library driver enumerating `%USERPROFILE%\Pictures`,
/// `Videos`, `Downloads`, and `Music` via `@Shlobj_core.known_folder_path` +
/// `@Fileapi.read_dir`, and copying media via `@Fileapi.{read_file_bytes,write_file_bytes}`.
/// Uses `MemoryPhotosDriver` ONLY when `headless == true`.
pub struct WindowsPhotosDriver {
  priv headless : Bool
  priv root_override : String?
  priv fallback : @caps_photos.MemoryPhotosDriver
  priv listeners : Map[Int32, () -> Unit]
  priv mut next_listener_id : Int32
}

///|
pub fn WindowsPhotosDriver::new(
  headless~ : Bool = false,
  root_override~ : String? = None,
) -> WindowsPhotosDriver {
  {
    headless,
    root_override,
    fallback: @caps_photos.MemoryPhotosDriver::new(),
    listeners: Map([]),
    next_listener_id: 1,
  }
}

///|
pub fn WindowsPhotosDriver::fallback(
  self : WindowsPhotosDriver,
) -> @caps_photos.MemoryPhotosDriver {
  self.fallback
}

///|
fn WindowsPhotosDriver::notify_changed(self : WindowsPhotosDriver) -> Unit {
  for _, cb in self.listeners {
    cb()
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn access_status(
  self,
) {
  if self.headless {
    @caps_photos.PhotosDriver::access_status(self.fallback)
  } else if win_desktop_supported() {
    @caps_photos.PhotoAccessStatus::Authorized
  } else {
    @caps_photos.PhotoAccessStatus::Unsupported
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn request_access(
  self,
  read_write,
) {
  if self.headless {
    @caps_photos.PhotosDriver::request_access(self.fallback, read_write)
  } else if win_desktop_supported() {
    @caps_photos.PhotoAccessStatus::Authorized
  } else {
    @caps_photos.PhotoAccessStatus::Unsupported
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn manage_limited_library(
  self,
) {
  if self.headless {
    @caps_photos.PhotosDriver::manage_limited_library(self.fallback)
  } else {
    Err("manageLimitedLibrary is iOS-only")
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn list_assets(
  self,
  kind,
  album_id,
  include_screenshots,
  offset,
  limit,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::list_assets(
      self.fallback,
      kind,
      album_id,
      include_screenshots,
      offset,
      limit,
    )
  }
  if !(album_id is None) {
    return Err("virtual albums are not supported on Windows filesystem gallery")
  }
  if !win_desktop_supported() {
    return Err("Windows user media folders require a Windows desktop host")
  }
  let all : Array[@caps_photos.PhotoAsset] = []
  let cols : Array[@caps_photos.SaveTargetCollection] = match kind {
    Photo => [@caps_photos.SaveTargetCollection::Pictures]
    Video => [@caps_photos.SaveTargetCollection::Videos]
    Audio => [@caps_photos.SaveTargetCollection::Music]
    All =>
      [
        @caps_photos.SaveTargetCollection::Pictures,
        @caps_photos.SaveTargetCollection::Videos,
        @caps_photos.SaveTargetCollection::Music,
        @caps_photos.SaveTargetCollection::Downloads,
      ]
  }
  for col in cols {
    match win_media_folder_for(col, self.root_override) {
      Some(dir_path) =>
        win_enumerate_media_dir(dir_path, kind, include_screenshots, all)
      None => ()
    }
  }
  let start = if offset < 0 { 0 } else { offset }
  let max_n = if limit <= 0 { all.length() } else { limit }
  let page : Array[@caps_photos.PhotoAsset] = []
  for i = start; i < all.length() && page.length() < max_n; i = i + 1 {
    page.push(all[i])
  }
  Ok(page)
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn asset_count(
  self,
  kind,
  album_id,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::asset_count(self.fallback, kind, album_id)
  }
  match
    @caps_photos.PhotosDriver::list_assets(self, kind, album_id, true, 0, 0) {
    Ok(items) => Ok(items.length())
    Err(e) => Err(e)
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn read_thumbnail_png(
  self,
  asset_id,
  max_size,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::read_thumbnail_png(
      self.fallback,
      asset_id,
      max_size,
    )
  }
  if !win_desktop_supported() {
    return Err(
      "Windows filesystem thumbnailing requires a Windows desktop host",
    )
  }
  let raw = match win_fs_read_all(asset_id) {
    Ok(b) => b
    Err(e) => return Err("failed to read asset \{asset_id}: \{e}")
  }
  let img = match @caps_imageedit.decode_stored_rgba_png(raw) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "native WIC/MF codec not bound for non-stored-PNG asset thumbnailing",
      )
  }
  let sz = if max_size <= 0 { 256 } else { max_size }
  let scaled = if img.width > sz || img.height > sz {
    let (tw, th) = if img.width >= img.height {
      (sz, (img.height * sz / img.width).max(1))
    } else {
      ((img.width * sz / img.height).max(1), sz)
    }
    match @caps_imageedit.resize_rgba_bilinear(img, tw, th) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
  } else {
    img
  }
  Ok(@caps_imageedit.encode_rgba_png(scaled))
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn export_original(
  self,
  asset_id,
  dest_path,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::export_original(
      self.fallback,
      asset_id,
      dest_path,
    )
  }
  if !win_desktop_supported() {
    return Err("Windows filesystem export requires a Windows desktop host")
  }
  let raw = match win_fs_read_all(asset_id) {
    Ok(b) => b
    Err(e) => return Err("failed to read asset \{asset_id}: \{e}")
  }
  match win_fs_write_all(dest_path, raw) {
    Ok(_) => Ok(dest_path)
    Err(e) => Err("failed to export asset to \{dest_path}: \{e}")
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn list_albums(
  self,
) {
  if self.headless {
    @caps_photos.PhotosDriver::list_albums(self.fallback)
  } else {
    Err("virtual albums are not supported on Windows filesystem gallery")
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn create_album(
  self,
  title,
) {
  if self.headless {
    @caps_photos.PhotosDriver::create_album(self.fallback, title)
  } else {
    ignore(title)
    Err("virtual albums are not supported on Windows filesystem gallery")
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn add_to_album(
  self,
  album_id,
  asset_ids,
) {
  if self.headless {
    @caps_photos.PhotosDriver::add_to_album(self.fallback, album_id, asset_ids)
  } else {
    ignore(album_id)
    ignore(asset_ids)
    Err("virtual albums are not supported on Windows filesystem gallery")
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn delete_assets(
  self,
  asset_ids,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::delete_assets(self.fallback, asset_ids)
  }
  if !win_desktop_supported() {
    return Err("Windows filesystem delete requires a Windows desktop host")
  }
  let mut deleted = 0
  for id in asset_ids {
    if id != "" && win_fs_remove(id, false) is Ok(_) {
      deleted += 1
    }
  }
  if deleted > 0 {
    self.notify_changed()
  }
  Ok(deleted)
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn save_to_library(
  self,
  src_path,
  collection,
  album_name,
  mime_type,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::save_to_library(
      self.fallback,
      src_path,
      collection,
      album_name,
      mime_type,
    )
  }
  ignore(mime_type)
  if !win_desktop_supported() {
    return Err("Windows user media folders require a Windows desktop host")
  }
  let base_dir = match win_media_folder_for(collection, self.root_override) {
    Some(d) => d
    None => return Err("failed to resolve Windows user media folder")
  }
  let target_dir = match album_name {
    Some(a) if a.trim().to_owned() != "" =>
      win_media_join_path(base_dir, win_sanitize_path_component(a))
    _ => base_dir
  }
  ignore(win_fs_ensure_dir(target_dir))
  let data = match win_fs_read_all(src_path) {
    Ok(b) => b
    Err(e) => return Err("failed to read source file \{src_path}: \{e}")
  }
  let fname = win_file_name(src_path)
  let safe_name = if fname == "" { "media.bin" } else { fname }
  let dest = win_media_join_path(target_dir, safe_name)
  match win_fs_write_all(dest, data) {
    Ok(_) => {
      self.notify_changed()
      Ok(dest)
    }
    Err(e) => Err("failed to save file to Windows media library \{dest}: \{e}")
  }
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn on_library_changed(
  self,
  cb,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::on_library_changed(self.fallback, cb)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.set(id, cb)
  id
}

///|
pub impl @caps_photos.PhotosDriver for WindowsPhotosDriver with fn off_library_changed(
  self,
  id,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::off_library_changed(self.fallback, id)
  }
  let existed = !(self.listeners.get(id) is None)
  self.listeners.remove(id)
  existed
}

// ---------------------------------------------------------------------------
// 2. WindowsImageEditDriver
// ---------------------------------------------------------------------------

///|
/// Windows image editor driver combining pure `@caps_imageedit` RGBA/PNG
/// pipeline with Win32 file read/write (`win_fs_read_all` / `win_fs_write_all`),
/// returning explicit honest `Err("native WIC/MF codec not bound ...")` for
/// non-stored-PNG inputs, JPEG output, and video frame thumbnails.
/// Uses `MemoryImageEditDriver` ONLY when `headless == true`.
