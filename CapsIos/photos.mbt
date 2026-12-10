///|
/// Platform implementation of `opraying/caps/Photos` (IosPhotosDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Pure-MoonBit iOS media-gallery, image-edit, and analytics capability drivers:
/// - `IosPhotosDriver`: `Photos` (`PHPhotoLibrary`, `PHAsset`, `PHAssetCollection`,
///   `PHAssetChangeRequest`, `PHAssetCollectionChangeRequest`, `PHImageManager`)
///   + `PhotosUI` (`presentLimitedLibraryPickerFromViewController:`)
/// - `IosImageEditDriver`: `CoreGraphics` + `ImageIO` (`CGImageSource`,
///   `CGImageDestination`, `CGImage::create_rgba8_zero_copy`) + `AVFoundation`
///   (`AVAssetImageGenerator`)
/// - `IosAnalyticsDriver`: `NSUserDefaults`-backed app instance ID, consent state,
///   and offline GA4 Measurement Protocol queue
///
/// (`RecentDocsDriver` on iOS uses `@caps_desktop_io.NoopRecentDocsDriver::new()`
/// in `cap_bundle.mbt` for honest mobile behavior: `is_supported() == false`.)

// ============================================================================
// 1. Photos (`Photos.framework` + `PhotosUI.framework`)
// ============================================================================

///|
pub struct IosPhotosDriver {
  headless : Bool
  mem : @caps_photos.MemoryPhotosDriver
  fb : &@caps_photos.PhotosDriver
  listeners : Map[Int32, () -> Unit]
  mut next_listener_id : Int32
}

///|
pub fn IosPhotosDriver::new(headless~ : Bool = false) -> IosPhotosDriver {
  let mem = @caps_photos.MemoryPhotosDriver::new()
  { headless, mem, fb: mem, listeners: {}, next_listener_id: 1, }
}

///|
pub fn IosPhotosDriver::fallback(
  self : IosPhotosDriver,
) -> @caps_photos.MemoryPhotosDriver {
  self.mem
}

///|
fn ios_map_ph_auth_status(
  s : @Photos.PHAuthorizationStatus,
) -> @caps_photos.PhotoAccessStatus {
  if s == @Photos.PHAuthorizationStatus::authorized() {
    @caps_photos.PhotoAccessStatus::Authorized
  } else if s == @Photos.PHAuthorizationStatus::limited() {
    @caps_photos.PhotoAccessStatus::Limited
  } else if s == @Photos.PHAuthorizationStatus::denied() {
    @caps_photos.PhotoAccessStatus::Denied
  } else if s == @Photos.PHAuthorizationStatus::restricted() {
    @caps_photos.PhotoAccessStatus::Restricted
  } else {
    @caps_photos.PhotoAccessStatus::NotDetermined
  }
}

///|
fn ios_map_ph_media_type(
  mt : @Photos.PHAssetMediaType,
) -> @caps_photos.MediaAssetKind {
  if mt == @Photos.PHAssetMediaType::video() {
    @caps_photos.MediaAssetKind::Video
  } else if mt == @Photos.PHAssetMediaType::audio() {
    @caps_photos.MediaAssetKind::Audio
  } else {
    @caps_photos.MediaAssetKind::Photo
  }
}

