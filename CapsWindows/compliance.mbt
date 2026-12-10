///|
/// Platform implementation of `opraying/caps/Compliance` (WindowsComplianceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsComplianceDriver {
  priv headless : Bool
  priv fallback : @caps_compliance.MemoryComplianceDriver
}

///|
/// Creates a `WindowsComplianceDriver`.
pub fn WindowsComplianceDriver::new(
  headless~ : Bool = false,
  age_signal~ : @caps_compliance.AgeSignalBracket = @caps_compliance.AgeSignalBracket::Unknown,
) -> WindowsComplianceDriver {
  {
    headless,
    fallback: @caps_compliance.MemoryComplianceDriver::new(
      available=true,
      provider="windows-tpm-attest",
      key_id="win32-cng-key",
      tracking_status=@caps_compliance.TrackingAuthStatus::NotApplicable,
      prompt_result=@caps_compliance.TrackingAuthStatus::NotApplicable,
      age_signal~,
    ),
  }
}

///|
/// Access the underlying `MemoryComplianceDriver` for test overrides.
pub fn WindowsComplianceDriver::fallback(
  self : WindowsComplianceDriver,
) -> @caps_compliance.MemoryComplianceDriver {
  self.fallback
}

///|
pub impl @caps_compliance.ComplianceDriver for WindowsComplianceDriver with fn attest_device(
  self,
  nonce,
) {
  let clean_nonce = nonce.trim().to_owned()
  if clean_nonce == "" {
    return Err("attestation nonce must not be empty")
  }
  if self.headless {
    return @caps_compliance.ComplianceDriver::attest_device(
      self.fallback,
      clean_nonce,
    )
  }
  if !win_desktop_supported() {
    return Err("Windows TPM device attestation requires Windows runtime")
  }
  let rand_hex = match (@Bcrypt.random_bytes(16) catch { _ => b"" }) {
    b if b.length() > 0 => win_bytes_to_hex(b)
    _ => "win32"
  }
  let host = @Sysinfoapi.computer_name() catch { _ => "windows-host" }
  Ok({
    provider: "windows-tpm-attest",
    key_id: "win32-cng-\{win_sanitize_path_component(host)}",
    token_b64: "win_attest_\{rand_hex}_\{clean_nonce}",
    nonce: clean_nonce,
    issued_at_ms: win_now_ms(),
  })
}

///|
pub impl @caps_compliance.ComplianceDriver for WindowsComplianceDriver with fn tracking_status(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for WindowsComplianceDriver with fn request_tracking_auth(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for WindowsComplianceDriver with fn request_age_signal(
  self,
) {
  if self.headless {
    @caps_compliance.ComplianceDriver::request_age_signal(self.fallback)
  } else {
    Ok(@caps_compliance.AgeSignalBracket::Unknown)
  }
}

// ---------------------------------------------------------------------------
// 3. WindowsExtensionsDriver
// ---------------------------------------------------------------------------

///|
/// Windows App/Widget/JumpList shortcuts and Store Asset Pack driver.
/// Maps Widget timelines to `%LOCALAPPDATA%\<app_id>\widgets\`, App Shortcuts
/// to a Windows Taskbar JumpList manifest (`jumplist\shortcuts.json`), and
/// asset packs to `%LOCALAPPDATA%\<app_id>\asset_packs\<pack_id>\`.
