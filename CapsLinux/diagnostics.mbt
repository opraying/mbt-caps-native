///|
/// Platform implementation of `opraying/caps/Diagnostics` (LinuxDiagnosticsDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

// ---------------------------------------------------------------------------
// 1. LinuxDiagnosticsDriver
// ---------------------------------------------------------------------------

///|
/// Structured Linux diagnostics driver tracking process exit reports (signals,
/// OOM, crash telemetry) and main-thread hang reports with XDG JSON persistence.
pub struct LinuxDiagnosticsDriver {
  priv headless : Bool
  priv diagnostics_dir : String
  priv fallback : @caps_diagnostics.MemoryDiagnosticsDriver
}

///|
/// Creates a `LinuxDiagnosticsDriver`.
pub fn LinuxDiagnosticsDriver::new(
  headless~ : Bool = false,
  app_id~ : String = "app",
  diagnostics_dir~ : String? = None,
  exit_reports~ : Array[@caps_diagnostics.ProcessExitReport] = [],
  hang_reports~ : Array[@caps_diagnostics.HangReport] = [],
) -> LinuxDiagnosticsDriver {
  let dir = match diagnostics_dir {
    Some(d) if d.trim().to_owned() != "" => d
    _ => "\{linux_xdg_state_dir(app_id)}/diagnostics"
  }
  let drv : LinuxDiagnosticsDriver = {
    headless,
    diagnostics_dir: dir,
    fallback: @caps_diagnostics.MemoryDiagnosticsDriver::new(
      exit_reports~,
      hang_reports~,
    ),
  }
  if !headless && linux_ecosystem_native_host() {
    drv.hydrate_from_disk()
  }
  drv
}

///|
/// Returns the structured diagnostics directory path for this Linux driver.
pub fn LinuxDiagnosticsDriver::diagnostics_dir(
  self : LinuxDiagnosticsDriver,
) -> String {
  self.diagnostics_dir
}

///|
/// Returns the standard systemd-coredump archive directory on Linux.
pub fn LinuxDiagnosticsDriver::coredump_dir(
  _self : LinuxDiagnosticsDriver,
) -> String {
  "/var/lib/systemd/coredump"
}

///|
/// Access the underlying in-memory diagnostics store for simulation and tests.
pub fn LinuxDiagnosticsDriver::fallback(
  self : LinuxDiagnosticsDriver,
) -> @caps_diagnostics.MemoryDiagnosticsDriver {
  self.fallback
}

///|
fn LinuxDiagnosticsDriver::exits_file_path(
  self : LinuxDiagnosticsDriver,
) -> String {
  "\{self.diagnostics_dir}/exit_reports.json"
}

///|
fn LinuxDiagnosticsDriver::hangs_file_path(
  self : LinuxDiagnosticsDriver,
) -> String {
  "\{self.diagnostics_dir}/hang_reports.json"
}

///|
fn LinuxDiagnosticsDriver::hydrate_from_disk(
  self : LinuxDiagnosticsDriver,
) -> Unit {
  match linux_fs_read_all(self.exits_file_path()) {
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
  match linux_fs_read_all(self.hangs_file_path()) {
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
fn LinuxDiagnosticsDriver::persist_to_disk(
  self : LinuxDiagnosticsDriver,
) -> Unit {
  if self.headless || !linux_ecosystem_native_host() {
    return
  }
  ignore(linux_fs_ensure_dir(self.diagnostics_dir))
  let exits = @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(
    self.fallback,
    64,
  )
  let exit_json : Array[Json] = []
  for i = exits.length() - 1; i >= 0; i = i - 1 {
    exit_json.push(exits[i].to_json())
  }
  ignore(
    linux_fs_write_all(
      self.exits_file_path(),
      @utf8.encode(Json::array(exit_json).stringify()),
    ),
  )
  let hangs = @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(
    self.fallback,
    64,
  )
  let hang_json : Array[Json] = []
  for i = hangs.length() - 1; i >= 0; i = i - 1 {
    hang_json.push(hangs[i].to_json())
  }
  ignore(
    linux_fs_write_all(
      self.hangs_file_path(),
      @utf8.encode(Json::array(hang_json).stringify()),
    ),
  )
}

///|
/// Records a structured process exit report (and persists it on native Linux).
pub fn LinuxDiagnosticsDriver::record_exit_report(
  self : LinuxDiagnosticsDriver,
  report : @caps_diagnostics.ProcessExitReport,
) -> Unit {
  self.fallback.record_exit_report(report)
  self.persist_to_disk()
}

///|
/// Records a structured main-thread hang report (and persists it on native Linux).
pub fn LinuxDiagnosticsDriver::record_hang_report(
  self : LinuxDiagnosticsDriver,
  report : @caps_diagnostics.HangReport,
) -> Unit {
  self.fallback.record_hang_report(report)
  self.persist_to_disk()
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for LinuxDiagnosticsDriver with fn last_exit_report(
  self,
) {
  @caps_diagnostics.DiagnosticsDriver::last_exit_report(self.fallback)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for LinuxDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  @caps_diagnostics.DiagnosticsDriver::recent_exit_reports(self.fallback, limit)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for LinuxDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  @caps_diagnostics.DiagnosticsDriver::recent_hang_reports(self.fallback, limit)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for LinuxDiagnosticsDriver with fn clear_reports(
  self,
) {
  @caps_diagnostics.DiagnosticsDriver::clear_reports(self.fallback)
  if !self.headless && linux_ecosystem_native_host() {
    ignore(linux_fs_remove(self.exits_file_path()))
    ignore(linux_fs_remove(self.hangs_file_path()))
  }
}

// ---------------------------------------------------------------------------
// 2. LinuxComplianceDriver
// ---------------------------------------------------------------------------

///|
/// Linux compliance driver: reports `NotApplicable` for Apple ATT tracking
/// status, `Unknown` (or configured override) for age signals, and machine-id /
/// TPM-scoped nonce-bound device attestation tokens.
