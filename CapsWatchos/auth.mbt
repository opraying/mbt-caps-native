///|
/// Platform implementation of `opraying/caps/Auth` (WatchOsAuthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsAuthDriver {
  active_sessions : Array[@AuthenticationServices.ASWebAuthenticationSession]
}

///|
pub fn WatchOsAuthDriver::new() -> WatchOsAuthDriver {
  { active_sessions: [], }
}

///|
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn is_supported(_self) {
  @AuthenticationServices.ASAuthorizationAppleIDProvider::static_class()
  is Some(_)
}

///|
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn start_oauth_session(
  self,
  spec,
  on_result,
) {
  if @AuthenticationServices.ASWebAuthenticationSession::static_class() is None {
    on_result(Err("ASWebAuthenticationSession unavailable"))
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
      let session = @AuthenticationServices.ASWebAuthenticationSession::new_with_url_callback_url_scheme(
        url,
        scheme,
        fn(cb_url, err) {
          match err {
            Some(e) => on_result(Err(e.to_string()))
            None =>
              match cb_url.bind(fn(u) { u.absolute_string() }) {
                Some(s) => on_result(Ok(s))
                None => on_result(Err("oauth session cancelled"))
              }
          }
        },
      )
      session.set_prefers_ephemeral_web_browser_session(spec.ephemeral)
      self.active_sessions.push(session)
      if !session.start() {
        on_result(Err("failed to start ASWebAuthenticationSession"))
      }
    }
  }
}

///|
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn sign_in_with_apple(
  _self,
  req,
  on_result,
) {
  if @AuthenticationServices.ASAuthorizationAppleIDProvider::static_class()
    is None {
    on_result(Err("AuthenticationServices unavailable"))
    return
  }
  let provider = @AuthenticationServices.ASAuthorizationAppleIDProvider::new()
  let apple_req = provider.create_request()
  match req.nonce {
    Some(n) if n != "" =>
      apple_req
      .as_asauthorizationopenidrequest()
      .set_nonce(Some(@Foundation.NSString::of(n)))
    _ => ()
  }
  if !watchos_has_app_bundle() {
    on_result(
      Err(
        "Sign in with Apple requires a signed watchOS app bundle with Apple ID entitlement",
      ),
    )
    return
  }
  let ctrl = @AuthenticationServices.ASAuthorizationController::alloc().init_with_authorization_requests(
    @Foundation.NSArrayOf::from_array([apple_req.as_asauthorizationrequest()]),
  )
  ctrl.perform_requests()
  on_result(
    Err(
      "Sign in with Apple authorization presentation requires delegate completion",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn apple_credential_state(
  _self,
  user_id,
  on_result,
) {
  if @AuthenticationServices.ASAuthorizationAppleIDProvider::static_class()
    is None {
    on_result(@caps_auth.AppleCredentialState::NotFound)
    return
  }
  let provider = @AuthenticationServices.ASAuthorizationAppleIDProvider::new()
  provider.get_credential_state_for_user_id(user_id, fn(state, _err) {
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
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn create_passkey(
  _self,
  _challenge,
  on_result,
) {
  on_result(Err("WebAuthn passkey enrollment is unsupported on watchOS"))
}

///|
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn authenticate_passkey(
  _self,
  _challenge,
  on_result,
) {
  on_result(Err("WebAuthn passkey assertion is unsupported on watchOS"))
}

///|
pub impl @caps_auth.AuthDriver for WatchOsAuthDriver with fn sign_in_with_google(
  _self,
  _req,
  on_result,
) {
  on_result(
    @caps_auth.GoogleAuthResult::Unavailable(
      "Google Sign-In is unsupported on watchOS; use Sign in with Apple",
    ),
  )
}

// ============================================================================
// 8. In-App Purchases (`StoreKit` `SKPaymentQueue` + `SKProductsRequest`)
// ============================================================================

///|
