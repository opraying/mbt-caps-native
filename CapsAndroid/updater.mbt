///|
/// Platform implementation of `opraying/caps/Updater` (AndroidOtaUpdaterDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidOtaUpdaterDriver {
  ota_dir : String
  priv fs : &@caps_updater.UpdaterFs
  priv mut install_count : Int32
  priv mut last_bundle_path : String?
}

///|
pub fn AndroidOtaUpdaterDriver::new(
  ota_dir~ : String = "",
  fs~ : &@caps_updater.UpdaterFs = @caps_updater.default_updater_fs(),
) -> AndroidOtaUpdaterDriver {
  { ota_dir, fs, install_count: 0, last_bundle_path: None, }
}

///|
pub fn AndroidOtaUpdaterDriver::install_count(
  self : AndroidOtaUpdaterDriver,
) -> Int32 {
  self.install_count
}

///|
pub fn AndroidOtaUpdaterDriver::last_bundle_path(
  self : AndroidOtaUpdaterDriver,
) -> String? {
  self.last_bundle_path
}

///|
fn AndroidOtaUpdaterDriver::resolved_ota_dir(
  self : AndroidOtaUpdaterDriver,
) -> String {
  if self.ota_dir != "" {
    return self.ota_dir
  }
  if @JniRuntime.is_android() {
    match get_android_context() {
      Some(ctx) => ctx.files_dir().absolute_path() + "/app-ota"
      None => "/data/local/tmp/app-ota"
    }
  } else {
    @caps_updater.path_join(@caps_updater.native_temp_dir(), "app-ota")
  }
}

///|
pub impl @caps_updater.UpdaterDriver for AndroidOtaUpdaterDriver with fn platform(
  _self,
) {
  @caps_updater.InstallPlatform::Linux
}

///|
pub impl @caps_updater.UpdaterDriver for AndroidOtaUpdaterDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_updater.UpdaterDriver for AndroidOtaUpdaterDriver with fn check_update(
  _self,
  cfg,
  manifest_bytes,
  sig_text,
  platform_key,
) {
  match
    @caps_updater.check_release(cfg, manifest_bytes, sig_text, platform_key) {
    None => None
    Some(avail) => {
      if !is_allowed_android_ota_url(avail.url) {
        raise @caps_updater.UpdaterError::Unsupported(
          "Android OTA forbids native/DEX payload (Google Play policy): \{avail.url}",
        )
      }
      Some(avail)
    }
  }
}

///|
pub impl @caps_updater.UpdaterDriver for AndroidOtaUpdaterDriver with fn install_update(
  self,
  expected_sha256,
  url,
  payload_bytes,
) {
  if !is_allowed_android_ota_url(url) {
    raise @caps_updater.UpdaterError::Unsupported(
      "Android OTA forbids native/DEX payload (Google Play policy): \{url}",
    )
  }
  if payload_bytes.length() == 0 {
    raise @caps_updater.UpdaterError::DownloadError(
      "empty OTA bundle payload for \{url}",
    )
  }
  if expected_sha256 != "" {
    let actual = @caps_updater.sha256_hex(payload_bytes)
    let want = @caps_updater.ascii_lowercase(expected_sha256)
    if actual != want {
      raise @caps_updater.UpdaterError::DownloadError(
        "OTA SHA-256 mismatch: expected \{want}, got \{actual}",
      )
    }
  }
  let dir = self.resolved_ota_dir()
  self.fs.create_dir_all(dir)
  let staging = @caps_updater.path_join(dir, "staging.jsbundle")
  let current = @caps_updater.path_join(dir, "current.jsbundle")
  let meta_tmp = @caps_updater.path_join(dir, "boot_meta.json.tmp")
  let meta_path = @caps_updater.path_join(dir, "boot_meta.json")
  let existing_meta_json = if self.fs.exists(meta_path) {
    let raw = self.fs.read_file(meta_path) catch { _ => b"" }
    @utf8.decode_lossy(raw[:])
  } else {
    ""
  }
  let base_meta = if existing_meta_json.trim(chars=" \t\r\n").length() > 0 {
    @caps_updater.OtaBootMeta::from_json_string(existing_meta_json) catch {
      _ => @caps_updater.OtaBootMeta::default()
    }
  } else {
    @caps_updater.OtaBootMeta::default()
  }
  let current_high = match base_meta.pending_counter {
    Some(pc) if pc > base_meta.active_counter => pc
    _ => base_meta.active_counter
  }
  let next_counter = current_high + 1UL
  let version_label = if expected_sha256.length() >= 8 {
    expected_sha256[:8].to_owned()
  } else {
    "ota-\{next_counter}"
  }
  let staged_meta_json = match
    @caps_updater.stage_ota_boot(
      existing_meta_json, version_label, next_counter, current,
    ) {
    Ok(j) => j
    Err(reason) => raise @caps_updater.UpdaterError::InstallError(reason)
  }
  self.fs.write_file(staging, payload_bytes, executable=false)
  self.fs.rename(staging, current)
  self.fs.write_file(meta_tmp, @utf8.encode(staged_meta_json), executable=false)
  self.fs.rename(meta_tmp, meta_path)
  self.install_count += 1
  self.last_bundle_path = Some(current)
  current
}

