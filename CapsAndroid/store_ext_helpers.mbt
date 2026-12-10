///|
/// Android Wave-3B Store, Compliance, Diagnostics, Extensions & Recorder drivers
/// over `opraying/jni`, with deterministic host/headless fallbacks:
/// 1. Google Pay / Wallet Pay (`can_use_wallet_pay`, `present_wallet_pay`) on `AndroidBillingDriver`
/// 2. `AndroidDiagnosticsDriver` (`@AndroidApp.ActivityManager::get_historical_process_exit_reasons` + `ApplicationExitInfo`)
/// 3. `AndroidComplianceDriver` (Play Integrity hook / `NotApplicable` ATT status / age signal)
/// 4. `AndroidExtensionsDriver` (AppWidget shared JSON payload store, `ShortcutManager` dynamic shortcuts, Play Asset Delivery pack state & path-traversal-guarded file reads)
/// 5. `AndroidRecorderDriver` (crash-safe WAV header writer/repairer via `@caps_recorder.{build_wav_header, repair_wav_header}` + offscreen video export session state)

// ============================================================================
// Shared Android PackageManager / Google Play Services probe helper
// ============================================================================

///|
fn android_is_package_installed(
  ctx : @AndroidContent.Context,
  pkg_name : String,
) -> Bool {
  if !@JniRuntime.is_android() {
    return false
  }
  let pm = @AndroidContentPm.PackageManager::from_jobject(ctx.package_manager())
  let info = pm.get_package_info(pkg_name, 0) catch { _ => None }
  info is Some(_)
}

///|
fn android_has_play_services(ctx : @AndroidContent.Context) -> Bool {
  android_is_package_installed(ctx, "com.google.android.gms")
}

// ============================================================================
// 1. Google Pay / Wallet Pay on AndroidBillingDriver (`@caps_iap.IapDriver`)
// ============================================================================

///|
let android_wallet_pay_handler : Ref[
  ((@caps_iap.WalletPayRequest) -> @caps_iap.WalletPayResult)?,
] = { val: None, }

///|
/// Registers an optional Android Google Pay (`PaymentsClient`) sheet bridge
/// handler used by `AndroidBillingDriver::present_wallet_pay` when running on
/// Android with Google Play Services. Pass `None` to detach.
pub fn set_android_wallet_pay_handler(
  handler : ((@caps_iap.WalletPayRequest) -> @caps_iap.WalletPayResult)?,
) -> Unit {
  android_wallet_pay_handler.val = handler
}

///|
fn android_wallet_supports_network(net : @caps_iap.WalletNetwork) -> Bool {
  match net {
    Visa | MasterCard | Amex | Discover | Jcb | Custom(_) => true
    UnionPay => false
  }
}

///|
fn android_wallet_has_supported_network(
  networks : Array[@caps_iap.WalletNetwork],
) -> Bool {
  if networks.is_empty() {
    return true
  }
  for net in networks {
    if android_wallet_supports_network(net) {
      return true
    }
  }
  false
}

///|
/// Configures simulated enrolled wallet networks for headless testing.
pub fn AndroidBillingDriver::set_wallet_pay_networks(
  self : AndroidBillingDriver,
  networks : Array[@caps_iap.WalletNetwork],
) -> Unit {
  self.mem.set_wallet_pay_networks(networks)
}

///|
/// Queues an explicit one-shot `WalletPayResult` for headless testing.
pub fn AndroidBillingDriver::set_wallet_pay_next_result(
  self : AndroidBillingDriver,
  result : @caps_iap.WalletPayResult?,
) -> Unit {
  self.mem.set_wallet_pay_next_result(result)
}

///|
/// Returns the number of wallet pay requests recorded in headless mode.
pub fn AndroidBillingDriver::wallet_pay_request_count(
  self : AndroidBillingDriver,
) -> Int32 {
  self.mem.wallet_pay_request_count()
}

