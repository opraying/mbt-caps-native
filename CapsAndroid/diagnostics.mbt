///|
/// Platform implementation of `opraying/caps/Diagnostics` (AndroidDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Android process-exit and hang diagnostics driver backed by Android 11+
/// `ActivityManager.getHistoricalProcessExitReasons` (`ApplicationExitInfo`),
/// with clean fallback to `MemoryDiagnosticsDriver` when running headless or
/// without an attached Android `Context`/`Activity`.
pub struct AndroidDiagnosticsDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_diagnostics.MemoryDiagnosticsDriver
  priv mut cleared_after_ms : Int64
  priv mut max_seen_ts_ms : Int64
}

///|
pub fn AndroidDiagnosticsDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidDiagnosticsDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_diagnostics.MemoryDiagnosticsDriver::new(),
    cleared_after_ms: -1L,
    max_seen_ts_ms: 0L,
  }
}

///|
/// Records a synthetic or runtime-observed process exit report in the fallback store.
pub fn AndroidDiagnosticsDriver::record_exit_report(
  self : AndroidDiagnosticsDriver,
  report : @caps_diagnostics.ProcessExitReport,
) -> Unit {
  self.mem.record_exit_report(report)
}

///|
/// Records a main-thread hang / UI watchdog report.
pub fn AndroidDiagnosticsDriver::record_hang_report(
  self : AndroidDiagnosticsDriver,
  report : @caps_diagnostics.HangReport,
) -> Unit {
  self.mem.record_hang_report(report)
}

///|
fn AndroidDiagnosticsDriver::query_system_exit_reports(
  self : AndroidDiagnosticsDriver,
  limit : Int32,
) -> Array[@caps_diagnostics.ProcessExitReport]? {
  if self.headless || !@JniRuntime.is_android() {
    return None
  }
  if !@AndroidApp.ActivityManager::get_historical_process_exit_reasons_available() {
    return None
  }
  let ctx = match resolve_android_context(self.context, self.activity) {
    Some(c) => c
    None => return None
  }
  let am_svc = match
    ctx.get_system_service(@AndroidContent.Context_ACTIVITY_SERVICE) {
    Some(s) => s
    None => return None
  }
  let am = @AndroidApp.ActivityManager::from_jobject(am_svc.as_jobject())
  let pkg = ctx.package_name()
  let max_num = if limit <= 0 { 0 } else { limit }
  let list = am.get_historical_process_exit_reasons(Some(pkg), 0, max_num) catch {
    _ => return None
  }
  let out : Array[@caps_diagnostics.ProcessExitReport] = []
  let n = list.size()
  for i = 0; i < n; i = i + 1 {
    if out.length() >= limit {
      break
    }
    match list.get(i) {
      None => ()
      Some(info) => {
        let ts = info.timestamp() catch { _ => 0L }
        if ts > self.max_seen_ts_ms {
          self.max_seen_ts_ms = ts
        }
        if self.cleared_after_ms >= 0L && ts <= self.cleared_after_ms {
          continue
        }
        let reason_code = info.reason() catch {
          _ => @AndroidApp.ApplicationExitInfo_REASON_UNKNOWN
        }
        let proc_name = info.process_name() catch { _ => pkg }
        let importance = info.importance() catch { _ => 0 }
        let pss_kb = info.pss() catch { _ => 0L }
        let rss_kb = info.rss() catch { _ => 0L }
        let description = match (info.description() catch { _ => None }) {
          Some(d) => d
          None => ""
        }
        let trace_excerpt = read_exit_trace_excerpt(info)
        out.push({
          kind: android_exit_reason_to_kind(reason_code),
          timestamp_ms: ts,
          process_name: proc_name,
          importance,
          pss_kb,
          rss_kb,
          description,
          trace_excerpt,
        })
      }
    }
  }
  Some(out)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for AndroidDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  if limit <= 0 {
    return []
  }
  if self.headless {
    return @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(
      self.mem,
      limit,
    )
  }
  match self.query_system_exit_reports(limit) {
    Some(sys_reports) => sys_reports
    None => []
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for AndroidDiagnosticsDriver with fn last_exit_report(
  self,
) {
  let recent = @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(self, 1)
  if recent.is_empty() {
    None
  } else {
    Some(recent[0])
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for AndroidDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  if self.headless {
    @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(self.mem, limit)
  } else {
    []
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for AndroidDiagnosticsDriver with fn clear_reports(
  self,
) {
  if self.headless {
    @caps_diagnostics.DiagnosticsDriver::clear_reports(self.mem)
    self.cleared_after_ms = self.max_seen_ts_ms
    return
  }
  if @JniRuntime.is_android() {
    let now = @JavaLang.System::current_time_millis()
    self.cleared_after_ms = if now > self.max_seen_ts_ms {
      now
    } else {
      self.max_seen_ts_ms
    }
  } else {
    self.cleared_after_ms = self.max_seen_ts_ms
  }
}

// ============================================================================
// 3. AndroidComplianceDriver (Play Integrity hook / ATT NotApplicable / Age Signal)
// ============================================================================

///|
/// Android Store Compliance driver providing:
/// - Play Integrity attestation hook (`set_integrity_provider`) + headless deterministic fallback
/// - `TrackingAuthStatus::NotApplicable` (ATT is iOS-only)
/// - Structured Age Signal bracket hook (`set_age_signal_provider`) + `Unknown` fallback
