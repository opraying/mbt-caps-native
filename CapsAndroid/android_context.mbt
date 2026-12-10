///|
let active_android_context : Ref[@AndroidContent.Context?] = { val: None, }

///|
pub fn set_android_context(ctx : @AndroidContent.Context?) -> Unit {
  active_android_context.val = ctx
}

///|
pub fn get_android_context() -> @AndroidContent.Context? {
  active_android_context.val
}

///|
pub fn android_device_id() -> Result[String, String] {
  if !@JniRuntime.is_android() {
    return Err("android_device_id requires an Android JVM")
  }
  let ctx = match active_android_context.val {
    Some(c) => c
    None => return Err("android_device_id requires an active Android Context")
  }
  let resolver = ctx.content_resolver()
  match
    @AndroidProvider.Settings_Secure::get_string(
      resolver,
      @AndroidProvider.Settings_Secure_ANDROID_ID,
    ) {
    Some(id) if id != "" => Ok(id)
    _ => Err("Settings.Secure.ANDROID_ID is unavailable")
  }
}

///|
pub fn android_install_apk(package_path : String) -> Result[Unit, String] {
  if package_path.length() == 0 {
    return Err("apk path is empty")
  }
  if !package_path.to_lower().has_suffix(".apk") {
    return Err("package is not an apk")
  }
  if !@JniRuntime.is_android() {
    return Err("PackageInstaller session is not linked")
  }
  let ctx = match active_android_context.val {
    Some(c) => c
    None =>
      return Err("PackageInstaller session requires active Android Context")
  }
  try {
    let fis = @JavaIo.FileInputStream::new_string(package_path)
    let input = fis.as_input_stream()
    let pm = @AndroidContentPm.PackageManager::from_jobject(
      ctx.package_manager(),
    )
    let installer = pm.package_installer()
    let params = @AndroidContentPm.PackageInstaller_SessionParams::new(
      @AndroidContentPm.PackageInstaller_SessionParams_MODE_FULL_INSTALL,
    )
    let session_id = installer.create_session(params)
    let session = installer.open_session(session_id)
    let out = session.open_write("base.apk", 0L, -1L)
    match @JniRuntime.JByteArray::make(8192) {
      Some(buf) => {
        let mut n = input.read_array_byte(buf)
        while n > 0 {
          out.write_int_int(buf, 0, n)
          n = input.read_array_byte(buf)
        }
      }
      None => {
        input.close()
        out.close()
        session.abandon()
        return Err("PackageInstaller buffer allocation failed")
      }
    }
    input.close()
    session.fsync(out)
    out.close()
    let intent = @AndroidContent.Intent::new_string(
      "com.example.android.INSTALL_COMPLETE",
    )
    match
      @AndroidApp.PendingIntent::get_broadcast(
        ctx,
        session_id,
        intent,
        @AndroidApp.PendingIntent_FLAG_IMMUTABLE,
      ) {
      Some(pi) => {
        session.commit(pi.intent_sender())
        session.close()
        Ok(())
      }
      None => {
        session.abandon()
        session.close()
        Err("PendingIntent::get_broadcast returned null")
      }
    }
  } catch {
    err => Err("PackageInstaller session failed: \{err}")
  }
}
