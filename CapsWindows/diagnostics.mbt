///|
/// Platform implementation of `opraying/caps/Diagnostics` (WindowsDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. WindowsDiagnosticsDriver
// ---------------------------------------------------------------------------

///|
/// Structured Windows diagnostics driver tracking process exit reports
/// (WER / crash telemetry) and main-thread hang reports, with optional JSON
/// persistence under `%LOCALAPPDATA%\<app_id>\diagnostics`.
pub struct WindowsDiagnosticsDriver {
  priv headless : Bool
  priv diagnostics_dir : String
  priv fallback : @caps_diagnostics.MemoryDiagnosticsDriver
}

///|
/// Creates a `WindowsDiagnosticsDriver`.
pub fn WindowsDiagnosticsDriver::new(
  headless~ : Bool = false,
  app_id~ : String = "app",
  diagnostics_dir~ : String? = None,
  exit_reports~ : Array[@caps_diagnostics.ProcessExitReport] = [],
  hang_reports~ : Array[@caps_diagnostics.HangReport] = [],
) -> WindowsDiagnosticsDriver {
  let dir = match diagnostics_dir {
    Some(d) if d.trim().to_owned() != "" => d
    _ => "\{win_local_app_data_dir(app_id)}\\diagnostics"
  }
  let drv : WindowsDiagnosticsDriver = {
    headless,
    diagnostics_dir: dir,
    fallback: @caps_diagnostics.MemoryDiagnosticsDriver::new(
      exit_reports~,
      hang_reports~,
    ),
  }
  if !headless && win_desktop_supported() {
    drv.hydrate_from_disk()
  }
  drv
}

///|
/// Returns the structured diagnostics directory path for this Windows driver.
pub fn WindowsDiagnosticsDriver::diagnostics_dir(
  self : WindowsDiagnosticsDriver,
) -> String {
  self.diagnostics_dir
}

///|
/// Returns the canonical Windows Error Reporting (WER) archive directory path.
pub fn WindowsDiagnosticsDriver::wer_report_dir(
  _self : WindowsDiagnosticsDriver,
) -> String {
  match @env.get_env_var("LOCALAPPDATA") {
    Some(d) if d != "" => "\{d}\\Microsoft\\Windows\\WER\\ReportArchive"
    _ => "C:\\ProgramData\\Microsoft\\Windows\\WER\\ReportArchive"
  }
}

///|
/// Access the underlying in-memory diagnostics store for simulation and tests.
pub fn WindowsDiagnosticsDriver::fallback(
  self : WindowsDiagnosticsDriver,
) -> @caps_diagnostics.MemoryDiagnosticsDriver {
  self.fallback
}

///|
fn WindowsDiagnosticsDriver::exits_file_path(
  self : WindowsDiagnosticsDriver,
) -> String {
  "\{self.diagnostics_dir}\\exit_reports.json"
}

///|
fn WindowsDiagnosticsDriver::hangs_file_path(
  self : WindowsDiagnosticsDriver,
) -> String {
  "\{self.diagnostics_dir}\\hang_reports.json"
}

///|
fn WindowsDiagnosticsDriver::hydrate_from_disk(
  self : WindowsDiagnosticsDriver,
) -> Unit {
  match win_fs_read_all(self.exits_file_path()) {
    Ok(bytes) => {
      let text = @utf8.decode_lossy(bytes[:])
      let parsed = @json.parse(text) catch { _ => Json::null() }
      match parsed {
        Array(items) =>
          for item in items {
            match @caps_diagnostics.ProcessExitReport::from_json(item) {
              Ok(rep) => self.fallback.record_exit_report(rep)
              Err(_) => ()
            }
          }
        _ => ()
      }
    }
    Err(_) => ()
  }
  match win_fs_read_all(self.hangs_file_path()) {
    Ok(bytes) => {
      let text = @utf8.decode_lossy(bytes[:])
      let parsed = @json.parse(text) catch { _ => Json::null() }
      match parsed {
        Array(items) =>
          for item in items {
            match @caps_diagnostics.HangReport::from_json(item) {
              Ok(rep) => self.fallback.record_hang_report(rep)
              Err(_) => ()
            }
          }
        _ => ()
      }
    }
    Err(_) => ()
  }
}

///|
fn WindowsDiagnosticsDriver::persist_to_disk(
  self : WindowsDiagnosticsDriver,
) -> Unit {
  if self.headless || !win_desktop_supported() {
    return
  }
  ignore(win_fs_ensure_dir(self.diagnostics_dir))
  let exits = @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(
    self.fallback,
    64,
  )
  let exit_json : Array[Json] = []
  for i = exits.length() - 1; i >= 0; i = i - 1 {
    exit_json.push(exits[i].to_json())
  }
  let exit_bytes = @utf8.encode(Json::array(exit_json).stringify())
  ignore(win_fs_write_all(self.exits_file_path(), exit_bytes))
  let hangs = @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(
    self.fallback,
    64,
  )
  let hang_json : Array[Json] = []
  for i = hangs.length() - 1; i >= 0; i = i - 1 {
    hang_json.push(hangs[i].to_json())
  }
  let hang_bytes = @utf8.encode(Json::array(hang_json).stringify())
  ignore(win_fs_write_all(self.hangs_file_path(), hang_bytes))
}

///|
/// Records a structured process exit report (and persists it on native Windows).
pub fn WindowsDiagnosticsDriver::record_exit_report(
  self : WindowsDiagnosticsDriver,
  report : @caps_diagnostics.ProcessExitReport,
) -> Unit {
  self.fallback.record_exit_report(report)
  self.persist_to_disk()
}

///|
/// Records a structured main-thread hang report (and persists it on native Windows).
pub fn WindowsDiagnosticsDriver::record_hang_report(
  self : WindowsDiagnosticsDriver,
  report : @caps_diagnostics.HangReport,
) -> Unit {
  self.fallback.record_hang_report(report)
  self.persist_to_disk()
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WindowsDiagnosticsDriver with fn last_exit_report(
  self,
) {
  @caps_diagnostics.DiagnosticsDriver::last_exit_report(self.fallback)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WindowsDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(self.fallback, limit)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WindowsDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(self.fallback, limit)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WindowsDiagnosticsDriver with fn clear_reports(
  self,
) {
  @caps_diagnostics.DiagnosticsDriver::clear_reports(self.fallback)
  if !self.headless && win_desktop_supported() {
    ignore(win_fs_remove(self.exits_file_path(), false))
    ignore(win_fs_remove(self.hangs_file_path(), false))
  }
}

// ---------------------------------------------------------------------------
// 2. WindowsComplianceDriver
// ---------------------------------------------------------------------------

///|
/// Windows compliance driver: reports `NotApplicable` for Apple ATT tracking
/// status, `Unknown` (or configured Family Safety bracket) for age signals, and
/// Win32 TPM / BCrypt-backed nonce-bound device attestation tokens.
