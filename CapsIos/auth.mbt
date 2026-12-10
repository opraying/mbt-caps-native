///|
/// Platform implementation of `opraying/caps/Auth` (IosAuthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct IosAuthDriver {
  headless : Bool
  fallback : &@caps_auth.AuthDriver
  active_sessions : Array[@AuthenticationServices.ASWebAuthenticationSession]
  priv active_web_anchors : Array[
    @AuthenticationServices.ASWebAuthenticationPresentationContextProviding,
  ]
  priv active_auth_controllers : Array[
    @AuthenticationServices.ASAuthorizationController,
  ]
  priv active_auth_delegates : Array[
    @AuthenticationServices.ASAuthorizationControllerDelegate,
  ]
  priv active_auth_anchors : Array[
    @AuthenticationServices.ASAuthorizationControllerPresentationContextProviding,
  ]
}

///|
pub fn IosAuthDriver::new(headless~ : Bool = false) -> IosAuthDriver {
  {
    headless,
    fallback: @caps_auth.MemoryAuthDriver::new(),
    active_sessions: [],
    active_web_anchors: [],
    active_auth_controllers: [],
    active_auth_delegates: [],
    active_auth_anchors: [],
  }
}

///|
fn ios_has_signed_app_bundle() -> Bool {
  if !@UIKit.is_uikit_available() {
    return false
  }
  let bundle = @Foundation.NSBundle::main_bundle()
  match bundle.bundle_identifier() {
    Some(bid) if bid != "" => bundle.bundle_path().has_suffix(".app")
    _ => false
  }
}

///|
fn ios_presentation_anchor_obj() -> @Foundation.NSObject? {
  if !@UIKit.is_uikit_available() {
    return None
  }
  @UIKit.UIApplication::shared_application()
  .bind(fn(app) { app.active_key_window() })
  .map(fn(w) { w.as_nsobject() })
}

///|
fn IosAuthDriver::attach_web_presentation_anchor(
  self : IosAuthDriver,
  session : @AuthenticationServices.ASWebAuthenticationSession,
) -> Unit {
  let provider = @AuthenticationServices.ASWebAuthenticationPresentationContextProviding::implement(fn(
      decl,
    ) {
      @AuthenticationServices.ASWebAuthenticationPresentationContextProviding::on_presentation_anchor_for_web_authentication_session(
        decl,
        fn(_me, _sess) { ios_presentation_anchor_obj() },
      )
    },
  )
  session.set_presentation_context_provider(Some(provider))
  self.active_web_anchors.push(provider)
}

