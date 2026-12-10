///|
/// Platform implementation of `opraying/caps/Diagnostics` (IosDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// iOS process-exit and hang diagnostics driver backed by Apple `MetricKit`
/// (`MXMetricManager` diagnostic payloads) plus a local crash/hang ring buffer.
pub struct IosDiagnosticsDriver {
  headless : Bool
  fallback : @caps_diagnostics.MemoryDiagnosticsDriver
  exit_reports : Array[@caps_diagnostics.ProcessExitReport]
  hang_reports : Array[@caps_diagnostics.HangReport]
  mut subscriber : @MetricKit.MXMetricManagerSubscriber?
  mut subscribed : Bool
}

///|
pub fn IosDiagnosticsDriver::new(
  headless~ : Bool = false,
) -> IosDiagnosticsDriver {
  {
    headless,
    fallback: @caps_diagnostics.MemoryDiagnosticsDriver::new(),
    exit_reports: [],
    hang_reports: [],
    subscriber: None,
    subscribed: false,
  }
}

///|
fn IosDiagnosticsDriver::is_native_active(self : IosDiagnosticsDriver) -> Bool {
  !self.headless && @UIKit.is_uikit_available()
}

///|
/// Appends a local process-exit report (for signal handlers or test seeding).
pub fn IosDiagnosticsDriver::record_exit_report(
  self : IosDiagnosticsDriver,
  report : @caps_diagnostics.ProcessExitReport,
) -> Unit {
  self.exit_reports.push(report)
  self.fallback.record_exit_report(report)
}

///|
/// Appends a local main-thread hang report.
pub fn IosDiagnosticsDriver::record_hang_report(
  self : IosDiagnosticsDriver,
  report : @caps_diagnostics.HangReport,
) -> Unit {
  self.hang_reports.push(report)
  self.fallback.record_hang_report(report)
}

///|
fn IosDiagnosticsDriver::ingest_diagnostic_payload(
  self : IosDiagnosticsDriver,
  payload : @MetricKit.MXDiagnosticPayload,
) -> Unit {
  let timestamp_ms = (payload.time_stamp_end().time_interval_since1970() *
  1000.0).to_int64()
  let process_name = @Foundation.NSProcessInfo::process_info().process_name()
  match payload.crash_diagnostics() {
    Some(crashes) =>
      for crash in crashes.to_array() {
        let description = crash
          .termination_reason()
          .unwrap_or("MetricKit crash diagnostic")
        let kind = ios_classify_mx_crash_kind(description)
        let stack_raw = ios_store_decode_utf8_lossy(
          crash.call_stack_tree().json_representation().to_bytes(),
        )
        let trace_excerpt = if stack_raw.length() > 0 {
          Some(ios_store_truncate_str(stack_raw, 2048))
        } else {
          None
        }
        self.exit_reports.push(
          @caps_diagnostics.ProcessExitReport::new(
            kind~,
            timestamp_ms~,
            process_name~,
            description~,
            trace_excerpt~,
          ),
        )
      }
    None => ()
  }
  match payload.hang_diagnostics() {
    Some(hangs) =>
      for hang in hangs.to_array() {
        let meas = hang.hang_duration()
        let sym = meas.unit().symbol()
        let duration_ms = if sym == "ms" {
          meas.double_value().to_int64()
        } else {
          (meas.double_value() * 1000.0).to_int64()
        }
        let stack_raw = ios_store_decode_utf8_lossy(
          hang.call_stack_tree().json_representation().to_bytes(),
        )
        self.hang_reports.push(
          @caps_diagnostics.HangReport::new(
            duration_ms~,
            thread_name="main",
            stack_summary=ios_store_truncate_str(stack_raw, 2048),
            timestamp_ms~,
          ),
        )
      }
    None => ()
  }
}

///|
fn IosDiagnosticsDriver::ensure_metrickit_wired(
  self : IosDiagnosticsDriver,
) -> Unit {
  if self.subscribed || !self.is_native_active() {
    return
  }
  self.subscribed = true
  if @MetricKit.MXMetricManager::static_class() is None {
    return
  }
  let mgr = @MetricKit.MXMetricManager::shared_manager()
  for payload in mgr.past_diagnostic_payloads().to_array() {
    self.ingest_diagnostic_payload(payload)
  }
  let decl = @Objc2Runtime.ClassDecl::new(
    ios_next_store_ext_class_name("CapsIosMXSubscriber"),
  ).conform("MXMetricManagerSubscriber")
  let decl = @MetricKit.MXMetricManagerSubscriber::on_did_receive_diagnostic_payloads(
    decl,
    fn(_self, arr) {
      for obj in arr.iter() {
        self.ingest_diagnostic_payload(
          @MetricKit.MXDiagnosticPayload::from_object(obj.as_object()),
        )
      }
    },
  )
  match decl.instance() {
    Some(obj) => {
      let sub = @MetricKit.MXMetricManagerSubscriber::from_object(obj)
      self.subscriber = Some(sub)
      mgr.add_subscriber(sub)
    }
    None => ()
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for IosDiagnosticsDriver with fn last_exit_report(
  self,
) {
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::last_exit_report(self.fallback)
  }
  if self.is_native_active() {
    self.ensure_metrickit_wired()
  }
  let n = self.exit_reports.length()
  if n == 0 {
    None
  } else {
    Some(self.exit_reports[n - 1])
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for IosDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(
      self.fallback,
      limit,
    )
  }
  if self.is_native_active() {
    self.ensure_metrickit_wired()
  }
  if limit <= 0 {
    return []
  }
  let n = self.exit_reports.length()
  let take = if limit < n { limit } else { n }
  let out : Array[@caps_diagnostics.ProcessExitReport] = Array(capacity=take)
  for i = 0; i < take; i = i + 1 {
    out.push(self.exit_reports[n - 1 - i])
  }
  out
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for IosDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(
      self.fallback,
      limit,
    )
  }
  if self.is_native_active() {
    self.ensure_metrickit_wired()
  }
  if limit <= 0 {
    return []
  }
  let n = self.hang_reports.length()
  let take = if limit < n { limit } else { n }
  let out : Array[@caps_diagnostics.HangReport] = Array(capacity=take)
  for i = 0; i < take; i = i + 1 {
    out.push(self.hang_reports[n - 1 - i])
  }
  out
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for IosDiagnosticsDriver with fn clear_reports(
  self,
) {
  self.exit_reports.clear()
  self.hang_reports.clear()
  @caps_diagnostics.DiagnosticsDriver::clear_reports(self.fallback)
}

// ============================================================================
// 2. Compliance (`DeviceCheck` App Attest + `AppTrackingTransparency` + Age)
// ============================================================================

///|
fn ios_att_status_to_cap(
  status : @AppTrackingTransparency.ATTrackingManagerAuthorizationStatus,
) -> @caps_compliance.TrackingAuthStatus {
  if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusNotDetermined {
    @caps_compliance.TrackingAuthStatus::NotDetermined
  } else if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusRestricted {
    @caps_compliance.TrackingAuthStatus::Restricted
  } else if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusDenied {
    @caps_compliance.TrackingAuthStatus::Denied
  } else if status.0 ==
    @AppTrackingTransparency.ATTrackingManagerAuthorizationStatusAuthorized {
    @caps_compliance.TrackingAuthStatus::Authorized
  } else {
    @caps_compliance.TrackingAuthStatus::NotApplicable
  }
}

///|
/// iOS Store Compliance driver backed by `DCAppAttestService` (`DeviceCheck`),
/// `ATTrackingManager` (`AppTrackingTransparency`), and age signal fallback.
