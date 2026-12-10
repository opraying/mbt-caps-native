///|
/// Platform implementation of `opraying/caps/Diagnostics` (TvOsDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct TvOsDiagnosticsDriver {
  priv mem : @caps_diagnostics.MemoryDiagnosticsDriver?
}

///|
pub fn TvOsDiagnosticsDriver::new(
  headless~ : Bool = false,
) -> TvOsDiagnosticsDriver {
  let mem = if headless {
    Some(@caps_diagnostics.MemoryDiagnosticsDriver::new())
  } else {
    None
  }
  { mem, }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for TvOsDiagnosticsDriver with fn last_exit_report(
  self,
) {
  match self.mem {
    Some(m) => @caps_diagnostics.DiagnosticsDriver::last_exit_report(m)
    None => None
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for TvOsDiagnosticsDriver with fn recent_exit_reports(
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
pub impl @caps_diagnostics.DiagnosticsDriver for TvOsDiagnosticsDriver with fn recent_hang_reports(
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
pub impl @caps_diagnostics.DiagnosticsDriver for TvOsDiagnosticsDriver with fn clear_reports(
  self,
) {
  match self.mem {
    Some(m) => @caps_diagnostics.DiagnosticsDriver::clear_reports(m)
    None => ()
  }
}

// ============================================================================
// 14. Explicit Honest Unsupported Drivers for All tvOS-Absent Capabilities
// ============================================================================

///|
