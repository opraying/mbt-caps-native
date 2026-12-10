///|
/// Platform implementation of `opraying/caps/Auth` (AndroidAuthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidAuthDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_auth.MemoryAuthDriver
  priv mut pending_google_pkce : @caps_auth.PkcePair?
}

///|
pub fn AndroidAuthDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidAuthDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_auth.MemoryAuthDriver::new(supported=true),
    pending_google_pkce: None,
  }
}

///|
/// Last PKCE pair generated when initiating a Google Sign-In Custom Tabs flow.
pub fn AndroidAuthDriver::pending_google_pkce(
  self : AndroidAuthDriver,
) -> @caps_auth.PkcePair? {
  self.pending_google_pkce
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn is_supported(self) {
  if self.headless {
    return @caps_auth.AuthDriver::is_supported(self.mem)
  }
  if !@JniRuntime.is_android() {
    return false
  }
  resolve_android_context(self.context, self.activity) is Some(_)
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn start_oauth_session(
  self,
  spec,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::start_oauth_session(self.mem, spec, on_result)
    return
  }
  if !@JniRuntime.is_android() {
    on_result(Err("Android Custom Tabs OAuth session requires Android runtime"))
    return
  }
  match resolve_android_context(self.context, self.activity) {
    Some(ctx) => {
      let builder = @AndroidxBrowserCustomtabs.CustomTabsIntent_Builder::new()
      ignore(builder.set_show_title(true))
      if spec.ephemeral {
        ignore(builder.set_ephemeral_browsing_enabled(true))
      }
      let custom_tabs = builder.build()
      custom_tabs.open_url(ctx, spec.auth_url) catch {
        err => {
          on_result(Err("CustomTabs launch failed: \{err}"))
          return
        }
      }
      on_result(Ok("\{spec.callback_scheme}://callback?pending=customtabs"))
    }
    None =>
      on_result(
        Err("Android Custom Tabs OAuth session requires a live Android Context"),
      )
  }
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn sign_in_with_apple(
  self,
  req,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_in_with_apple(self.mem, req, on_result)
    return
  }
  // Sign in with Apple on Android is handled via OAuth web flow (Custom Tabs).
  on_result(
    Err(
      "Sign in with Apple native provider unavailable on Android; use OAuth web flow",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn apple_credential_state(
  self,
  user_id,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::apple_credential_state(self.mem, user_id, on_result)
    return
  }
  on_result(@caps_auth.AppleCredentialState::NotFound)
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn create_passkey(
  self,
  challenge,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::create_passkey(self.mem, challenge, on_result)
    return
  }
  ignore(@AndroidCredentials.GetCredentialRequest::from_jobject)
  on_result(
    Err(
      "Android Credential Manager create_passkey requires an Activity coroutine callback",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::authenticate_passkey(self.mem, challenge, on_result)
    return
  }
  ignore(@AndroidCredentials.GetCredentialRequest::from_jobject)
  on_result(
    Err(
      "Android Credential Manager authenticate_passkey requires an Activity coroutine callback",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn sign_in_with_google(
  self,
  req,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_in_with_google(self.mem, req, on_result)
    return
  }
  if !@JniRuntime.is_android() {
    on_result(
      @caps_auth.GoogleAuthResult::Unavailable(
        "Android Google Sign-In requires Android runtime",
      ),
    )
    return
  }
  let client_id = match
    (req.clients.android_client_id, req.clients.web_client_id) {
    (Some(c), _) if c != "" => c
    (_, Some(w)) if w != "" => w
    _ => {
      on_result(
        @caps_auth.GoogleAuthResult::Unavailable(
          "Google Sign-In requires android_client_id or web_client_id",
        ),
      )
      return
    }
  }
  let ctx = match resolve_android_context(self.context, self.activity) {
    Some(c) => c
    None => {
      on_result(
        @caps_auth.GoogleAuthResult::Unavailable(
          "Android Google Sign-In requires a live Android Context or Activity",
        ),
      )
      return
    }
  }
  ignore(@AndroidCredentials.GetCredentialRequest::from_jobject)
  let raw_u1 = match @JavaUtil.UUID::random_uuid() {
    Some(u) => u.to_string_().unwrap_or("app-google-pkce-v1")
    None => "app-google-pkce-v1"
  }
  let raw_u2 = match @JavaUtil.UUID::random_uuid() {
    Some(u) => u.to_string_().unwrap_or("app-google-pkce-v2")
    None => "app-google-pkce-v2"
  }
  let verifier = raw_u1.replace_all(old="-", new="") +
    raw_u2.replace_all(old="-", new="")
  let pkce = @caps_auth.PkcePair::from_verifier(verifier)
  self.pending_google_pkce = Some(pkce)
  let pkg = ctx.package_name()
  let redirect_uri = "\{pkg}:/oauth2redirect"
  let auth_url = @caps_auth.build_google_oauth_url(
    client_id,
    redirect_uri,
    req.scopes,
    pkce,
    raw_u1,
    nonce=req.nonce,
    hosted_domain=req.hosted_domain,
  )
  let builder = @AndroidxBrowserCustomtabs.CustomTabsIntent_Builder::new()
  ignore(builder.set_show_title(true))
  let custom_tabs = builder.build()
  custom_tabs.open_url(ctx, auth_url) catch {
    err => {
      on_result(
        @caps_auth.GoogleAuthResult::Failed(
          "Google Sign-In Custom Tabs launch failed: \{err}",
        ),
      )
      return
    }
  }
  on_result(
    @caps_auth.GoogleAuthResult::Unavailable(
      "Google Sign-In Custom Tabs flow launched; await redirect callback at \{redirect_uri}",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn sign_in_google_device_code(
  self,
  req,
  on_prompt,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_in_google_device_code(
      self.mem,
      req,
      on_prompt,
      on_result,
    )
    return
  }
  on_result(
    @caps_auth.GoogleAuthResult::Unavailable(
      "Google device-code flow requires an HTTP polling client; use sign_in_with_google on Android",
    ),
  )
}

///|
pub impl @caps_auth.AuthDriver for AndroidAuthDriver with fn sign_out_google(
  self,
) {
  if self.headless {
    return @caps_auth.AuthDriver::sign_out_google(self.mem)
  }
  self.pending_google_pkce = None
  if !@JniRuntime.is_android() {
    return Err("Android Google Sign-Out requires Android runtime")
  }
  match resolve_android_context(self.context, self.activity) {
    None => Err("Android Google Sign-Out requires a live Android Context")
    Some(ctx) => {
      let sp = ctx.get_shared_preferences(
        "caps_google_auth",
        @AndroidContent.Context_MODE_PRIVATE,
      )
      sp.edit().clear().apply()
      @JniRuntime.check_jni() catch {
        err =>
          return Err("Google Sign-Out SharedPreferences clear failed: \{err}")
      }
      Ok(())
    }
  }
}

// ============================================================================
// 3. AndroidBleDriver (`@AndroidBluetooth` + `@AndroidBluetoothLe`)
// ============================================================================

///|