///|
/// Returns the last wallet pay request recorded in headless mode.
pub fn AndroidBillingDriver::last_wallet_pay_request(
  self : AndroidBillingDriver,
) -> @caps_iap.WalletPayRequest? {
  self.mem.last_wallet_pay_request()
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn can_use_wallet_pay(
  self,
  networks,
) {
  if self.headless {
    return @caps_iap.IapDriver::can_use_wallet_pay(self.mem, networks)
  }
  if !android_wallet_has_supported_network(networks) {
    return false
  }
  if !@JniRuntime.is_android() {
    return android_wallet_pay_handler.val is Some(_)
  }
  match self.effective_context() {
    None => false
    Some(ctx) =>
      android_has_play_services(ctx) &&
      self.activity is Some(_) &&
      android_wallet_pay_handler.val is Some(_)
  }
}

///|
pub impl @caps_iap.IapDriver for AndroidBillingDriver with fn present_wallet_pay(
  self,
  req,
) {
  if self.headless {
    return @caps_iap.IapDriver::present_wallet_pay(self.mem, req)
  }
  if req.merchant_id.trim().to_owned() == "" {
    return @caps_iap.WalletPayResult::Failed("merchant_id must not be empty")
  }
  if req.country_code.trim().to_owned() == "" ||
    req.currency_code.trim().to_owned() == "" {
    return @caps_iap.WalletPayResult::Failed(
      "country_code and currency_code must not be empty",
    )
  }
  if req.line_items.is_empty() {
    return @caps_iap.WalletPayResult::Failed("line_items must not be empty")
  }
  if !android_wallet_has_supported_network(req.supported_networks) {
    return @caps_iap.WalletPayResult::Unavailable(
      "no supported Google Pay card network requested",
    )
  }
  if !@JniRuntime.is_android() {
    match android_wallet_pay_handler.val {
      Some(handler) => return handler(req)
      None =>
        return @caps_iap.WalletPayResult::Unavailable(
          "Google Pay unavailable: no Android Play Services / merchant config attached",
        )
    }
  }
  match self.effective_context() {
    None =>
      @caps_iap.WalletPayResult::Unavailable(
        "Google Pay unavailable: no Android Context attached",
      )
    Some(ctx) => {
      if !android_has_play_services(ctx) {
        return @caps_iap.WalletPayResult::Unavailable(
          "Google Pay unavailable: Google Play Services (com.google.android.gms) not installed",
        )
      }
      if self.activity is None {
        return @caps_iap.WalletPayResult::Unavailable(
          "Google Pay unavailable: no Android Activity attached for payment sheet",
        )
      }
      match android_wallet_pay_handler.val {
        Some(handler) => handler(req)
        None =>
          @caps_iap.WalletPayResult::Unavailable(
            "Google Pay unavailable: no PaymentsClient / merchant gateway handler attached",
          )
      }
    }
  }
}

// ============================================================================
// 2. AndroidDiagnosticsDriver (`ActivityManager.getHistoricalProcessExitReasons`)
// ============================================================================

///|
/// Maps Android 11+ `ApplicationExitInfo.REASON_*` integer codes to portable
/// `@caps_diagnostics.ExitReasonKind`.
pub fn android_exit_reason_to_kind(
  reason : Int32,
) -> @caps_diagnostics.ExitReasonKind {
  if reason == @AndroidApp.ApplicationExitInfo_REASON_EXIT_SELF {
    @caps_diagnostics.ExitReasonKind::Normal
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_ANR {
    @caps_diagnostics.ExitReasonKind::Anr
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_LOW_MEMORY {
    @caps_diagnostics.ExitReasonKind::LowMemory
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_CRASH_NATIVE {
    @caps_diagnostics.ExitReasonKind::NativeCrash
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_CRASH {
    @caps_diagnostics.ExitReasonKind::JavaCrash
  } else if reason ==
    @AndroidApp.ApplicationExitInfo_REASON_EXCESSIVE_RESOURCE_USAGE {
    @caps_diagnostics.ExitReasonKind::ExcessiveResourceUsage
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_USER_REQUESTED ||
    reason == @AndroidApp.ApplicationExitInfo_REASON_USER_STOPPED {
    @caps_diagnostics.ExitReasonKind::UserRequested
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_PACKAGE_UPDATED ||
    reason == @AndroidApp.ApplicationExitInfo_REASON_PACKAGE_STATE_CHANGE {
    @caps_diagnostics.ExitReasonKind::SystemUpdate
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_FREEZER {
    @caps_diagnostics.ExitReasonKind::Watchdog
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_SIGNALED {
    @caps_diagnostics.ExitReasonKind::Other("signaled")
  } else if reason ==
    @AndroidApp.ApplicationExitInfo_REASON_INITIALIZATION_FAILURE {
    @caps_diagnostics.ExitReasonKind::Other("initialization_failure")
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_PERMISSION_CHANGE {
    @caps_diagnostics.ExitReasonKind::Other("permission_change")
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_DEPENDENCY_DIED {
    @caps_diagnostics.ExitReasonKind::Other("dependency_died")
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_OTHER {
    @caps_diagnostics.ExitReasonKind::Other("other")
  } else if reason == @AndroidApp.ApplicationExitInfo_REASON_UNKNOWN {
    @caps_diagnostics.ExitReasonKind::Other("unknown")
  } else {
    @caps_diagnostics.ExitReasonKind::Other("reason_\{reason}")
  }
}

///|
fn read_exit_trace_excerpt(info : @AndroidApp.ApplicationExitInfo) -> String? {
  if !@AndroidApp.ApplicationExitInfo::trace_input_stream_available() {
    return None
  }
  let stream_opt = info.trace_input_stream() catch { _ => None }
  match stream_opt {
    None => None
    Some(stream) => {
      defer (stream.close() catch { _ => () })
      let excerpt_bytes : Bytes? = if @JavaIo.InputStream::read_n_bytes_available() {
        let jbytes_opt = stream.read_n_bytes(4096) catch { _ => None }
        match jbytes_opt {
          Some(jb) => Some(jb.to_bytes())
          None => None
        }
      } else {
        match @JniRuntime.JByteArray::make(4096) {
          None => None
          Some(chunk) => {
            let n = stream.read_array_byte(chunk) catch { _ => -1 }
            if n > 0 {
              let full = chunk.to_bytes()
              let clamped = if n < full.length() { n } else { full.length() }
              Some(full[:clamped].to_owned())
            } else {
              None
            }
          }
        }
      }
      match excerpt_bytes {
        Some(raw) if raw.length() > 0 => Some(@utf8.decode_lossy(raw[:]))
        _ => None
      }
    }
  }
}
