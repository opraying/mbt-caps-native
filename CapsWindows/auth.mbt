///|
/// Platform implementation of `opraying/caps/Auth` (WindowsAuthDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsAuthDriver {
  priv headless : Bool
  priv fallback : @caps_auth.MemoryAuthDriver
  priv mut last_google_oauth_url : String?
}

///|
/// Create a new `WindowsAuthDriver`.
pub fn WindowsAuthDriver::new(headless~ : Bool = false) -> WindowsAuthDriver {
  {
    headless,
    fallback: @caps_auth.MemoryAuthDriver::new(),
    last_google_oauth_url: None,
  }
}

///|
/// Access the underlying `MemoryAuthDriver` for configuring OAuth/Passkey test fixtures.
pub fn WindowsAuthDriver::fallback(
  self : WindowsAuthDriver,
) -> @caps_auth.MemoryAuthDriver {
  self.fallback
}

///|
/// Most recent PKCE Google OAuth authorization URL built in non-headless mode.
pub fn WindowsAuthDriver::last_google_oauth_url(
  self : WindowsAuthDriver,
) -> String? {
  self.last_google_oauth_url
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn is_supported(self) {
  !self.headless && win_desktop_supported()
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn start_oauth_session(
  self,
  spec,
  cb,
) {
  if self.headless {
    @caps_auth.AuthDriver::start_oauth_session(self.fallback, spec, cb)
    return
  }
  if spec.auth_url == "" {
    cb(Err("auth_url must not be empty"))
    return
  }
  if !win_desktop_supported() {
    cb(Err("Windows OAuth browser launch requires a Windows desktop host"))
    return
  }
  let code = @Shellapi.shell_execute(
    spec.auth_url,
    @Winuser.SW_SHOWNORMAL,
    operation="open",
  )
  if code > 32UL {
    cb(
      Err(
        "OAuth browser launched via ShellExecuteW; await redirect on callback scheme \{spec.callback_scheme}",
      ),
    )
  } else {
    cb(Err("ShellExecuteW(oauth) failed with code \{code}"))
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn sign_in_with_apple(
  self,
  req,
  cb,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_in_with_apple(self.fallback, req, cb)
  } else {
    cb(Err("Sign in with Apple is not natively supported on Windows"))
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn apple_credential_state(
  self,
  user_id,
  cb,
) {
  if self.headless {
    @caps_auth.AuthDriver::apple_credential_state(self.fallback, user_id, cb)
  } else {
    cb(@caps_auth.AppleCredentialState::NotFound)
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn create_passkey(
  self,
  challenge,
  cb,
) {
  if self.headless {
    @caps_auth.AuthDriver::create_passkey(self.fallback, challenge, cb)
  } else {
    cb(Err("Windows WebAuthn passkey creation is not bound in current driver"))
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  cb,
) {
  if self.headless {
    @caps_auth.AuthDriver::authenticate_passkey(self.fallback, challenge, cb)
  } else {
    cb(
      Err(
        "Windows WebAuthn passkey authentication is not bound in current driver",
      ),
    )
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn sign_in_with_google(
  self,
  req,
  cb,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_in_with_google(self.fallback, req, cb)
    return
  }
  let client_id = match req.clients.desktop_client_id {
    Some(id) if id != "" => id
    _ =>
      match req.clients.web_client_id {
        Some(id) if id != "" => id
        _ => {
          cb(
            @caps_auth.GoogleAuthResult::Unavailable(
              "Google Sign-In requires desktop_client_id on Windows",
            ),
          )
          return
        }
      }
  }
  let crypto = WindowsCryptoDriver::new()
  let entropy = @caps_crypto.CryptoDriver::fill_random(crypto, 32) catch {
    _ => Bytes::makei(32, fn(i) { ((i * 41 + 17) & 0xFF).to_byte() })
  }
  let state_bytes = @caps_crypto.CryptoDriver::fill_random(crypto, 16) catch {
    _ => Bytes::makei(16, fn(i) { ((i * 61 + 5) & 0xFF).to_byte() })
  }
  let pkce = @caps_auth.PkcePair::from_entropy(entropy)
  let state = @caps_auth.base64url_encode(state_bytes)
  let url = @caps_auth.build_google_oauth_url(
    client_id,
    "http://127.0.0.1/callback",
    req.scopes,
    pkce,
    state,
    nonce=req.nonce,
    hosted_domain=req.hosted_domain,
  )
  self.last_google_oauth_url = Some(url)
  if !win_desktop_supported() {
    cb(
      @caps_auth.GoogleAuthResult::Unavailable(
        "Google PKCE OAuth URL built; Windows desktop host required to launch browser",
      ),
    )
    return
  }
  let code = @Shellapi.shell_execute(
    url,
    @Winuser.SW_SHOWNORMAL,
    operation="open",
  )
  if code > 32UL {
    cb(
      @caps_auth.GoogleAuthResult::Unavailable(
        "Google PKCE OAuth browser launched via ShellExecuteW; complete loopback redirect to exchange code",
      ),
    )
  } else {
    cb(
      @caps_auth.GoogleAuthResult::Failed(
        "ShellExecuteW(google_oauth) failed with code \{code}",
      ),
    )
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn sign_in_google_device_code(
  self,
  req,
  on_prompt,
  on_result,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_in_google_device_code(
      self.fallback,
      req,
      on_prompt,
      on_result,
    )
  } else {
    ignore(req)
    ignore(on_prompt)
    on_result(
      @caps_auth.GoogleAuthResult::Unavailable(
        "Google RFC 8628 device code flow requires HTTP transport on Windows",
      ),
    )
  }
}

///|
pub impl @caps_auth.AuthDriver for WindowsAuthDriver with fn sign_out_google(
  self,
) {
  if self.headless {
    @caps_auth.AuthDriver::sign_out_google(self.fallback)
  } else {
    Ok(())
  }
}

// ---------------------------------------------------------------------------
// 4. WindowsBleDriver
// ---------------------------------------------------------------------------

///|
/// Windows Bluetooth LE driver (WinRT GATT / `Bluetoothapis` bridge with
/// host-safe `MemoryBleDriver` fallback).
