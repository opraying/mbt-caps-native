///|
/// Platform implementation of `opraying/caps/Photos` (AndroidPhotosDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ============================================================================
// 1. AndroidPhotosDriver (`android.provider.MediaStore`)
// ============================================================================

///|
pub struct AndroidPhotosDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_photos.MemoryPhotosDriver
  priv listeners : Map[Int32, () -> Unit]
  priv mut next_listener_id : Int32
}

///|
pub fn AndroidPhotosDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidPhotosDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_photos.MemoryPhotosDriver::new(
      status=@caps_photos.PhotoAccessStatus::Authorized,
    ),
    listeners: {},
    next_listener_id: 1,
  }
}

///|
/// Exposes the headless in-memory photos driver for host-side unit tests.
pub fn AndroidPhotosDriver::seed_headless_asset(
  self : AndroidPhotosDriver,
  asset : @caps_photos.PhotoAsset,
  thumbnail_png~ : Bytes? = None,
) -> Unit {
  if self.headless {
    self.mem.seed_asset(asset, thumbnail_png~)
  }
}

///|
/// Seeds an album in headless mode for host-side unit tests.
pub fn AndroidPhotosDriver::seed_headless_album(
  self : AndroidPhotosDriver,
  album : @caps_photos.PhotoAlbum,
  asset_ids~ : Array[String] = [],
) -> Unit {
  if self.headless {
    self.mem.seed_album(album, asset_ids~)
  }
}

///|
fn mg_cursor_int(c : @AndroidDatabase.Cursor, col : String) -> Int32 {
  let idx = c.get_column_index(col)
  if idx < 0 {
    0
  } else {
    c.get_int(idx)
  }
}

