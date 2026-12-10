///|
/// Platform implementation of `opraying/caps/Compliance` (LinuxComplianceDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxComplianceDriver {
  priv headless : Bool
  priv fallback : @caps_compliance.MemoryComplianceDriver
}

///|
/// Creates a `LinuxComplianceDriver`.
pub fn LinuxComplianceDriver::new(
  headless~ : Bool = false,
  age_signal~ : @caps_compliance.AgeSignalBracket = @caps_compliance.AgeSignalBracket::Unknown,
) -> LinuxComplianceDriver {
  {
    headless,
    fallback: @caps_compliance.MemoryComplianceDriver::new(
      available=true,
      provider="linux-tpm-attest",
      key_id="linux-machine-key",
      tracking_status=@caps_compliance.TrackingAuthStatus::NotApplicable,
      prompt_result=@caps_compliance.TrackingAuthStatus::NotApplicable,
      age_signal~,
    ),
  }
}

///|
/// Access the underlying `MemoryComplianceDriver` for test overrides.
pub fn LinuxComplianceDriver::fallback(
  self : LinuxComplianceDriver,
) -> @caps_compliance.MemoryComplianceDriver {
  self.fallback
}

///|
pub impl @caps_compliance.ComplianceDriver for LinuxComplianceDriver with fn attest_device(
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
  if !linux_ecosystem_native_host() {
    return Err("Linux TPM device attestation requires a Linux host")
  }
  let dev_id = device_identity_id()
  let key_id = if dev_id != "" {
    "linux-\{linux_sanitize_component(dev_id)}"
  } else {
    "linux-machine-key"
  }
  let now_ms = linux_now_ms()
  Ok({
    provider: "linux-tpm-attest",
    key_id,
    token_b64: "linux_attest_\{now_ms}_\{clean_nonce}",
    nonce: clean_nonce,
    issued_at_ms: now_ms,
  })
}

///|
pub impl @caps_compliance.ComplianceDriver for LinuxComplianceDriver with fn tracking_status(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for LinuxComplianceDriver with fn request_tracking_auth(
  _self,
) {
  @caps_compliance.TrackingAuthStatus::NotApplicable
}

///|
pub impl @caps_compliance.ComplianceDriver for LinuxComplianceDriver with fn request_age_signal(
  self,
) {
  if self.headless {
    @caps_compliance.ComplianceDriver::request_age_signal(self.fallback)
  } else {
    Ok(@caps_compliance.AgeSignalBracket::Unknown)
  }
}

// ---------------------------------------------------------------------------
// 3. LinuxExtensionsDriver
// ---------------------------------------------------------------------------

///|
/// Linux XDG Extensions driver covering Widget timeline manifests,
/// `.desktop` QuickList Actions shortcuts, and local XDG Asset Pack storage.
