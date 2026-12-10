///|
/// Platform implementation of `opraying/caps/Diagnostics` (WatchOsDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WatchOsDiagnosticsDriver {
  exit_reports : Array[@caps_diagnostics.ProcessExitReport]
  hang_reports : Array[@caps_diagnostics.HangReport]
}

///|
pub fn WatchOsDiagnosticsDriver::new() -> WatchOsDiagnosticsDriver {
  { exit_reports: [], hang_reports: [], }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WatchOsDiagnosticsDriver with fn last_exit_report(
  self,
) {
  if self.exit_reports.is_empty() {
    None
  } else {
    Some(self.exit_reports[self.exit_reports.length() - 1])
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WatchOsDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  let n = if limit <= 0 { 0 } else { limit.min(self.exit_reports.length()) }
  let out : Array[@caps_diagnostics.ProcessExitReport] = []
  for i = 0; i < n; i = i + 1 {
    out.push(self.exit_reports[i])
  }
  out
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WatchOsDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  let n = if limit <= 0 { 0 } else { limit.min(self.hang_reports.length()) }
  let out : Array[@caps_diagnostics.HangReport] = []
  for i = 0; i < n; i = i + 1 {
    out.push(self.hang_reports[i])
  }
  out
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WatchOsDiagnosticsDriver with fn clear_reports(
  self,
) {
  self.exit_reports.clear()
  self.hang_reports.clear()
}

///|