///|
fn mg_media_uris_for_kind(
  kind : @caps_photos.MediaAssetKind,
) -> Array[(@caps_photos.MediaAssetKind, @AndroidNet.Uri)] {
  let out : Array[(@caps_photos.MediaAssetKind, @AndroidNet.Uri)] = []
  match kind {
    @caps_photos.MediaAssetKind::Photo =>
      match
        @AndroidProvider.MediaStore_Images_Media::get_external_content_uri() {
        Some(u) => out.push((@caps_photos.MediaAssetKind::Photo, u))
        None => ()
      }
    @caps_photos.MediaAssetKind::Video =>
      match
        @AndroidProvider.MediaStore_Video_Media::get_external_content_uri() {
        Some(u) => out.push((@caps_photos.MediaAssetKind::Video, u))
        None => ()
      }
    @caps_photos.MediaAssetKind::Audio =>
      match
        @AndroidProvider.MediaStore_Audio_Media::get_external_content_uri() {
        Some(u) => out.push((@caps_photos.MediaAssetKind::Audio, u))
        None => ()
      }
    @caps_photos.MediaAssetKind::All => {
      match
        @AndroidProvider.MediaStore_Images_Media::get_external_content_uri() {
        Some(u) => out.push((@caps_photos.MediaAssetKind::Photo, u))
        None => ()
      }
      match
        @AndroidProvider.MediaStore_Video_Media::get_external_content_uri() {
        Some(u) => out.push((@caps_photos.MediaAssetKind::Video, u))
        None => ()
      }
      match
        @AndroidProvider.MediaStore_Audio_Media::get_external_content_uri() {
        Some(u) => out.push((@caps_photos.MediaAssetKind::Audio, u))
        None => ()
      }
    }
  }
  out
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn access_status(
  self,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::access_status(self.mem)
  }
  match mg_live_ctx(self.headless, self.context, self.activity) {
    None => @caps_photos.PhotoAccessStatus::Unsupported
    Some(ctx) => {
      let granted = @AndroidContentPm.PackageManager_PERMISSION_GRANTED
      let sdk = @AndroidOs.Build_VERSION::get_sdk_int()
      if sdk >= 33 {
        let has_img = ctx.check_self_permission(
            "android.permission.READ_MEDIA_IMAGES",
          ) ==
          granted
        let has_vid = ctx.check_self_permission(
            "android.permission.READ_MEDIA_VIDEO",
          ) ==
          granted
        if has_img || has_vid {
          return @caps_photos.PhotoAccessStatus::Authorized
        }
        if sdk >= 34 &&
          ctx.check_self_permission(
            "android.permission.READ_MEDIA_VISUAL_USER_SELECTED",
          ) ==
          granted {
          return @caps_photos.PhotoAccessStatus::Limited
        }
        @caps_photos.PhotoAccessStatus::Denied
      } else if ctx.check_self_permission(
          "android.permission.READ_EXTERNAL_STORAGE",
        ) ==
        granted {
        @caps_photos.PhotoAccessStatus::Authorized
      } else {
        @caps_photos.PhotoAccessStatus::Denied
      }
    }
  }
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn request_access(
  self,
  read_write,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::request_access(self.mem, read_write)
  }
  let cur = @caps_photos.PhotosDriver::access_status(self)
  if cur == @caps_photos.PhotoAccessStatus::Authorized ||
    cur == @caps_photos.PhotoAccessStatus::Unsupported {
    return cur
  }
  match self.activity {
    Some(act) if @JniRuntime.is_android() => {
      let sdk = @AndroidOs.Build_VERSION::get_sdk_int()
      let perms : Array[String] = if sdk >= 33 {
        [
          "android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_VIDEO",
        ]
      } else if read_write {
        [
          "android.permission.READ_EXTERNAL_STORAGE", "android.permission.WRITE_EXTERNAL_STORAGE",
        ]
      } else {
        ["android.permission.READ_EXTERNAL_STORAGE"]
      }
      match android_jstring_array(perms) {
        Some(arr) => {
          act.request_permissions(arr, 9401)
          @JniRuntime.check_jni() catch {
            _ => ()
          }
        }
        None => ()
      }
    }
    _ => ()
  }
  @caps_photos.PhotosDriver::access_status(self)
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn manage_limited_library(
  self,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::manage_limited_library(self.mem)
  }
  Err(
    "manageLimitedLibrary is iOS-only (use Android 14+ Photo Picker re-selection)",
  )
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn list_assets(
  self,
  kind,
  album_id,
  include_screenshots,
  offset,
  limit,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::list_assets(
      self.mem,
      kind,
      album_id,
      include_screenshots,
      offset,
      limit,
    )
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let resolver = ctx.content_resolver()
  let proj = android_jstring_array([
    "_id",
    @AndroidProvider.MediaStore_MediaColumns_DISPLAY_NAME,
    @AndroidProvider.MediaStore_MediaColumns_WIDTH,
    @AndroidProvider.MediaStore_MediaColumns_HEIGHT,
    @AndroidProvider.MediaStore_MediaColumns_DURATION,
    @AndroidProvider.MediaStore_MediaColumns_DATE_ADDED,
    @AndroidProvider.MediaStore_MediaColumns_MIME_TYPE,
    @AndroidProvider.MediaStore_MediaColumns_BUCKET_ID,
    @AndroidProvider.MediaStore_MediaColumns_BUCKET_DISPLAY_NAME,
    @AndroidProvider.MediaStore_MediaColumns_RELATIVE_PATH,
  ])
  let (selection, selection_args) : (
    String?,
    @JniRuntime.JObjectArray[@JavaLang.JString]?,
  ) = match album_id {
    Some(b) if b != "" =>
      (
        Some("\{@AndroidProvider.MediaStore_MediaColumns_BUCKET_ID} = ?"),
        android_jstring_array([b]),
      )
    _ => (None, None)
  }
  let sort_order = Some(
    "\{@AndroidProvider.MediaStore_MediaColumns_DATE_ADDED} DESC",
  )
  let all : Array[@caps_photos.PhotoAsset] = []
  for pair in mg_media_uris_for_kind(kind) {
    let asset_kind = pair.0
    let uri = pair.1
    let cur_obj = resolver.query(
      uri, proj, selection, selection_args, sort_order,
    )
    @JniRuntime.check_jni() catch {
      err => return Err("MediaStore query failed: \{err}")
    }
    match cur_obj {
      None => ()
      Some(obj) => {
        let cur = @AndroidDatabase.Cursor::from_jobject(obj)
        while cur.move_to_next() {
          let row_id = pd_cursor_i64(cur, "_id")
          let item_uri = @AndroidContent.ContentUris::with_appended_id(
            uri, row_id,
          )
          let id_str = item_uri.to_string_().unwrap_or("\{row_id}")
          let filename = pd_cursor_str(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_DISPLAY_NAME,
          ).unwrap_or("asset-\{row_id}")
          let width = mg_cursor_int(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_WIDTH,
          )
          let height = mg_cursor_int(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_HEIGHT,
          )
          let dur_ms = pd_cursor_i64(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_DURATION,
          )
          let date_added_sec = pd_cursor_i64(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_DATE_ADDED,
          )
          let mime_type = pd_cursor_str(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_MIME_TYPE,
          ).unwrap_or("")
          let bucket_name = pd_cursor_str(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_BUCKET_DISPLAY_NAME,
          ).unwrap_or("")
          let rel_path = pd_cursor_str(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_RELATIVE_PATH,
          ).unwrap_or("")
          let is_screenshot = bucket_name.to_lower().contains("screenshot") ||
            rel_path.to_lower().contains("screenshot") ||
            filename.to_lower().has_prefix("screenshot")
          if !include_screenshots && is_screenshot {
            continue
          }
          all.push(
            @caps_photos.PhotoAsset::new(
              id_str,
              asset_kind,
              filename,
              width~,
              height~,
              duration_sec=dur_ms.to_double() / 1000.0,
              created_at_ms=date_added_sec * 1000L,
              is_screenshot~,
              mime_type~,
            ),
          )
        }
        cur.close()
      }
    }
  }
  let start = if offset < 0 { 0 } else { offset }
  let max_count = if limit <= 0 { all.length() } else { limit }
  let sliced : Array[@caps_photos.PhotoAsset] = []
  let mut i = start
  while i < all.length() && sliced.length() < max_count {
    sliced.push(all[i])
    i += 1
  }
  Ok(sliced)
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn asset_count(
  self,
  kind,
  album_id,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::asset_count(self.mem, kind, album_id)
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let resolver = ctx.content_resolver()
  let proj = android_jstring_array(["_id"])
  let (selection, selection_args) : (
    String?,
    @JniRuntime.JObjectArray[@JavaLang.JString]?,
  ) = match album_id {
    Some(b) if b != "" =>
      (
        Some("\{@AndroidProvider.MediaStore_MediaColumns_BUCKET_ID} = ?"),
        android_jstring_array([b]),
      )
    _ => (None, None)
  }
  let mut total = 0
  for pair in mg_media_uris_for_kind(kind) {
    let cur_obj = resolver.query(pair.1, proj, selection, selection_args, None)
    @JniRuntime.check_jni() catch {
      err => return Err("MediaStore count query failed: \{err}")
    }
    match cur_obj {
      Some(obj) => {
        let cur = @AndroidDatabase.Cursor::from_jobject(obj)
        total += cur.count()
        cur.close()
      }
      None => ()
    }
  }
  Ok(total)
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn read_thumbnail_png(
  self,
  asset_id,
  max_size,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::read_thumbnail_png(
      self.mem,
      asset_id,
      max_size,
    )
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let resolver = ctx.content_resolver()
  let uri = @AndroidNet.Uri::parse(asset_id)
  let sz = if max_size <= 0 { 256 } else { max_size }
  if @AndroidContent.ContentResolver::load_thumbnail_available() {
    let cancel : @AndroidOs.CancellationSignal? = None
    let bmp = resolver.load_thumbnail(
      uri,
      @AndroidUtil.Size::new(sz, sz),
      cancel,
    ) catch {
      err => return Err("ContentResolver.loadThumbnail failed: \{err}")
    }
    let png = android_bitmap_to_png_bytes(bmp)
    bmp.recycle()
    return match png {
      Some(bytes) => Ok(bytes)
      None => Err("Bitmap.compress(PNG) failed for thumbnail")
    }
  }
  let stream_opt = resolver.open_input_stream(uri) catch {
    err => return Err("ContentResolver.openInputStream failed: \{err}")
  }
  match stream_opt {
    None => Err("MediaStore asset stream unavailable: \{asset_id}")
    Some(stream) => {
      let raw_res = mg_read_all_stream_bytes(stream)
      stream.close() catch {
        _ => ()
      }
      match raw_res {
        Err(e) => Err(e)
        Ok(raw) =>
          match @JniRuntime.JByteArray::from_bytes(raw) {
            None => Err("Failed to allocate JByteArray for thumbnail decode")
            Some(jbytes) =>
              match
                @AndroidGraphics.BitmapFactory::decode_byte_array(
                  jbytes,
                  0,
                  raw.length(),
                ) {
                None =>
                  Err("BitmapFactory.decodeByteArray failed for \{asset_id}")
                Some(bmp) => {
                  let w = bmp.width()
                  let h = bmp.height()
                  let longest = if w > h { w } else { h }
                  let mut target = bmp
                  let mut scaled_owned = false
                  if longest > sz && w > 0 && h > 0 {
                    let scale = sz.to_double() / longest.to_double()
                    let dw = (w.to_double() * scale).to_int()
                    let dh = (h.to_double() * scale).to_int()
                    target = @AndroidGraphics.Bitmap::create_scaled_bitmap(
                      bmp,
                      if dw < 1 {
                        1
                      } else {
                        dw
                      },
                      if dh < 1 {
                        1
                      } else {
                        dh
                      },
                      true,
                    )
                    scaled_owned = true
                  }
                  let png = android_bitmap_to_png_bytes(target)
                  if scaled_owned {
                    target.recycle()
                  }
                  bmp.recycle()
                  match png {
                    Some(bytes) => Ok(bytes)
                    None => Err("Bitmap.compress(PNG) failed for thumbnail")
                  }
                }
              }
          }
      }
    }
  }
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn export_original(
  self,
  asset_id,
  dest_path,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::export_original(
      self.mem,
      asset_id,
      dest_path,
    )
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let resolver = ctx.content_resolver()
  let uri = @AndroidNet.Uri::parse(asset_id)
  let input_opt = resolver.open_input_stream(uri) catch {
    err => return Err("ContentResolver.openInputStream failed: \{err}")
  }
  let input = match input_opt {
    Some(s) => s
    None => return Err("MediaStore asset stream unavailable: \{asset_id}")
  }
  let fos = @JavaIo.FileOutputStream::new_string(dest_path) catch {
    err => {
      input.close() catch {
        _ => ()
      }
      return Err("FileOutputStream open failed for \{dest_path}: \{err}")
    }
  }
  let res = mg_copy_streams(input, fos.as_output_stream())
  input.close() catch {
    _ => ()
  }
  fos.close() catch {
    _ => ()
  }
  match res {
    Ok(_) => Ok(dest_path)
    Err(e) => Err(e)
  }
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn list_albums(
  self,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::list_albums(self.mem)
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let resolver = ctx.content_resolver()
  let proj = android_jstring_array([
    @AndroidProvider.MediaStore_MediaColumns_BUCKET_ID,
    @AndroidProvider.MediaStore_MediaColumns_BUCKET_DISPLAY_NAME,
  ])
  let counts : Map[String, (String, Int32)] = Map([])
  let order : Array[String] = []
  for pair in mg_media_uris_for_kind(@caps_photos.MediaAssetKind::All) {
    let cur_obj = resolver.query(pair.1, proj, None, None, None)
    @JniRuntime.check_jni() catch {
      err => return Err("MediaStore albums query failed: \{err}")
    }
    match cur_obj {
      Some(obj) => {
        let cur = @AndroidDatabase.Cursor::from_jobject(obj)
        while cur.move_to_next() {
          let bid = pd_cursor_str(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_BUCKET_ID,
          ).unwrap_or("")
          if bid == "" {
            continue
          }
          let title = pd_cursor_str(
            cur,
            @AndroidProvider.MediaStore_MediaColumns_BUCKET_DISPLAY_NAME,
          ).unwrap_or("Album")
          match counts.get(bid) {
            Some((t, n)) => counts[bid] = (t, n + 1)
            None => {
              counts[bid] = (title, 1)
              order.push(bid)
            }
          }
        }
        cur.close()
      }
      None => ()
    }
  }
  let albums : Array[@caps_photos.PhotoAlbum] = []
  for bid in order {
    match counts.get(bid) {
      Some((title, count)) =>
        albums.push(
          @caps_photos.PhotoAlbum::new(
            bid,
            title,
            asset_count=count,
            is_smart_album=false,
          ),
        )
      None => ()
    }
  }
  Ok(albums)
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn create_album(
  self,
  title,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::create_album(self.mem, title)
  }
  Err(
    "Android MediaStore albums are virtual RELATIVE_PATH folders created when saving media to '\{title}'",
  )
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn add_to_album(
  self,
  album_id,
  asset_ids,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::add_to_album(
      self.mem,
      album_id,
      asset_ids,
    )
  }
  Err(
    "Android MediaStore does not support adding existing assets into virtual bucket album '\{album_id}'",
  )
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn delete_assets(
  self,
  asset_ids,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::delete_assets(self.mem, asset_ids)
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let resolver = ctx.content_resolver()
  let mut deleted = 0
  for id in asset_ids {
    let uri = @AndroidNet.Uri::parse(id)
    let n = resolver.delete(uri, None, None)
    @JniRuntime.check_jni() catch {
      err => return Err("ContentResolver.delete failed for \{id}: \{err}")
    }
    deleted += n
  }
  Ok(deleted)
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn save_to_library(
  self,
  src_path,
  collection,
  album_name,
  mime_type,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::save_to_library(
      self.mem,
      src_path,
      collection,
      album_name,
      mime_type,
    )
  }
  let ctx = match mg_live_ctx(self.headless, self.context, self.activity) {
    Some(c) => c
    None =>
      return Err("Android MediaStore unavailable: no live Android Context")
  }
  let (uri_opt, default_dir, default_mime) : (@AndroidNet.Uri?, String, String) = match
    collection {
    @caps_photos.SaveTargetCollection::Photos
    | @caps_photos.SaveTargetCollection::Pictures =>
      (
        @AndroidProvider.MediaStore_Images_Media::get_external_content_uri(),
        "Pictures",
        "image/jpeg",
      )
    @caps_photos.SaveTargetCollection::Videos =>
      (
        @AndroidProvider.MediaStore_Video_Media::get_external_content_uri(),
        "Movies",
        "video/mp4",
      )
    @caps_photos.SaveTargetCollection::Music =>
      (
        @AndroidProvider.MediaStore_Audio_Media::get_external_content_uri(),
        "Music",
        "audio/mpeg",
      )
    @caps_photos.SaveTargetCollection::Downloads =>
      if @AndroidProvider.MediaStore_Downloads::external_content_uri_available() {
        let u = @AndroidProvider.MediaStore_Downloads::get_external_content_uri() catch {
          err => return Err("MediaStore.Downloads URI failed: \{err}")
        }
        (Some(u), "Download", "application/octet-stream")
      } else {
        return Err("MediaStore.Downloads requires Android 10 (API 29)+")
      }
  }
  let collection_uri = match uri_opt {
    Some(u) => u
    None => return Err("MediaStore collection URI unavailable")
  }
  let values = @AndroidContent.ContentValues::new()
  values.put(
    @AndroidProvider.MediaStore_MediaColumns_DISPLAY_NAME,
    mg_basename(src_path),
  )
  values.put(
    @AndroidProvider.MediaStore_MediaColumns_MIME_TYPE,
    mime_type.unwrap_or(default_mime),
  )
  let rel = match album_name {
    Some(sub) if sub != "" => "\{default_dir}/\{sub}"
    _ => default_dir
  }
  values.put(@AndroidProvider.MediaStore_MediaColumns_RELATIVE_PATH, rel)
  let resolver = ctx.content_resolver()
  let inserted = match resolver.insert(collection_uri, Some(values)) {
    Some(u) => u
    None => return Err("ContentResolver.insert returned null URI")
  }
  @JniRuntime.check_jni() catch {
    err => return Err("ContentResolver.insert failed: \{err}")
  }
  let out_opt = resolver.open_output_stream(inserted) catch {
    err => return Err("ContentResolver.openOutputStream failed: \{err}")
  }
  let out = match out_opt {
    Some(s) => s
    None => return Err("ContentResolver.openOutputStream returned null")
  }
  let fis = @JavaIo.FileInputStream::new_string(src_path) catch {
    err => {
      out.close() catch {
        _ => ()
      }
      return Err("FileInputStream open failed for \{src_path}: \{err}")
    }
  }
  let copy_res = mg_copy_streams(fis.as_input_stream(), out)
  fis.close() catch {
    _ => ()
  }
  out.close() catch {
    _ => ()
  }
  match copy_res {
    Ok(_) => Ok(inserted.to_string_().unwrap_or(""))
    Err(e) => Err(e)
  }
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn on_library_changed(
  self,
  cb,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::on_library_changed(self.mem, cb)
  }
  match mg_live_ctx(self.headless, self.context, self.activity) {
    None => -1
    Some(_) => {
      let id = self.next_listener_id
      self.next_listener_id += 1
      self.listeners[id] = cb
      id
    }
  }
}

///|
pub impl @caps_photos.PhotosDriver for AndroidPhotosDriver with fn off_library_changed(
  self,
  id,
) {
  if self.headless {
    return @caps_photos.PhotosDriver::off_library_changed(self.mem, id)
  }
  match self.listeners.get(id) {
    Some(_) => {
      ignore(self.listeners.remove(id))
      true
    }
    None => false
  }
}

// ============================================================================
// 2. AndroidImageEditDriver (`BitmapFactory` + `Bitmap` + `Matrix` + `MediaMetadataRetriever`)
// ============================================================================

///|