///|
/// Stages a versioned Android OTA JS bundle with explicit monotonic anti-replay
/// counter verification before updating `current.jsbundle` and `boot_meta.json`.
pub fn AndroidOtaUpdaterDriver::stage_versioned_update(
  self : AndroidOtaUpdaterDriver,
  version : String,
  counter : UInt64,
  expected_sha256 : String,
  url : String,
  payload_bytes : Bytes,
) -> String raise @caps_updater.UpdaterError {
  if !is_allowed_android_ota_url(url) {
    raise @caps_updater.UpdaterError::Unsupported(
      "Android OTA forbids native/DEX payload (Google Play policy): \{url}",
    )
  }
  if payload_bytes.length() == 0 {
    raise @caps_updater.UpdaterError::DownloadError(
      "empty OTA bundle payload for \{url}",
    )
  }
  if expected_sha256 != "" {
    let actual = @caps_updater.sha256_hex(payload_bytes)
    let want = @caps_updater.ascii_lowercase(expected_sha256)
    if actual != want {
      raise @caps_updater.UpdaterError::DownloadError(
        "OTA SHA-256 mismatch: expected \{want}, got \{actual}",
      )
    }
  }
  let dir = self.resolved_ota_dir()
  self.fs.create_dir_all(dir)
  let staging = @caps_updater.path_join(dir, "staging.jsbundle")
  let current = @caps_updater.path_join(dir, "current.jsbundle")
  let meta_tmp = @caps_updater.path_join(dir, "boot_meta.json.tmp")
  let meta_path = @caps_updater.path_join(dir, "boot_meta.json")
  let existing_meta_json = if self.fs.exists(meta_path) {
    let raw = self.fs.read_file(meta_path) catch { _ => b"" }
    @utf8.decode_lossy(raw[:])
  } else {
    ""
  }
  let staged_meta_json = match
    @caps_updater.stage_ota_boot(existing_meta_json, version, counter, current) {
    Ok(j) => j
    Err(reason) => raise @caps_updater.UpdaterError::InstallError(reason)
  }
  self.fs.write_file(staging, payload_bytes, executable=false)
  self.fs.rename(staging, current)
  self.fs.write_file(meta_tmp, @utf8.encode(staged_meta_json), executable=false)
  self.fs.rename(meta_tmp, meta_path)
  self.install_count += 1
  self.last_bundle_path = Some(current)
  current
}

///|
/// Android OTA startup guard decision produced by `android_ota_begin_boot`.
#derive(Eq, Debug)
pub(all) enum AndroidOtaBootAction {
  LoadOta(String)
  RolledBack(String)
  UseBundled
}

///|
fn write_android_ota_boot_meta(meta_path : String, json_str : String) -> Bool {
  let tmp_path = "\{meta_path}.tmp"
  match android_fs_write_all(tmp_path, @utf8.encode(json_str)) {
    Ok(_) =>
      match android_fs_rename(tmp_path, meta_path) {
        Ok(_) => true
        Err(_) =>
          match android_fs_write_all(meta_path, @utf8.encode(json_str)) {
            Ok(_) => true
            Err(_) => false
          }
      }
    Err(_) => false
  }
}

///|
/// Inspects `<files_dir>/app-ota/boot_meta.json` via `@caps_updater.begin_ota_boot`,
/// persists updated attempt/rollback state, and removes `current.jsbundle` when a
/// crash-loop rollback is triggered.
pub fn android_ota_begin_boot(files_dir : String) -> AndroidOtaBootAction {
  if files_dir.length() == 0 {
    return UseBundled
  }
  let ota_dir = "\{files_dir}/app-ota"
  let meta_path = "\{ota_dir}/boot_meta.json"
  let bundle_path = "\{ota_dir}/current.jsbundle"
  let has_bundle = match android_fs_stat(bundle_path) {
    Some((is_dir, size, _)) => !is_dir && size > 0L
    None => false
  }
  let (has_meta_file, initial_meta_json) = match
    android_fs_read_all(meta_path) {
    Ok(bytes) => (true, @utf8.decode_lossy(bytes[:]))
    Err(_) =>
      if !has_bundle {
        return UseBundled
      } else {
        match @caps_updater.stage_ota_boot("", "staged-ota", 1UL, bundle_path) {
          Ok(seed) => (false, seed)
          Err(_) => return UseBundled
        }
      }
  }
  let (decision, updated_json) = @caps_updater.begin_ota_boot(
    initial_meta_json, bundle_path,
  )
  match decision {
    @caps_updater.OtaBootDecision::LoadOta(path) => {
      ignore(write_android_ota_boot_meta(meta_path, updated_json))
      LoadOta(path)
    }
    @caps_updater.OtaBootDecision::RollbackToBundled(reason) => {
      ignore(write_android_ota_boot_meta(meta_path, updated_json))
      ignore(android_fs_remove(bundle_path, false))
      RolledBack(reason)
    }
    @caps_updater.OtaBootDecision::UseBundled => {
      if has_meta_file && updated_json != initial_meta_json {
        ignore(write_android_ota_boot_meta(meta_path, updated_json))
      }
      UseBundled
    }
  }
}

///|
/// Promotes any pending Android OTA in `<files_dir>/app-ota/boot_meta.json` to
/// confirmed active and resets its unconfirmed attempt counter to 0.
pub fn android_ota_mark_healthy(files_dir : String) -> Bool {
  if files_dir.length() == 0 {
    return false
  }
  let meta_path = "\{files_dir}/app-ota/boot_meta.json"
  match android_fs_read_all(meta_path) {
    Ok(bytes) => {
      let current_json = @utf8.decode_lossy(bytes[:])
      let updated = @caps_updater.mark_ota_boot_healthy(current_json)
      write_android_ota_boot_meta(meta_path, updated)
    }
    Err(_) => false
  }
}

///|
pub fn android_updater_driver(
  ota_dir~ : String = "",
  fs~ : &@caps_updater.UpdaterFs = @caps_updater.default_updater_fs(),
) -> AndroidOtaUpdaterDriver {
  AndroidOtaUpdaterDriver::new(ota_dir~, fs~)
}
