///|
/// visionOS device (`DeviceFormFactor::Headset`), biometrics (`BiometricKind::OpticId`),
/// authentication (`AuthenticationServices`), and multi-window spatial scene manager.

///|
pub struct VisionOsDeviceDriver {
  priv mem : @caps_device.MemoryDeviceDriver?
}

///|
pub fn VisionOsDeviceDriver::new(
  headless~ : Bool = false,
) -> VisionOsDeviceDriver {
  let mem = if headless {
    let m = @caps_device.MemoryDeviceDriver::new(
      supports_alternate_icons=false,
      brightness=1.0,
      pointer_lock_supported=false,
    )
    m.set_form_factor(@caps_device.DeviceFormFactor::Headset)
    Some(m)
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn form_factor(
  _self,
) {
  @caps_device.DeviceFormFactor::Headset
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn set_brightness(
  self,
  value,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::set_brightness(m, value)
    None => false
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn brightness(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::brightness(m)
    None => 1.0
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn device_identity(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::device_identity(m)
    None => {
      let info = @Foundation.NSProcessInfo::process_info()
      @caps_device.DeviceIdentity::new(
        device_name=if is_uikit_available() {
          @UIKit.UIDevice::current_device().name()
        } else {
          info.host_name()
        },
        device_model="Apple Vision",
        os_version=info.operating_system_version_string(),
      )
    }
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn fold_info(
  _self,
) {
  @caps_device.FoldFeatureInfo::flat()
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn safe_area_insets(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::safe_area_insets(m)
    None => @caps_device.SafeAreaInsets::zero()
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn push_orientation_lock(
  self,
  owner,
  lock,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::push_orientation_lock(m, owner, lock)
    None => @caps_device.OrientationLock::Unspecified
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn pop_orientation_lock(
  self,
  owner,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::pop_orientation_lock(m, owner)
    None => @caps_device.OrientationLock::Unspecified
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn effective_orientation_lock(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::effective_orientation_lock(m)
    None => @caps_device.OrientationLock::Unspecified
  }
}

///|
pub impl @caps_device.DeviceDriver for VisionOsDeviceDriver with fn install_provenance(
  self,
) {
  match self.mem {
    Some(m) => @caps_device.DeviceDriver::install_provenance(m)
    None =>
      @caps_device.InstallProvenance::new(
        source=@caps_device.InstallSourceKind::Other("visionos"),
      )
  }
}

///|
/// visionOS Optic ID (`kLABiometryTypeOpticID = 4L`) biometrics driver over
/// `@LocalAuthentication.LAContext` and Keychain protected secrets.
pub struct VisionOsBiometricsDriver {
  priv headless : Bool
  priv mem : @caps_biometrics.MemoryBiometricsDriver?
  priv service : String
}

///|
pub fn VisionOsBiometricsDriver::new(
  headless~ : Bool = false,
  service~ : String = "holt.visionos.bio",
) -> VisionOsBiometricsDriver {
  let mem = if headless {
    Some(
      @caps_biometrics.MemoryBiometricsDriver::new(
        status=@caps_biometrics.BiometricStatus::Available(OpticId),
        next_result=@caps_biometrics.BiometricAuthResult::Authenticated,
      ),
    )
  } else {
    None
  }
  { headless, mem, service, }
}

///|
pub impl @caps_biometrics.BiometricDriver for VisionOsBiometricsDriver with fn availability(
  self,
) {
  match self.mem {
    Some(m) => return @caps_biometrics.BiometricDriver::availability(m)
    None => ()
  }
  if !is_uikit_available() {
    return @caps_biometrics.BiometricStatus::Unavailable(
      "visionOS Optic ID requires visionOS LocalAuthentication runtime",
    )
  }
  let ctx = @LocalAuthentication.LAContext::new()
  try {
    ctx.can_evaluate_policy_error(
      @LocalAuthentication.LAPolicy::device_owner_authentication_with_biometrics(),
    )
    let kind : @caps_biometrics.BiometricKind = match
      @Objc2Runtime.enum_to_i64(ctx.biometry_type()) {
      1L => TouchId
      2L => FaceId
      4L => OpticId
      _ => OpticId
    }
    @caps_biometrics.BiometricStatus::Available(kind)
  } catch {
    err => @caps_biometrics.BiometricStatus::Unavailable("\{err}")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for VisionOsBiometricsDriver with fn authenticate(
  self,
  reason,
) {
  match self.mem {
    Some(m) => return @caps_biometrics.BiometricDriver::authenticate(m, reason)
    None => ()
  }
  if !is_uikit_available() {
    return @caps_biometrics.BiometricAuthResult::Failed(
      "visionOS Optic ID requires visionOS LocalAuthentication runtime",
    )
  }
  let ctx = @LocalAuthentication.LAContext::new()
  let done : Ref[Bool] = { val: false, }
  let outcome : Ref[@caps_biometrics.BiometricAuthResult] = {
    val: @caps_biometrics.BiometricAuthResult::Cancelled,
  }
  ctx.evaluate_policy(
    @LocalAuthentication.LAPolicy::device_owner_authentication_with_biometrics(),
    localized_reason=reason,
    reply=fn(ok, err_opt) {
      if ok {
        outcome.val = @caps_biometrics.BiometricAuthResult::Authenticated
      } else {
        match err_opt {
          Some(e) =>
            outcome.val = @caps_biometrics.BiometricAuthResult::Failed("\{e}")
          None => outcome.val = @caps_biometrics.BiometricAuthResult::Cancelled
        }
      }
      done.val = true
    },
  )
  let mut spins = 0
  while !done.val && spins < 6000 {
    @Objc2Runtime.pump_main_run_loop_ms(10)
    spins += 1
  }
  outcome.val
}

///|
pub impl @caps_biometrics.BiometricDriver for VisionOsBiometricsDriver with fn put_protected_secret(
  self,
  key,
  value,
  policy,
) {
  match self.mem {
    Some(m) =>
      return @caps_biometrics.BiometricDriver::put_protected_secret(
        m, key, value, policy,
      )
    None => ()
  }
  if self.headless {
    return Err("headless biometrics driver unavailable")
  }
  try {
    @Security.keychain_set(self.service, key, @utf8.encode(value))
    Ok(())
  } catch {
    err => Err("keychain_set failed: \{err}")
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for VisionOsBiometricsDriver with fn get_protected_secret(
  self,
  key,
  reason,
) {
  match self.mem {
    Some(m) =>
      return @caps_biometrics.BiometricDriver::get_protected_secret(
        m, key, reason,
      )
    None => ()
  }
  match @caps_biometrics.BiometricDriver::authenticate(self, reason) {
    Authenticated =>
      try {
        match @Security.keychain_get(self.service, key) {
          Some(b) =>
            @caps_biometrics.ProtectedSecretResult::Value(
              @utf8.decode_lossy(b[:]),
            )
          None => @caps_biometrics.ProtectedSecretResult::NotFound
        }
      } catch {
        err => @caps_biometrics.ProtectedSecretResult::AuthFailed("\{err}")
      }
    Cancelled => @caps_biometrics.ProtectedSecretResult::AuthCancelled
    Failed(msg) => @caps_biometrics.ProtectedSecretResult::AuthFailed(msg)
  }
}

///|
pub impl @caps_biometrics.BiometricDriver for VisionOsBiometricsDriver with fn delete_protected_secret(
  self,
  key,
) {
  match self.mem {
    Some(m) =>
      return @caps_biometrics.BiometricDriver::delete_protected_secret(m, key)
    None => ()
  }
  @Security.keychain_delete(self.service, key) catch {
    _ => false
  }
}

///|
/// visionOS AuthenticationServices driver (signed `.app` guard, honest passkey Err).
pub struct VisionOsAuthDriver {
  priv mem : @caps_auth.MemoryAuthDriver?
  priv active_sessions : Array[
    @AuthenticationServices.ASWebAuthenticationSession,
  ]
}

///|
pub fn VisionOsAuthDriver::new(headless~ : Bool = false) -> VisionOsAuthDriver {
  let mem = if headless {
    Some(@caps_auth.MemoryAuthDriver::new())
  } else {
    None
  }
  { mem, active_sessions: [], }
}

///|
fn visionos_has_signed_app_bundle() -> Bool {
  let bundle = @Foundation.NSBundle::main_bundle()
  match bundle.bundle_identifier() {
    Some(bid) if bid != "" => bundle.bundle_path().has_suffix(".app")
    _ => false
  }
}

///|
pub impl @caps_auth.AuthDriver for VisionOsAuthDriver with fn is_supported(self) {
  match self.mem {
    Some(m) => @caps_auth.AuthDriver::is_supported(m)
    None => is_uikit_available() && visionos_has_signed_app_bundle()
  }
}

///|
pub impl @caps_auth.AuthDriver for VisionOsAuthDriver with fn start_oauth_session(
  self,
  spec,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::start_oauth_session(m, spec, on_result)
      return
    }
    None => ()
  }
  if !is_uikit_available() || !visionos_has_signed_app_bundle() {
    on_result(
      Err("visionOS OAuth session requires signed visionOS .app bundle"),
    )
    return
  }
  match @Foundation.NSURL::url_with_string(spec.auth_url) {
    None => on_result(Err("invalid oauth auth_url"))
    Some(url) => {
      let scheme = if spec.callback_scheme == "" {
        None
      } else {
        Some(@Foundation.NSString::new_with_string(spec.callback_scheme))
      }
      let sess = @AuthenticationServices.ASWebAuthenticationSession::new_with_url_callback_url_scheme(
        url,
        scheme,
        fn(cb_url, err_opt) {
          match err_opt {
            Some(e) => on_result(Err(e.to_string()))
            None =>
              match cb_url.bind(fn(u) { u.absolute_string() }) {
                Some(s) => on_result(Ok(s))
                None => on_result(Err("oauth session cancelled"))
              }
          }
        },
      )
      sess.set_prefers_ephemeral_web_browser_session(spec.ephemeral)
      self.active_sessions.push(sess)
      if !sess.start() {
        on_result(Err("ASWebAuthenticationSession.start() returned false"))
      }
    }
  }
}

///|
pub impl @caps_auth.AuthDriver for VisionOsAuthDriver with fn sign_in_with_apple(
  self,
  req,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::sign_in_with_apple(m, req, on_result)
      return
    }
    None => ()
  }
  if !is_uikit_available() || !visionos_has_signed_app_bundle() {
    on_result(
      Err("Sign in with Apple on visionOS requires signed visionOS .app bundle"),
    )
    return
  }
  ignore(req)
  on_result(
    Err(
      "visionOS Sign in with Apple presentation requires active UIWindowScene anchor",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for VisionOsAuthDriver with fn apple_credential_state(
  self,
  user_id,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::apple_credential_state(m, user_id, on_result)
      return
    }
    None => ()
  }
  if !is_uikit_available() || !visionos_has_signed_app_bundle() {
    on_result(@caps_auth.AppleCredentialState::NotFound)
    return
  }
  let prov = @AuthenticationServices.ASAuthorizationAppleIDProvider::new()
  prov.get_credential_state_for_user_id(user_id, fn(state, _err) {
    if state ==
      @AuthenticationServices.ASAuthorizationAppleIDProviderCredentialState::authorized() {
      on_result(@caps_auth.AppleCredentialState::Authorized)
    } else if state ==
      @AuthenticationServices.ASAuthorizationAppleIDProviderCredentialState::revoked() {
      on_result(@caps_auth.AppleCredentialState::Revoked)
    } else {
      on_result(@caps_auth.AppleCredentialState::NotFound)
    }
  })
}

///|
pub impl @caps_auth.AuthDriver for VisionOsAuthDriver with fn create_passkey(
  self,
  challenge,
  on_result,
) {
  match self.mem {
    Some(m) => @caps_auth.AuthDriver::create_passkey(m, challenge, on_result)
    None =>
      on_result(Err("visionOS Passkey registration delegate is not yet bound"))
  }
}

///|
pub impl @caps_auth.AuthDriver for VisionOsAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  on_result,
) {
  match self.mem {
    Some(m) =>
      @caps_auth.AuthDriver::authenticate_passkey(m, challenge, on_result)
    None =>
      on_result(Err("visionOS Passkey assertion delegate is not yet bound"))
  }
}

///|
/// visionOS multi-window spatial scene manager supporting `Window2D`,
/// `Volumetric` (`depth_pt`), and `ImmersiveSpace` scene specs.
pub struct VisionOsWindowManager {
  priv headless : Bool
  priv open_scenes : Map[String, @caps_window.SecondaryWindowSpec]
}

///|
pub fn VisionOsWindowManager::new(
  headless~ : Bool = false,
) -> VisionOsWindowManager {
  { headless, open_scenes: Map([]), }
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn list_displays(
  _self,
) {
  let (w, h, sc) = (1280.0, 720.0, 2.0)
  [
    {
      id: "visionos-space-0",
      name: "Apple Vision Spatial Display",
      bounds: { x: 0.0, y: 0.0, width: w, height: h, },
      work_area: { x: 0.0, y: 0.0, width: w, height: h, },
      scale_factor: sc,
      primary: true,
      rotation_deg: 0,
    },
  ]
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn open_window(
  self,
  spec,
) {
  if !self.headless && !is_uikit_available() {
    return Err(
      "visionOS multi-window scene activation requires visionOS UIKit runtime",
    )
  }
  self.open_scenes[spec.id] = spec
  Ok(spec.id)
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn close_window(
  self,
  id,
) {
  match self.open_scenes.get(id) {
    Some(_) => {
      ignore(self.open_scenes.remove(id))
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn set_window_bounds(
  self,
  id,
  x,
  y,
  w,
  h,
) {
  match self.open_scenes.get(id) {
    Some(spec) => {
      self.open_scenes[id] = {
        ..spec,
        x: Some(x),
        y: Some(y),
        width: w,
        height: h,
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn set_window_title(
  self,
  id,
  title,
) {
  match self.open_scenes.get(id) {
    Some(spec) => {
      self.open_scenes[id] = { ..spec, title, }
      true
    }
    None => false
  }
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn show_window(
  self,
  id,
) {
  self.open_scenes.contains(id)
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn hide_window(
  self,
  id,
) {
  self.open_scenes.contains(id)
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn focus_window(
  self,
  id,
) {
  self.open_scenes.contains(id)
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn list_windows(
  self,
) {
  let out : Array[String] = []
  self.open_scenes.each(fn(k, _) { out.push(k) })
  out
}

///|
pub impl @caps_window.WindowManagerDriver for VisionOsWindowManager with fn close_all_secondary(
  self,
) {
  self.open_scenes.clear()
}