///|
fn ios_ph_asset_to_cap(asset : @Photos.PHAsset) -> @caps_photos.PhotoAsset {
  let id = asset.as_phobject().local_identifier()
  let kind = ios_map_ph_media_type(asset.media_type())
  let resources = @Photos.PHAssetResource::asset_resources_for_asset(asset)
    .as_nsarray()
    .to_objects()
  let mut filename = id
  let mut mime_type = match kind {
    @caps_photos.MediaAssetKind::Video => "video/mp4"
    @caps_photos.MediaAssetKind::Audio => "audio/mpeg"
    _ => "image/jpeg"
  }
  if resources.length() > 0 {
    match (@Objc2Runtime.cast(resources[0]) : @Photos.PHAssetResource?) {
      Some(res) => {
        let orig = res.original_filename()
        if orig != "" {
          filename = orig
        }
        let uti = res.uniform_type_identifier()
        if uti.contains("png") {
          mime_type = "image/png"
        } else if uti.contains("heic") {
          mime_type = "image/heic"
        } else if uti.contains("quicktime") {
          mime_type = "video/quicktime"
        }
      }
      None => ()
    }
  }
  let created_at_ms = match asset.creation_date() {
    Some(d) => (d.time_interval_since1970() * 1000.0).to_int64()
    None => 0L
  }
  let is_screenshot = (
      asset.media_subtypes().bits() &
      @Photos.PHAssetMediaSubtype::photo_screenshot().bits()
    ) !=
    0L
  @caps_photos.PhotoAsset::new(
    id,
    kind,
    filename,
    width=asset.pixel_width().to_int(),
    height=asset.pixel_height().to_int(),
    duration_sec=asset.duration(),
    created_at_ms~,
    is_favorite=asset.is_favorite(),
    is_screenshot~,
    mime_type~,
  )
}

///|
fn ios_ns_string_array(
  items : Array[String],
) -> @Foundation.NSArrayOf[@Foundation.NSString] {
  let arr = @Foundation.NSMutableArray::array()
  for s in items {
    arr.add_object(@Foundation.NSString::of(s).as_nsobject())
  }
  @Foundation.NSArrayOf::from_nsarray(arr.as_nsarray())
}

