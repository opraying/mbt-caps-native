///|
/// Platform implementation of `opraying/caps/Process` (WindowsProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsProcessDriver {
  headless : Bool
  fallback : @caps_process.MemoryProcessDriver
}

///|
pub fn WindowsProcessDriver::new(
  headless~ : Bool = false,
) -> WindowsProcessDriver {
  { headless, fallback: @caps_process.MemoryProcessDriver::new(), }
}

///|
fn win_quote_cmd_arg(arg : String) -> String {
  if arg == "" {
    return "\"\""
  }
  let mut needs_quotes = false
  for c in arg {
    if c == ' ' || c == '\t' || c == '"' {
      needs_quotes = true
      break
    }
  }
  if !needs_quotes {
    return arg
  }
  let sb = StringBuilder()
  sb.write_char('"')
  let mut backslashes = 0
  for c in arg {
    if c == '\\' {
      backslashes += 1
    } else if c == '"' {
      for _ in 0..<(backslashes * 2 + 1) {
        sb.write_char('\\')
      }
      sb.write_char('"')
      backslashes = 0
    } else {
      for _ in 0..<backslashes {
        sb.write_char('\\')
      }
      sb.write_char(c)
      backslashes = 0
    }
  }
  for _ in 0..<(backslashes * 2) {
    sb.write_char('\\')
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn win_build_cmdline(spec : @caps_process.ProcessSpec) -> String {
  let parts : Array[String] = [win_quote_cmd_arg(spec.command)]
  for a in spec.args {
    parts.push(win_quote_cmd_arg(a))
  }
  parts.join(" ")
}

///|
#cfg(platform="windows")
fn win_process_run_native(
  spec : @caps_process.ProcessSpec,
) -> Result[@caps_process.ProcessOutput, String] {
  let cmdline = win_build_cmdline(spec)
  let (exit_code, out_bytes) = @Processthreadsapi.run_command_capture(cmdline) catch {
    err => return Err("CreateProcessW failed: \{err}")
  }
  let cap = spec.max_output_bytes.to_int()
  let truncated = cap > 0 && out_bytes.length() > cap
  let eff_out = if truncated { out_bytes[:cap].to_owned() } else { out_bytes }
  Ok({ exit_code, stdout: eff_out, stderr: b"", truncated, })
}

///|
#cfg(not(platform="windows"))
fn win_process_run_native(
  spec : @caps_process.ProcessSpec,
) -> Result[@caps_process.ProcessOutput, String] {
  ignore(win_build_cmdline(spec))
  Err("WindowsProcessDriver requires Windows host (or headless=true)")
}

///|
pub impl @caps_process.ProcessDriver for WindowsProcessDriver with fn is_supported(
  self,
) {
  self.headless || win_desktop_supported()
}

///|
pub impl @caps_process.ProcessDriver for WindowsProcessDriver with fn run(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::run(self.fallback, spec)
  }
  win_process_run_native(spec)
}

///|
pub impl @caps_process.ProcessDriver for WindowsProcessDriver with fn spawn(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::spawn(self.fallback, spec)
  }
  Err("Win32 streaming ProcessDriver::spawn is not yet bound; use run()")
}

///|
