///|
/// Platform implementation of `opraying/caps/Photos` (LinuxPhotosDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. LinuxPhotosDriver
// ---------------------------------------------------------------------------

///|
/// Linux filesystem photo/media library driver using `GLib.get_user_special_dir`
/// (`PICTURES`/`VIDEOS`/`DOWNLOAD`/`MUSIC`), `GLib.Dir`, and `GdkPixbuf`
/// thumbnails. Uses `MemoryPhotosDriver` ONLY when `headless == true`.
pub struct LinuxPhotosDriver {
  priv headless : Bool
  priv fallback : @caps_photos.MemoryPhotosDriver
  priv listeners : Map[Int32, () -> Unit]
  priv mut next_listener_id : Int32
}

///|
pub fn LinuxPhotosDriver::new(headless~ : Bool = false) -> LinuxPhotosDriver {
  {
    headless,
    fallback: @caps_photos.MemoryPhotosDriver::new(),
    listeners: Map([]),
    next_listener_id: 1,
  }
}

///|
pub fn LinuxPhotosDriver::fallback(
  self : LinuxPhotosDriver,
) -> @caps_photos.MemoryPhotosDriver {
  self.fallback
}

///|
fn LinuxPhotosDriver::notify_changed(self : LinuxPhotosDriver) -> Unit {
  for _, cb in self.listeners {
    cb()
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn access_status(
  self,
) {
  if self.headless {
    @caps_photos.PhotosDriver::access_status(self.fallback)
  } else if linux_ecosystem_native_host() {
    @caps_photos.PhotoAccessStatus::Authorized
  } else {
    @caps_photos.PhotoAccessStatus::Unsupported
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn request_access(
  self,
  read_write,
) {
  if self.headless {
    @caps_photos.PhotosDriver::request_access(self.fallback, read_write)
  } else if linux_ecosystem_native_host() {
    @caps_photos.PhotoAccessStatus::Authorized
  } else {
    @caps_photos.PhotoAccessStatus::Unsupported
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn manage_limited_library(
  self,
) {
  if self.headless {
    @caps_photos.PhotosDriver::manage_limited_library(self.fallback)
  } else {
    Err("manageLimitedLibrary is iOS-only")
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn list_assets(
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
    return Err("albums not supported on Linux filesystem gallery")
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux filesystem gallery requires a Linux host")
  }
  let all : Array[@caps_photos.PhotoAsset] = []
  let dirs : Array[@caps_photos.SaveTargetCollection] = match kind {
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
  for col in dirs {
    match lin_special_dir(col) {
      Some(dir_path) =>
        lin_enumerate_media_dir(dir_path, kind, include_screenshots, all)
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
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn asset_count(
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
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn read_thumbnail_png(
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
  if !linux_ecosystem_native_host() {
    return Err("Linux GdkPixbuf thumbnailing requires a Linux host")
  }
  let sz = if max_size <= 0 { 256 } else { max_size }
  let pb = @GdkPixbuf.Pixbuf::new_from_file_at_scale(asset_id, sz, sz, true) catch {
    err => return Err("failed to decode thumbnail via GdkPixbuf: \{err}")
  }
  match lin_pixbuf_to_rgba_image(pb) {
    Ok(img) => Ok(@caps_imageedit.encode_rgba_png(img))
    Err(e) => Err(e)
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn export_original(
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
  if !linux_ecosystem_native_host() {
    return Err("Linux filesystem export requires a Linux host")
  }
  let data = @GLib.file_get_contents(asset_id) catch {
    err => return Err("failed to read asset \{asset_id}: \{err}")
  }
  let ok = @GLib.file_set_contents(dest_path, data) catch {
    err => return Err("failed to write destination \{dest_path}: \{err}")
  }
  if ok {
    Ok(dest_path)
  } else {
    Err("g_file_set_contents returned false for \{dest_path}")
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn list_albums(
  self,
) {
  if self.headless {
    @caps_photos.PhotosDriver::list_albums(self.fallback)
  } else {
    Err("albums not supported on Linux filesystem gallery")
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn create_album(
  self,
  title,
) {
  if self.headless {
    @caps_photos.PhotosDriver::create_album(self.fallback, title)
  } else {
    ignore(title)
    Err("albums not supported on Linux filesystem gallery")
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn add_to_album(
  self,
  album_id,
  asset_ids,
) {
  if self.headless {
    @caps_photos.PhotosDriver::add_to_album(self.fallback, album_id, asset_ids)
  } else {
    ignore(album_id)
    ignore(asset_ids)
    Err("albums not supported on Linux filesystem gallery")
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn delete_assets(
  self,
  asset_ids,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::delete_assets(self.fallback, asset_ids)
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux filesystem delete requires a Linux host")
  }
  let mut deleted = 0
  for id in asset_ids {
    if id != "" && @GLib.unlink(id) == 0 {
      deleted += 1
    }
  }
  if deleted > 0 {
    self.notify_changed()
  }
  Ok(deleted)
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn save_to_library(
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
  if !linux_ecosystem_native_host() {
    return Err("Linux filesystem gallery requires a Linux host")
  }
  let base_dir = match lin_special_dir(collection) {
    Some(d) => d
    None => return Err("failed to resolve XDG user special directory")
  }
  let target_dir = match album_name {
    Some(a) if a.trim().to_owned() != "" =>
      lin_media_join_path(base_dir, linux_sanitize_component(a))
    _ => base_dir
  }
  ignore(@GLib.mkdir_with_parents(target_dir, 493))
  let data = @GLib.file_get_contents(src_path) catch {
    err => return Err("failed to read source file \{src_path}: \{err}")
  }
  let fname = lin_file_name(src_path)
  let safe_name = if fname == "" { "media.bin" } else { fname }
  let dest = lin_media_join_path(target_dir, safe_name)
  let ok = @GLib.file_set_contents(dest, data) catch {
    err => return Err("failed to write library file \{dest}: \{err}")
  }
  if ok {
    self.notify_changed()
    Ok(dest)
  } else {
    Err("g_file_set_contents returned false for \{dest}")
  }
}

///|
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn on_library_changed(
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
pub impl @caps_photos.PhotosDriver for LinuxPhotosDriver with fn off_library_changed(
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
// 2. LinuxImageEditDriver
// ---------------------------------------------------------------------------

///|
/// Linux image editor driver over real `opraying/linux/GdkPixbuf`
/// (`new_from_file`, `new_subpixbuf`, `scale_simple`, `rotate_simple`, `flip`,
/// `savev` PNG/JPEG) combined with pure `@caps_imageedit.{apply_image_ops,encode_rgba_png}`.
/// Uses `MemoryImageEditDriver` ONLY when `headless == true`.