///|
fn ios_fetch_assets_result(
  kind : @caps_photos.MediaAssetKind,
  album_id : String?,
) -> @Photos.PHFetchResult? {
  match album_id {
    Some(aid) => {
      let colls = @Photos.PHAssetCollection::fetch_asset_collections_with_local_identifiers(
        ios_ns_string_array([aid]),
      )
      if colls.count() == 0UL {
        return None
      }
      match
        (
          @Objc2Runtime.cast(colls.object_at_index(0UL)) :
          @Photos.PHAssetCollection?) {
        Some(coll) =>
          Some(@Photos.PHAsset::fetch_assets_in_asset_collection(coll))
        None => None
      }
    }
    None =>
      match kind {
        @caps_photos.MediaAssetKind::All =>
          Some(@Photos.PHAsset::fetch_assets_with_options(None))
        @caps_photos.MediaAssetKind::Photo =>
          Some(
            @Photos.PHAsset::fetch_assets_with_media_type(
              @Photos.PHAssetMediaType::image(),
            ),
          )
        @caps_photos.MediaAssetKind::Video =>
          Some(
            @Photos.PHAsset::fetch_assets_with_media_type(
              @Photos.PHAssetMediaType::video(),
            ),
          )
        @caps_photos.MediaAssetKind::Audio =>
          Some(
            @Photos.PHAsset::fetch_assets_with_media_type(
              @Photos.PHAssetMediaType::audio(),
            ),
          )
      }
  }
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn access_status(
  self,
) {
  if self.headless {
    return self.fb.access_status()
  }
  if @Photos.PHPhotoLibrary::static_class() is None {
    return @caps_photos.PhotoAccessStatus::Unsupported
  }
  ios_map_ph_auth_status(
    @Photos.PHPhotoLibrary::authorization_status_for_access_level(
      @Photos.PHAccessLevel::read_write(),
    ),
  )
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn request_access(
  self,
  read_write,
) {
  if self.headless {
    return self.fb.request_access(read_write)
  }
  if @Photos.PHPhotoLibrary::static_class() is None {
    return @caps_photos.PhotoAccessStatus::Unsupported
  }
  let level = if read_write {
    @Photos.PHAccessLevel::read_write()
  } else {
    @Photos.PHAccessLevel::add_only()
  }
  @Photos.PHPhotoLibrary::request_authorization_for_access_level(level, handler=fn(
    _status,
  ) {
    ()
  })
  ios_map_ph_auth_status(
    @Photos.PHPhotoLibrary::authorization_status_for_access_level(level),
  )
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn manage_limited_library(
  self,
) {
  if self.headless {
    return self.fb.manage_limited_library()
  }
  if !@UIKit.is_uikit_available() {
    return Err("UIKit unavailable: cannot present limited photo library picker")
  }
  match
    @UIKit.UIApplication::shared_application()
    .bind(fn(app) { app.active_key_window() })
    .bind(fn(w) { w.root_view_controller() }) {
    Some(vc) => {
      @PhotosUI.ph_photo_library_present_limited_library_picker_from_view_controller(
        @Photos.PHPhotoLibrary::shared_photo_library(),
        vc,
      )
      Ok(())
    }
    None =>
      Err(
        "No root UIViewController available to present limited library picker",
      )
  }
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn list_assets(
  self,
  kind,
  album_id,
  include_screenshots,
  offset,
  limit,
) {
  if self.headless {
    return self.fb.list_assets(
      kind, album_id, include_screenshots, offset, limit,
    )
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library read access is not granted")
  }
  let fetched = match ios_fetch_assets_result(kind, album_id) {
    Some(r) => r
    None => return Ok([])
  }
  let out : Array[@caps_photos.PhotoAsset] = []
  let total = fetched.count().to_int()
  let mut matched = 0
  let max_items = if limit <= 0 { total } else { limit }
  for i = 0; i < total; i = i + 1 {
    match
      (
        @Objc2Runtime.cast(fetched.object_at_index(i.to_uint64())) :
        @Photos.PHAsset?) {
      Some(asset) => {
        let cap = ios_ph_asset_to_cap(asset)
        let kind_ok = kind == @caps_photos.MediaAssetKind::All ||
          cap.kind == kind
        let ss_ok = include_screenshots || !cap.is_screenshot
        if kind_ok && ss_ok {
          if matched >= offset && out.length() < max_items {
            out.push(cap)
          }
          matched += 1
          if out.length() >= max_items {
            break
          }
        }
      }
      None => ()
    }
  }
  Ok(out)
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn asset_count(
  self,
  kind,
  album_id,
) {
  if self.headless {
    return self.fb.asset_count(kind, album_id)
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library read access is not granted")
  }
  match ios_fetch_assets_result(kind, album_id) {
    None => Ok(0)
    Some(fetched) =>
      match (album_id, kind) {
        (Some(_), @caps_photos.MediaAssetKind::Photo) =>
          Ok(
            fetched
            .count_of_assets_with_media_type(@Photos.PHAssetMediaType::image())
            .to_int(),
          )
        (Some(_), @caps_photos.MediaAssetKind::Video) =>
          Ok(
            fetched
            .count_of_assets_with_media_type(@Photos.PHAssetMediaType::video())
            .to_int(),
          )
        (Some(_), @caps_photos.MediaAssetKind::Audio) =>
          Ok(
            fetched
            .count_of_assets_with_media_type(@Photos.PHAssetMediaType::audio())
            .to_int(),
          )
        _ => Ok(fetched.count().to_int())
      }
  }
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn read_thumbnail_png(
  self,
  asset_id,
  max_size,
) {
  if self.headless {
    return self.fb.read_thumbnail_png(asset_id, max_size)
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library read access is not granted")
  }
  let fetched = @Photos.PHAsset::fetch_assets_with_local_identifiers(
    ios_ns_string_array([asset_id]),
  )
  if fetched.count() == 0UL {
    return Err("Photo asset not found: \{asset_id}")
  }
  let asset = match
    (@Objc2Runtime.cast(fetched.object_at_index(0UL)) : @Photos.PHAsset?) {
    Some(a) => a
    None => return Err("Invalid PHAsset for id: \{asset_id}")
  }
  let opts = @Photos.PHImageRequestOptions::new()
  opts.set_synchronous(true)
  opts.set_network_access_allowed(true)
  let raw_ref : Ref[Bytes?] = { val: None, }
  ignore(
    @Photos.PHImageManager::default_manager().request_image_data_and_orientation_for_asset(
      asset,
      options=Some(opts),
      result_handler=fn(data_opt, _uti, _orient, _info) {
        match data_opt {
          Some(d) => raw_ref.val = Some(d.to_bytes())
          None => ()
        }
      },
    ),
  )
  let raw = match raw_ref.val {
    Some(b) => b
    None => return Err("Failed to load image data for asset: \{asset_id}")
  }
  let side = if max_size > 0 { max_size } else { 256 }
  match
    @ImageIO.cg_image_source_decode_rgba(
      raw,
      max_side=side,
      premultiplied=false,
      srgb=true,
    ) {
    Some((w, h, rgba)) =>
      match @caps_imageedit.RgbaImage::new(w, h, rgba) {
        Ok(img) => Ok(@caps_imageedit.encode_rgba_png(img))
        Err(e) => Err(e)
      }
    None => Err("Failed to decode thumbnail image via ImageIO")
  }
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn export_original(
  self,
  asset_id,
  dest_path,
) {
  if self.headless {
    return self.fb.export_original(asset_id, dest_path)
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library read access is not granted")
  }
  let fetched = @Photos.PHAsset::fetch_assets_with_local_identifiers(
    ios_ns_string_array([asset_id]),
  )
  if fetched.count() == 0UL {
    return Err("Photo asset not found: \{asset_id}")
  }
  let asset = match
    (@Objc2Runtime.cast(fetched.object_at_index(0UL)) : @Photos.PHAsset?) {
    Some(a) => a
    None => return Err("Invalid PHAsset for id: \{asset_id}")
  }
  let opts = @Photos.PHImageRequestOptions::new()
  opts.set_synchronous(true)
  opts.set_network_access_allowed(true)
  let data_ref : Ref[@Foundation.NSData?] = { val: None, }
  ignore(
    @Photos.PHImageManager::default_manager().request_image_data_and_orientation_for_asset(
      asset,
      options=Some(opts),
      result_handler=fn(data_opt, _uti, _orient, _info) {
        data_ref.val = data_opt
      },
    ),
  )
  match data_ref.val {
    None => Err("Failed to read original data for asset: \{asset_id}")
    Some(ns_data) => {
      let url = @Foundation.NSURL::file_url_with_path(dest_path)
      if ns_data.write_to_url_atomically(url, true) {
        Ok(dest_path)
      } else {
        Err("Failed to write exported asset to: \{dest_path}")
      }
    }
  }
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn list_albums(self) {
  if self.headless {
    return self.fb.list_albums()
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library read access is not granted")
  }
  let out : Array[@caps_photos.PhotoAlbum] = []
  let collect = fn(
    c_type : @Photos.PHAssetCollectionType,
    subtype : @Photos.PHAssetCollectionSubtype,
    is_smart : Bool,
  ) {
    let res = @Photos.PHAssetCollection::fetch_asset_collections_with_type(
      c_type,
      subtype~,
    )
    let n = res.count().to_int()
    for i = 0; i < n; i = i + 1 {
      match
        (
          @Objc2Runtime.cast(res.object_at_index(i.to_uint64())) :
          @Photos.PHAssetCollection?) {
        Some(coll) => {
          let id = coll.as_phobject().local_identifier()
          let title = coll.as_phcollection().localized_title().unwrap_or("")
          let est = coll.estimated_asset_count()
          let count = if est > 2147483647UL { 0 } else { est.to_int() }
          out.push(
            @caps_photos.PhotoAlbum::new(
              id,
              title,
              asset_count=count,
              is_smart_album=is_smart,
            ),
          )
        }
        None => ()
      }
    }
  }
  collect(
    @Photos.PHAssetCollectionType::album(),
    @Photos.PHAssetCollectionSubtype::album_regular(),
    false,
  )
  collect(
    @Photos.PHAssetCollectionType::smart_album(),
    @Photos.PHAssetCollectionSubtype::smart_album_generic(),
    true,
  )
  Ok(out)
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn create_album(
  self,
  title,
) {
  if self.headless {
    return self.fb.create_album(title)
  }
  if title == "" {
    return Err("Album title must be non-empty")
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library access is not granted")
  }
  let created_id : Ref[String] = { val: "", }
  @Photos.PHPhotoLibrary::shared_photo_library().perform_changes_and_wait(fn() {
    let req = @Photos.PHAssetCollectionChangeRequest::creation_request_for_asset_collection_with_title(
      title,
    )
    created_id.val = req
      .placeholder_for_created_asset_collection()
      .as_phobject()
      .local_identifier()
  }) catch {
    err => return Err(err.to_string())
  }
  Ok(@caps_photos.PhotoAlbum::new(created_id.val, title))
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn add_to_album(
  self,
  album_id,
  asset_ids,
) {
  if self.headless {
    return self.fb.add_to_album(album_id, asset_ids)
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library access is not granted")
  }
  let colls = @Photos.PHAssetCollection::fetch_asset_collections_with_local_identifiers(
    ios_ns_string_array([album_id]),
  )
  if colls.count() == 0UL {
    return Err("Album not found: \{album_id}")
  }
  let coll = match
    (@Objc2Runtime.cast(colls.object_at_index(0UL)) : @Photos.PHAssetCollection?) {
    Some(c) => c
    None => return Err("Invalid album collection: \{album_id}")
  }
  let assets = @Photos.PHAsset::fetch_assets_with_local_identifiers(
    ios_ns_string_array(asset_ids),
  )
  @Photos.PHPhotoLibrary::shared_photo_library().perform_changes_and_wait(fn() {
    match
      @Photos.PHAssetCollectionChangeRequest::change_request_for_asset_collection(
        coll,
      ) {
      Some(req) => req.add_assets(assets.as_nsfastenumeration())
      None => ()
    }
  }) catch {
    err => return Err(err.to_string())
  }
  Ok(())
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn delete_assets(
  self,
  asset_ids,
) {
  if self.headless {
    return self.fb.delete_assets(asset_ids)
  }
  if !@caps_photos.PhotosDriver::access_status(self).can_read() {
    return Err("Photos library access is not granted")
  }
  let assets = @Photos.PHAsset::fetch_assets_with_local_identifiers(
    ios_ns_string_array(asset_ids),
  )
  let count = assets.count().to_int()
  @Photos.PHPhotoLibrary::shared_photo_library().perform_changes_and_wait(fn() {
    @Photos.PHAssetChangeRequest::delete_assets(assets.as_nsfastenumeration())
  }) catch {
    err => return Err(err.to_string())
  }
  Ok(count)
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn save_to_library(
  self,
  src_path,
  collection,
  album_name,
  mime_type,
) {
  if self.headless {
    return self.fb.save_to_library(src_path, collection, album_name, mime_type)
  }
  ignore(album_name)
  ignore(mime_type)
  if !@Foundation.NSFileManager::default_manager().file_exists_at_path(src_path) {
    return Err("Source file does not exist: \{src_path}")
  }
  let url = @Foundation.NSURL::file_url_with_path(src_path)
  let created_id : Ref[String] = { val: "", }
  @Photos.PHPhotoLibrary::shared_photo_library().perform_changes_and_wait(fn() {
    let req_opt = match collection {
      @caps_photos.SaveTargetCollection::Videos =>
        @Photos.PHAssetChangeRequest::creation_request_for_asset_from_video_at_file_url(
          url,
        )
      _ =>
        @Photos.PHAssetChangeRequest::creation_request_for_asset_from_image_at_file_url(
          url,
        )
    }
    match req_opt {
      Some(req) =>
        match req.placeholder_for_created_asset() {
          Some(ph) => created_id.val = ph.as_phobject().local_identifier()
          None => ()
        }
      None => ()
    }
  }) catch {
    err => return Err(err.to_string())
  }
  if created_id.val == "" {
    Err("PHAssetChangeRequest did not create an asset for: \{src_path}")
  } else {
    Ok(created_id.val)
  }
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn on_library_changed(
  self,
  cb,
) {
  if self.headless {
    return self.fb.on_library_changed(cb)
  }
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners[id] = cb
  id
}

///|
pub impl @caps_photos.PhotosDriver for IosPhotosDriver with fn off_library_changed(
  self,
  id,
) {
  if self.headless {
    return self.fb.off_library_changed(id)
  }
  if self.listeners.contains(id) {
    ignore(self.listeners.remove(id))
    true
  } else {
    false
  }
}

// ============================================================================
// 2. ImageEdit (`CoreGraphics` + `ImageIO` + `AVFoundation`)
// ============================================================================

///|
