///|
/// Platform implementation of `opraying/caps/Process` (MacosProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosProcessDriver {
  headless : Bool
  fallback : @caps_process.MemoryProcessDriver
}

///|
pub fn MacosProcessDriver::new(headless~ : Bool = false) -> MacosProcessDriver {
  { headless, fallback: @caps_process.MemoryProcessDriver::new(), }
}

///|
pub impl @caps_process.ProcessDriver for MacosProcessDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_process.ProcessDriver for MacosProcessDriver with fn run(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::run(self.fallback, spec)
  }
  let task = @Foundation.NSTask::new()
  task.set_executable_url(
    Some(@Foundation.NSURL::file_url_with_path(spec.command)),
  )
  if spec.args.length() > 0 {
    let ns_args : Array[@Foundation.NSString] = spec.args.map(
      @Foundation.NSString::of,
    )
    task.set_arguments(Some(@Foundation.NSArrayOf::from_array(ns_args)))
  }
  match spec.cwd {
    Some(cwd) if cwd != "" =>
      task.set_current_directory_url(
        Some(@Foundation.NSURL::file_url_with_path(cwd)),
      )
    _ => ()
  }
  let out_pipe = @Foundation.NSPipe::pipe()
  let err_pipe = @Foundation.NSPipe::pipe()
  task.set_standard_output(Some(out_pipe.as_nsobject()))
  task.set_standard_error(Some(err_pipe.as_nsobject()))
  task.launch_and_return_error() catch {
    err => return Err("NSTask launch failed: \{err}")
  }
  task.wait_until_exit()
  let out_bytes = out_pipe
    .file_handle_for_reading()
    .read_data_to_end_of_file()
    .to_bytes()
  let err_bytes = err_pipe
    .file_handle_for_reading()
    .read_data_to_end_of_file()
    .to_bytes()
  let cap = spec.max_output_bytes.to_int()
  let truncated = out_bytes.length() > cap || err_bytes.length() > cap
  let eff_out = if out_bytes.length() > cap {
    out_bytes[:cap].to_owned()
  } else {
    out_bytes
  }
  let eff_err = if err_bytes.length() > cap {
    err_bytes[:cap].to_owned()
  } else {
    err_bytes
  }
  Ok({
    exit_code: task.termination_status(),
    stdout: eff_out,
    stderr: eff_err,
    truncated,
  })
}

///|
pub impl @caps_process.ProcessDriver for MacosProcessDriver with fn spawn(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::spawn(self.fallback, spec)
  }
  Err(
    "macOS streaming ProcessDriver::spawn is not bound; use run() or PtyDriver",
  )
}

///|
/// macOS network proxy resolver reading standard environment & macOS env overrides.