///|
fn ios_format_person_name(
  name_opt : @Foundation.NSPersonNameComponents?,
) -> String? {
  match name_opt {
    None => None
    Some(nc) => {
      let parts : Array[String] = []
      match nc.given_name() {
        Some(g) if g != "" => parts.push(g)
        _ => ()
      }
      match nc.family_name() {
        Some(f) if f != "" => parts.push(f)
        _ => ()
      }
      if parts.length() == 0 {
        None
      } else {
        Some(parts.join(" "))
      }
    }
  }
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn is_supported(self) {
  if self.headless {
    return self.fallback.is_supported()
  }
  @UIKit.is_uikit_available()
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn start_oauth_session(
  self,
  spec,
  on_result,
) {
  if self.headless {
    self.fallback.start_oauth_session(spec, on_result)
    return
  }
  if !@UIKit.is_uikit_available() {
    on_result(Err("ASWebAuthenticationSession requires UIKit runtime"))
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
      self.attach_web_presentation_anchor(session)
      self.active_sessions.push(session)
      if !session.start() {
        on_result(Err("failed to start ASWebAuthenticationSession"))
      }
    }
  }
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn sign_in_with_apple(
  self,
  req,
  on_result,
) {
  if self.headless {
    self.fallback.sign_in_with_apple(req, on_result)
    return
  }
  if !@UIKit.is_uikit_available() {
    on_result(Err("Sign in with Apple requires UIKit runtime"))
    return
  }
  if @AuthenticationServices.ASAuthorizationAppleIDProvider::static_class()
    is None {
    on_result(
      Err("AuthenticationServices ASAuthorizationAppleIDProvider unavailable"),
    )
    return
  }
  if !ios_has_signed_app_bundle() {
    on_result(
      Err(
        "Sign in with Apple requires a signed iOS .app bundle with com.apple.developer.applesignin entitlement",
      ),
    )
    return
  }
  let provider = @AuthenticationServices.ASAuthorizationAppleIDProvider::new()
  let apple_req = provider.create_request()
  let ns_scopes : Array[@Foundation.NSString] = []
  for sc in req.scopes {
    if sc == "email" {
      match @AuthenticationServices.as_authorization_scope_email() {
        Some(v) => ns_scopes.push(@Foundation.NSString::of(v))
        None => ()
      }
    } else if sc == "full_name" || sc == "fullName" || sc == "name" {
      match @AuthenticationServices.as_authorization_scope_full_name() {
        Some(v) => ns_scopes.push(@Foundation.NSString::of(v))
        None => ()
      }
    }
  }
  if ns_scopes.length() > 0 {
    apple_req
    .as_asauthorizationopenidrequest()
    .set_requested_scopes(Some(@Foundation.NSArrayOf::from_array(ns_scopes)))
  }
  match req.nonce {
    Some(n) if n != "" =>
      apple_req
      .as_asauthorizationopenidrequest()
      .set_nonce(Some(@Foundation.NSString::of(n)))
    _ => ()
  }
  let ctrl = @AuthenticationServices.ASAuthorizationController::alloc().init_with_authorization_requests(
    @Foundation.NSArrayOf::from_array([apple_req.as_asauthorizationrequest()]),
  )
  let delegate = @AuthenticationServices.ASAuthorizationControllerDelegate::implement(fn(
      decl,
    ) {
      let decl = @AuthenticationServices.ASAuthorizationControllerDelegate::on_did_complete_with_authorization(
        decl,
        fn(_me, _c, auth) {
          match
            @AuthenticationServices.ASAuthorizationAppleIDCredential::cast(
              auth.credential(),
            ) {
            None => on_result(Err("unexpected ASAuthorization credential type"))
            Some(cred) => {
              let id_tok = match cred.identity_token() {
                Some(d) => @utf8.decode_lossy(d.to_bytes()[:])
                None => ""
              }
              let auth_code = match cred.authorization_code() {
                Some(d) => @utf8.decode_lossy(d.to_bytes()[:])
                None => ""
              }
              on_result(
                Ok({
                  user_id: cred.user(),
                  email: cred.email(),
                  full_name: ios_format_person_name(cred.full_name()),
                  identity_token: id_tok,
                  authorization_code: auth_code,
                }),
              )
            }
          }
        },
      )
      @AuthenticationServices.ASAuthorizationControllerDelegate::on_did_complete_with_error(
        decl,
        fn(_me, _c, err) { on_result(Err(err.to_string())) },
      )
    },
  )
  let anchor = @AuthenticationServices.ASAuthorizationControllerPresentationContextProviding::implement(fn(
      decl,
    ) {
      @AuthenticationServices.ASAuthorizationControllerPresentationContextProviding::on_presentation_anchor_for_authorization_controller(
        decl,
        fn(_me, _c) { ios_presentation_anchor_obj() },
      )
    },
  )
  ctrl.set_delegate(Some(delegate))
  ctrl.set_presentation_context_provider(Some(anchor))
  self.active_auth_delegates.push(delegate)
  self.active_auth_anchors.push(anchor)
  self.active_auth_controllers.push(ctrl)
  ctrl.perform_requests()
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn apple_credential_state(
  self,
  user_id,
  on_result,
) {
  if self.headless {
    self.fallback.apple_credential_state(user_id, on_result)
    return
  }
  if !@UIKit.is_uikit_available() {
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
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn create_passkey(
  self,
  challenge,
  on_result,
) {
  if self.headless {
    self.fallback.create_passkey(challenge, on_result)
    return
  }
  on_result(
    Err(
      "WebAuthn passkey registration requires ASAuthorizationPlatformPublicKeyCredentialProvider and Associated Domains entitlement; not bound in native iOS driver",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  on_result,
) {
  if self.headless {
    self.fallback.authenticate_passkey(challenge, on_result)
    return
  }
  on_result(
    Err(
      "WebAuthn passkey authentication requires ASAuthorizationPlatformPublicKeyCredentialProvider and Associated Domains entitlement; not bound in native iOS driver",
    ),
  )
}

///|
fn ios_reverse_google_client_scheme(client_id : String) -> String {
  let parts : Array[String] = []
  for seg in client_id.split(".") {
    parts.push(seg.to_owned())
  }
  let rev : Array[String] = []
  for i = parts.length() - 1; i >= 0; i = i - 1 {
    rev.push(parts[i])
  }
  rev.join(".")
}

///|
fn ios_extract_query_param(url : String, key : String) -> String? {
  let query = match url.find("?") {
    Some(idx) => url[idx + 1:].to_owned()
    None => return None
  }
  let trimmed = match query.find("#") {
    Some(idx) => query[:idx].to_owned()
    None => query
  }
  let prefix = key + "="
  for pair in trimmed.split("&") {
    let s = pair.to_owned()
    if s.has_prefix(prefix) {
      return Some(s[prefix.length():].to_owned())
    }
  }
  None
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn sign_in_with_google(
  self,
  req,
  on_result,
) {
  if self.headless {
    self.fallback.sign_in_with_google(req, on_result)
    return
  }
  let client_id = match req.clients.ios_client_id {
    Some(id) if id != "" => id
    _ =>
      match req.clients.web_client_id {
        Some(id) if id != "" => id
        _ => {
          on_result(
            @caps_auth.GoogleAuthResult::Unavailable(
              "missing Google OAuth ios_client_id / web_client_id",
            ),
          )
          return
        }
      }
  }
  let scheme = ios_reverse_google_client_scheme(client_id)
  let redirect_uri = scheme + ":/oauth2redirect"
  let verifier = @Foundation.NSUUID::uuid().uuid_string() +
    @Foundation.NSUUID::uuid().uuid_string()
  let pkce = @caps_auth.PkcePair::from_verifier(verifier)
  let state = @Foundation.NSUUID::uuid().uuid_string()
  let auth_url = @caps_auth.build_google_oauth_url(
    client_id,
    redirect_uri,
    req.scopes,
    pkce,
    state,
    nonce=req.nonce,
    hosted_domain=req.hosted_domain,
  )
  match @Foundation.NSURL::url_with_string(auth_url) {
    None =>
      on_result(@caps_auth.GoogleAuthResult::Failed("invalid Google OAuth URL"))
    Some(url) => {
      let session = @AuthenticationServices.ASWebAuthenticationSession::new_with_url_callback_url_scheme(
        url,
        Some(@Foundation.NSString::of(scheme)),
        fn(cb_url, err) {
          match err {
            Some(e) =>
              on_result(@caps_auth.GoogleAuthResult::Failed(e.to_string()))
            None =>
              match cb_url.bind(fn(u) { u.absolute_string() }) {
                None => on_result(@caps_auth.GoogleAuthResult::Cancelled)
                Some(cb_str) =>
                  match ios_extract_query_param(cb_str, "code") {
                    Some(code) if code != "" =>
                      on_result(
                        @caps_auth.GoogleAuthResult::SignedIn({
                          user_id: "",
                          email: "",
                          display_name: None,
                          avatar_url: None,
                          id_token: "",
                          access_token: None,
                          server_auth_code: Some(code),
                        }),
                      )
                    _ =>
                      on_result(
                        @caps_auth.GoogleAuthResult::Failed(
                          "Google OAuth callback missing authorization code",
                        ),
                      )
                  }
              }
          }
        },
      )
      session.set_prefers_ephemeral_web_browser_session(false)
      self.attach_web_presentation_anchor(session)
      self.active_sessions.push(session)
      if !session.start() {
        on_result(
          @caps_auth.GoogleAuthResult::Failed(
            "failed to start ASWebAuthenticationSession for Google Sign-In",
          ),
        )
      }
    }
  }
}

///|
pub impl @caps_auth.AuthDriver for IosAuthDriver with fn sign_out_google(self) {
  if self.headless {
    return self.fallback.sign_out_google()
  }
  for session in self.active_sessions {
    session.cancel()
  }
  self.active_sessions.clear()
  Ok(())
}

// ============================================================================
// 2b. Share / Compose / In-App Browser (`UIKit` + `MessageUI` + `SafariServices`)
// ============================================================================

///|
