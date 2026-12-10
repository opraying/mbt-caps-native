///|
/// visionOS core system, persistence, clipboard, power/lifecycle, media,
/// compliance, permissions, IAP, push, diagnostics, and analytics drivers.

///|
pub struct VisionOsCryptoDriver {
  priv _pad : Unit
}

///|
pub fn VisionOsCryptoDriver::new() -> VisionOsCryptoDriver {
  { _pad: (), }
}

///|
pub impl @caps_crypto.CryptoDriver for VisionOsCryptoDriver with fn fill_random(
  _self,
  len,
) {
  match @Security.sec_random_bytes(len) {
    Ok(b) => b
    Err(code) =>
      raise @caps_crypto.CryptoError::OperationError(
        "SecRandomCopyBytes failed with OSStatus \{code}",
      )
  }
}

///|
/// visionOS `UIPasteboard` clipboard driver (headless-gated Memory fallback).
pub struct VisionOsClipboardDriver {
  priv mem : @caps_clipboard.MemoryClipboardDriver?
}

///|
pub fn VisionOsClipboardDriver::new(
  headless~ : Bool = false,
) -> VisionOsClipboardDriver {
  {
    mem: if headless {
      Some(@caps_clipboard.MemoryClipboardDriver::new())
    } else {
      None
    },
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn has_text(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::has_text(m)
    None =>
      if is_uikit_available() {
        @UIKit.UIPasteboard::general_pasteboard().has_strings()
      } else {
        false
      }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn has_image(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::has_image(m)
    None => false
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn has_html(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::has_html(m)
    None => false
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn has_files(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::has_files(m)
    None => false
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn read_text(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::read_text(m)
    None =>
      if is_uikit_available() {
        @UIKit.UIPasteboard::general_pasteboard().string().unwrap_or("")
      } else {
        ""
      }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn write_text(
  self,
  s,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::write_text(m, s)
    None =>
      if is_uikit_available() {
        @UIKit.UIPasteboard::general_pasteboard().set_string(
          Some(@Foundation.NSString::of(s)),
        )
      }
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn read_html(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::read_html(m)
    None => None
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn write_item(
  self,
  text,
  html~,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::write_item(m, text, html~)
    None => @caps_clipboard.ClipboardDriver::write_text(self, text)
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn read_image_rgba(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::read_image_rgba(m)
    None => None
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn write_image_rgba(
  self,
  img,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::write_image_rgba(m, img)
    None => Err("visionOS RGBA clipboard image write is not yet bound")
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn read_files(
  self,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::read_files(m)
    None => []
  }
}

///|
pub impl @caps_clipboard.ClipboardDriver for VisionOsClipboardDriver with fn write_files(
  self,
  paths,
) {
  match self.mem {
    Some(m) => @caps_clipboard.ClipboardDriver::write_files(m, paths)
    None => ()
  }
}

///|
/// visionOS power/thermal state & foreground/background lifecycle driver.
pub struct VisionOsPowerDriver {
  priv mem : @caps_power.MemoryPowerDriver?
  priv current_network : @caps_power.NetworkStatus
  priv network_listeners : Array[(@caps_power.NetworkStatus) -> Unit]
  priv lifecycle_listeners : Array[(@caps_power.PowerLifecycleEvent) -> Unit]
}

///|
pub fn VisionOsPowerDriver::new(
  headless~ : Bool = false,
) -> VisionOsPowerDriver {
  {
    mem: if headless {
      Some(@caps_power.MemoryPowerDriver::new())
    } else {
      None
    },
    current_network: @caps_power.NetworkStatus::new(
      online=true,
      kind=@caps_power.NetworkKind::Wifi,
    ),
    network_listeners: [],
    lifecycle_listeners: [],
  }
}

///|
pub fn VisionOsPowerDriver::notify_lifecycle(
  self : VisionOsPowerDriver,
  ev : @caps_power.PowerLifecycleEvent,
) -> Unit {
  for cb in self.lifecycle_listeners {
    cb(ev)
  }
}

///|
/// Register `NSNotificationCenter` observers for visionOS scene/application
/// foreground (`Resume`) and background (`Suspend`) transitions.
pub fn observe_visionos_lifecycle(
  on_event : (@caps_power.PowerLifecycleEvent) -> Unit,
) -> Array[@Objc2Runtime.Subscription] {
  if !is_uikit_available() {
    return []
  }
  let nc = @Foundation.NSNotificationCenter::default_center()
  [
    nc.on_notification("UISceneWillEnterForegroundNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Resume)
    }),
    nc.on_notification("UIApplicationDidBecomeActiveNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Resume)
    }),
    nc.on_notification("UISceneDidEnterBackgroundNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Suspend)
    }),
    nc.on_notification("UIApplicationDidEnterBackgroundNotification", fn(_) {
      on_event(@caps_power.PowerLifecycleEvent::Suspend)
    }),
  ]
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn battery(self) {
  match self.mem {
    Some(m) => return @caps_power.PowerDriver::battery(m)
    None => ()
  }
  let low_power_mode = @Foundation.NSProcessInfo::process_info().is_low_power_mode_enabled()
  @caps_power.BatteryState::new(level=-1.0, charging=false, low_power_mode~)
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn thermal_state(
  self,
) {
  match self.mem {
    Some(m) => return @caps_power.PowerDriver::thermal_state(m)
    None => ()
  }
  let st = @Foundation.NSProcessInfo::process_info().thermal_state()
  if st == @Foundation.NSProcessInfoThermalState::critical() {
    @caps_power.ThermalState::Critical
  } else if st == @Foundation.NSProcessInfoThermalState::serious() {
    @caps_power.ThermalState::Serious
  } else if st == @Foundation.NSProcessInfoThermalState::fair() {
    @caps_power.ThermalState::Fair
  } else {
    @caps_power.ThermalState::Nominal
  }
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn set_keep_awake(
  self,
  kind,
  enabled,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::set_keep_awake(m, kind, enabled)
    None => false
  }
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::is_keep_awake(m, kind)
    None => false
  }
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn network_status(
  self,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::network_status(m)
    None => self.current_network
  }
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn on_network_change(
  self,
  cb,
) {
  self.network_listeners.push(cb)
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  self.lifecycle_listeners.push(cb)
}

///|
pub impl @caps_power.PowerDriver for VisionOsPowerDriver with fn idle_seconds(
  self,
) {
  match self.mem {
    Some(m) => @caps_power.PowerDriver::idle_seconds(m)
    None => 0.0
  }
}

///|
pub struct VisionOsPermissionDriver {
  priv mem : @caps_permissions.MemoryPermissionDriver?
}

///|
pub fn VisionOsPermissionDriver::new(
  headless~ : Bool = false,
) -> VisionOsPermissionDriver {
  {
    mem: if headless {
      Some(@caps_permissions.MemoryPermissionDriver::new())
    } else {
      None
    },
  }
}

///|
pub impl @caps_permissions.PermissionDriver for VisionOsPermissionDriver with fn check_status(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::check_status(m, kind)
    None => @caps_permissions.PermissionStatus::NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for VisionOsPermissionDriver with fn request_permission(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::request_permission(m, kind)
    None => @caps_permissions.PermissionStatus::NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for VisionOsPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::open_system_settings(m, kind)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for VisionOsPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::show_guide_panel(m, spec)
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for VisionOsPermissionDriver with fn hide_guide_panel(
  self,
) {
  match self.mem {
    Some(m) => @caps_permissions.PermissionDriver::hide_guide_panel(m)
    None => ()
  }
}

///|
pub struct VisionOsDiagnosticsDriver {
  priv mem : @caps_diagnostics.MemoryDiagnosticsDriver?
}

///|
pub fn VisionOsDiagnosticsDriver::new(
  headless~ : Bool = false,
) -> VisionOsDiagnosticsDriver {
  {
    mem: if headless {
      Some(@caps_diagnostics.MemoryDiagnosticsDriver::new())
    } else {
      None
    },
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for VisionOsDiagnosticsDriver with fn last_exit_report(
  self,
) {
  match self.mem {
    Some(m) => @caps_diagnostics.DiagnosticsDriver::last_exit_report(m)
    None => None
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for VisionOsDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  match self.mem {
    Some(m) =>
      @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(m, limit)
    None => []
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for VisionOsDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  match self.mem {
    Some(m) =>
      @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(m, limit)
    None => []
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for VisionOsDiagnosticsDriver with fn clear_reports(
  self,
) {
  match self.mem {
    Some(m) => @caps_diagnostics.DiagnosticsDriver::clear_reports(m)
    None => ()
  }
}

///|
pub struct VisionOsIapDriver {
  priv mem : @caps_iap.MemoryIapDriver?
}

///|
pub fn VisionOsIapDriver::new(headless~ : Bool = false) -> VisionOsIapDriver {
  { mem: if headless { Some(@caps_iap.MemoryIapDriver::new()) } else { None }, }
}

///|
pub impl @caps_iap.IapDriver for VisionOsIapDriver with fn is_available(self) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::is_available(m)
    None => false
  }
}

///|
pub impl @caps_iap.IapDriver for VisionOsIapDriver with fn query_products(
  self,
  ids,
  kind,
  cb,
) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::query_products(m, ids, kind, cb)
    None => cb(Err("visionOS StoreKit IAP requires signed visionOS runtime"))
  }
}

///|
pub impl @caps_iap.IapDriver for VisionOsIapDriver with fn launch_purchase(
  self,
  id,
  cb,
) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::launch_purchase(m, id, cb)
    None =>
      cb({
        product_id: id,
        purchase_token: "",
        order_id: None,
        acknowledged: false,
        state: @caps_iap.IapPurchaseState::Failed(
          "visionOS StoreKit IAP requires signed visionOS runtime",
        ),
      })
  }
}

///|
pub impl @caps_iap.IapDriver for VisionOsIapDriver with fn acknowledge_purchase(
  self,
  tx_id,
  cb,
) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::acknowledge_purchase(m, tx_id, cb)
    None => cb(Err("visionOS StoreKit IAP requires signed visionOS runtime"))
  }
}

///|
pub impl @caps_iap.IapDriver for VisionOsIapDriver with fn restore_purchases(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_iap.IapDriver::restore_purchases(m, cb)
    None => cb(Err("visionOS StoreKit IAP requires signed visionOS runtime"))
  }
}

///|
pub struct VisionOsPushDriver {
  priv mem : @caps_push.MemoryPushDriver?
}

///|
pub fn VisionOsPushDriver::new(headless~ : Bool = false) -> VisionOsPushDriver {
  {
    mem: if headless {
      Some(@caps_push.MemoryPushDriver::new())
    } else {
      None
    },
  }
}

///|
pub impl @caps_push.PushDriver for VisionOsPushDriver with fn is_supported(self) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::is_supported(m)
    None => false
  }
}

///|
pub impl @caps_push.PushDriver for VisionOsPushDriver with fn register_channel(
  self,
  ch,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::register_channel(m, ch)
    None => false
  }
}

///|
pub impl @caps_push.PushDriver for VisionOsPushDriver with fn request_token(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::request_token(m, cb)
    None => cb(Err("visionOS APNs push requires signed visionOS runtime"))
  }
}

///|
pub impl @caps_push.PushDriver for VisionOsPushDriver with fn on_message(
  self,
  cb,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::on_message(m, cb)
    None => ()
  }
}

///|
pub impl @caps_push.PushDriver for VisionOsPushDriver with fn deliver_local(
  self,
  msg,
) {
  match self.mem {
    Some(m) => @caps_push.PushDriver::deliver_local(m, msg)
    None => false
  }
}

///|
pub struct VisionOsComplianceDriver {
  priv mem : @caps_compliance.MemoryComplianceDriver?
}

///|
pub fn VisionOsComplianceDriver::new(
  headless~ : Bool = false,
) -> VisionOsComplianceDriver {
  {
    mem: if headless {
      Some(
        @caps_compliance.MemoryComplianceDriver::new(
          provider="apple-app-attest",
        ),
      )
    } else {
      None
    },
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for VisionOsComplianceDriver with fn attest_device(
  self,
  challenge,
) {
  match self.mem {
    Some(m) => @caps_compliance.ComplianceDriver::attest_device(m, challenge)
    None => Err("visionOS App Attest requires visionOS hardware runtime")
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for VisionOsComplianceDriver with fn tracking_status(
  self,
) {
  match self.mem {
    Some(m) => @caps_compliance.ComplianceDriver::tracking_status(m)
    None => @caps_compliance.TrackingAuthStatus::NotDetermined
  }
}

///|
pub impl @caps_compliance.ComplianceDriver for VisionOsComplianceDriver with fn request_tracking_auth(
  self,
) {
  match self.mem {
    Some(m) => @caps_compliance.ComplianceDriver::request_tracking_auth(m)
    None => @caps_compliance.TrackingAuthStatus::NotDetermined
  }
}

///|
pub struct VisionOsAnalyticsDriver {
  priv mem : @caps_analytics.MemoryAnalyticsDriver?
}

///|
pub fn VisionOsAnalyticsDriver::new(
  headless~ : Bool = false,
) -> VisionOsAnalyticsDriver {
  {
    mem: if headless {
      Some(@caps_analytics.MemoryAnalyticsDriver::new())
    } else {
      None
    },
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for VisionOsAnalyticsDriver with fn log_event(
  self,
  ev,
) {
  match self.mem {
    Some(m) => @caps_analytics.AnalyticsDriver::log_event(m, ev)
    None => @caps_analytics.validate_analytics_event(ev)
  }
}

///|
pub impl @caps_analytics.AnalyticsDriver for VisionOsAnalyticsDriver with fn is_enabled(
  self,
) {
  match self.mem {
    Some(m) => @caps_analytics.AnalyticsDriver::is_enabled(m)
    None => false
  }
}
