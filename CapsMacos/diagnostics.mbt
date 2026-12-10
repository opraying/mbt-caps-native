///|
/// Platform implementation of `opraying/caps/Diagnostics` (MacosDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// macOS process-exit and hang diagnostics driver backed by Apple `MetricKit`
/// (`MXMetricManager` diagnostic payloads when available on macOS 12+) plus a
/// local crash/hang ring buffer.
pub struct MacosDiagnosticsDriver {
  headless : Bool
  fallback : @caps_diagnostics.MemoryDiagnosticsDriver
  exit_reports : Array[@caps_diagnostics.ProcessExitReport]
  hang_reports : Array[@caps_diagnostics.HangReport]
  mut subscriber : @MetricKit.MXMetricManagerSubscriber?
  mut subscribed : Bool
}

///|
pub fn MacosDiagnosticsDriver::new(
  headless~ : Bool = false,
) -> MacosDiagnosticsDriver {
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
/// Appends a local process-exit report (for signal handlers or test seeding).
pub fn MacosDiagnosticsDriver::record_exit_report(
  self : MacosDiagnosticsDriver,
  report : @caps_diagnostics.ProcessExitReport,
) -> Unit {
  self.exit_reports.push(report)
  self.fallback.record_exit_report(report)
}

///|
/// Appends a local main-thread hang report.
pub fn MacosDiagnosticsDriver::record_hang_report(
  self : MacosDiagnosticsDriver,
  report : @caps_diagnostics.HangReport,
) -> Unit {
  self.hang_reports.push(report)
  self.fallback.record_hang_report(report)
}

///|
fn MacosDiagnosticsDriver::ingest_diagnostic_payload(
  self : MacosDiagnosticsDriver,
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
        let kind = macos_classify_mx_crash_kind(description)
        let stack_raw = macos_store_decode_utf8_lossy(
          crash.call_stack_tree().json_representation().to_bytes(),
        )
        let trace_excerpt = if stack_raw.length() > 0 {
          Some(macos_store_truncate_str(stack_raw, 2048))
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
        let stack_raw = macos_store_decode_utf8_lossy(
          hang.call_stack_tree().json_representation().to_bytes(),
        )
        self.hang_reports.push(
          @caps_diagnostics.HangReport::new(
            duration_ms~,
            thread_name="main",
            stack_summary=macos_store_truncate_str(stack_raw, 2048),
            timestamp_ms~,
          ),
        )
      }
    None => ()
  }
}

///|
fn MacosDiagnosticsDriver::ensure_metrickit_wired(
  self : MacosDiagnosticsDriver,
) -> Unit {
  if self.subscribed || self.headless {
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
    macos_next_store_ext_class_name("CapsMacosMXSubscriber"),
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
pub impl @caps_diagnostics.DiagnosticsDriver for MacosDiagnosticsDriver with fn last_exit_report(
  self,
) {
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::last_exit_report(self.fallback)
  }
  self.ensure_metrickit_wired()
  let n = self.exit_reports.length()
  if n == 0 {
    None
  } else {
    Some(self.exit_reports[n - 1])
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for MacosDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(
      self.fallback,
      limit,
    )
  }
  self.ensure_metrickit_wired()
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
pub impl @caps_diagnostics.DiagnosticsDriver for MacosDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(
      self.fallback,
      limit,
    )
  }
  self.ensure_metrickit_wired()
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
pub impl @caps_diagnostics.DiagnosticsDriver for MacosDiagnosticsDriver with fn clear_reports(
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
fn macos_att_status_to_cap(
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
/// macOS Store Compliance driver backed by `DCAppAttestService` (`DeviceCheck`),
/// `ATTrackingManager` (`AppTrackingTransparency`), and age signal fallback.
