///|
/// Platform implementation of `opraying/caps/Auth` (TvOsAuthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsAuthDriver {
  priv mem : @caps_auth.MemoryAuthDriver?
  priv active_tasks : Array[@Foundation.NSURLSessionDataTask]
  priv mut cached_google_token : String?
}

///|
pub fn TvOsAuthDriver::new(headless~ : Bool = false) -> TvOsAuthDriver {
  let mem = if headless {
    Some(@caps_auth.MemoryAuthDriver::new())
  } else {
    None
  }
  { mem, active_tasks: [], cached_google_token: None, }
}

///|
pub fn TvOsAuthDriver::is_google_signed_in(self : TvOsAuthDriver) -> Bool {
  match self.mem {
    Some(m) => m.is_google_signed_in()
    None => self.cached_google_token is Some(_)
  }
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn is_supported(self) {
  match self.mem {
    Some(m) => @caps_auth.AuthDriver::is_supported(m)
    None =>
      @AuthenticationServices.ASAuthorizationAppleIDProvider::static_class()
      is Some(_)
  }
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn start_oauth_session(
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
  ignore(spec)
  on_result(
    Err("tvOS has no web browser; ASWebAuthenticationSession is unavailable"),
  )
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn sign_in_with_apple(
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
  if @AuthenticationServices.ASAuthorizationAppleIDProvider::static_class()
    is None {
    on_result(Err("AuthenticationServices framework unavailable"))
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
  if !is_uikit_available() {
    on_result(
      Err(
        "Sign in with Apple presentation requires an active tvOS UIKit window",
      ),
    )
    return
  }
  let reqs = @Foundation.NSArrayOf::from_array(
    [apple_req.as_asauthorizationrequest()][:],
  )
  let ctrl = @AuthenticationServices.ASAuthorizationController::alloc().init_with_authorization_requests(
    reqs,
  )
  ctrl.perform_requests()
  on_result(
    Err("Sign in with Apple request started via ASAuthorizationController"),
  )
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn apple_credential_state(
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
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn create_passkey(
  self,
  challenge,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::create_passkey(m, challenge, on_result)
      return
    }
    None => ()
  }
  ignore(challenge)
  on_result(
    Err("tvOS passkey creation requires iOS/iPadOS Continuity sign-in UI"),
  )
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::authenticate_passkey(m, challenge, on_result)
      return
    }
    None => ()
  }
  ignore(challenge)
  on_result(
    Err("tvOS passkey authentication requires iOS/iPadOS Continuity sign-in UI"),
  )
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn sign_in_with_google(
  self,
  req,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::sign_in_with_google(m, req, on_result)
      return
    }
    None => ()
  }
  ignore(req)
  on_result(
    @caps_auth.GoogleAuthResult::Unavailable(TVOS_NO_BROWSER_GOOGLE_MSG),
  )
}

///|
fn TvOsAuthDriver::poll_google_device_token(
  self : TvOsAuthDriver,
  client_id : String,
  device_code : String,
  on_result : (@caps_auth.GoogleAuthResult) -> Unit,
) -> Unit {
  let url = match @Foundation.NSURL::parse(TVOS_GOOGLE_TOKEN_ENDPOINT) {
    Some(u) => u
    None => {
      on_result(
        @caps_auth.GoogleAuthResult::Failed("invalid Google token endpoint URL"),
      )
      return
    }
  }
  let body = "client_id=" +
    tvos_form_encode_component(client_id) +
    "&device_code=" +
    tvos_form_encode_component(device_code) +
    "&grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code"
  let req = @Foundation.NSMutableURLRequest::request_with_url(url)
  req.set_http_method("POST")
  req.set_value(
    Some(@Foundation.NSString::of("application/x-www-form-urlencoded")),
    for_http_header_field="Content-Type",
  )
  req.set_http_body(Some(@Foundation.NSData::from_bytes(@utf8.encode(body))))
  let task = @apple_common.main_queue_url_session().data_task_with_request_completion_handler(
    req.as_nsurlrequest(),
    fn(data_opt, _resp_opt, err_opt) {
      match err_opt {
        Some(err) =>
          on_result(@caps_auth.GoogleAuthResult::Failed(err.to_string()))
        None => {
          let raw = match data_opt {
            Some(d) => @utf8.decode_lossy(d.to_bytes()[:])
            None => ""
          }
          let parsed : Result[Json, _] = Ok(@json.parse(raw)) catch {
            e => Err(e)
          }
          match parsed {
            Ok(Object(map)) =>
              match map.get("access_token") {
                Some(String(at)) if at != "" => {
                  self.cached_google_token = Some(at)
                  let id_token = match map.get("id_token") {
                    Some(String(s)) => s
                    _ => ""
                  }
                  on_result(
                    @caps_auth.GoogleAuthResult::SignedIn({
                      user_id: "",
                      email: "",
                      display_name: None,
                      avatar_url: None,
                      id_token,
                      access_token: Some(at),
                      server_auth_code: None,
                    }),
                  )
                }
                _ =>
                  match map.get("error") {
                    Some(String("access_denied")) =>
                      on_result(@caps_auth.GoogleAuthResult::Cancelled)
                    Some(String(code)) =>
                      on_result(
                        @caps_auth.GoogleAuthResult::Failed(
                          "Google Device-Code token poll: \{code}",
                        ),
                      )
                    _ =>
                      on_result(
                        @caps_auth.GoogleAuthResult::Failed(
                          "unexpected Google Device-Code token response",
                        ),
                      )
                  }
              }
            _ =>
              on_result(
                @caps_auth.GoogleAuthResult::Failed(
                  "invalid JSON from Google Device-Code token endpoint",
                ),
              )
          }
        }
      }
    },
  )
  self.active_tasks.push(task)
  task.as_nsurlsessiontask().resume_()
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn sign_in_google_device_code(
  self,
  req,
  on_prompt,
  on_result,
) {
  match self.mem {
    Some(m) => {
      @caps_auth.AuthDriver::sign_in_google_device_code(
        m, req, on_prompt, on_result,
      )
      return
    }
    None => ()
  }
  let client_id = match req.clients.desktop_client_id {
    Some(id) if id != "" => id
    _ =>
      match req.clients.ios_client_id {
        Some(id) if id != "" => id
        _ =>
          match req.clients.web_client_id {
            Some(id) if id != "" => id
            _ => {
              on_result(
                @caps_auth.GoogleAuthResult::Unavailable(
                  "missing Google TV OAuth client_id for Device-Code flow",
                ),
              )
              return
            }
          }
      }
  }
  let url = match @Foundation.NSURL::parse(TVOS_GOOGLE_DEVICE_CODE_ENDPOINT) {
    Some(u) => u
    None => {
      on_result(
        @caps_auth.GoogleAuthResult::Failed(
          "invalid Google Device-Code endpoint URL",
        ),
      )
      return
    }
  }
  let body = build_google_device_code_request_body(client_id, req.scopes)
  let http_req = @Foundation.NSMutableURLRequest::request_with_url(url)
  http_req.set_http_method("POST")
  http_req.set_value(
    Some(@Foundation.NSString::of("application/x-www-form-urlencoded")),
    for_http_header_field="Content-Type",
  )
  http_req.set_http_body(
    Some(@Foundation.NSData::from_bytes(@utf8.encode(body))),
  )
  let task = @apple_common.main_queue_url_session().data_task_with_request_completion_handler(
    http_req.as_nsurlrequest(),
    fn(data_opt, _resp_opt, err_opt) {
      match err_opt {
        Some(err) =>
          on_result(@caps_auth.GoogleAuthResult::Failed(err.to_string()))
        None => {
          let raw = match data_opt {
            Some(d) => @utf8.decode_lossy(d.to_bytes()[:])
            None => ""
          }
          match parse_google_device_code_prompt(raw) {
            Ok((device_code, prompt)) => {
              on_prompt(prompt)
              self.poll_google_device_token(client_id, device_code, on_result)
            }
            Err(msg) => on_result(@caps_auth.GoogleAuthResult::Failed(msg))
          }
        }
      }
    },
  )
  self.active_tasks.push(task)
  task.as_nsurlsessiontask().resume_()
}

///|
pub impl @caps_auth.AuthDriver for TvOsAuthDriver with fn sign_out_google(self) {
  match self.mem {
    Some(m) => @caps_auth.AuthDriver::sign_out_google(m)
    None => {
      self.cached_google_token = None
      Ok(())
    }
  }
}

// ============================================================================
// 3. TvOsIapDriver (`StoreKit`; manage_subscriptions & request_refund -> Unavailable)
// ============================================================================

///|
const TVOS_IAP_SHEET_UNAVAILABLE_MSG : String = "tvOS does not support StoreKit subscription management or refund sheets"

///|
#derive(Eq, Debug)
pub(all) enum TvOsStoreSheetResult {
  Presented
  Unavailable(String)
}

///|
