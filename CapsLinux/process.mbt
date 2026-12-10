///|
/// Platform implementation of `opraying/caps/Process` (LinuxProcessDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxProcessDriver {
  headless : Bool
  fallback : @caps_process.MemoryProcessDriver
}

///|
pub fn LinuxProcessDriver::new(headless~ : Bool = false) -> LinuxProcessDriver {
  { headless, fallback: @caps_process.MemoryProcessDriver::new(), }
}

///|
pub impl @caps_process.ProcessDriver for LinuxProcessDriver with fn is_supported(
  _self,
) {
  true
}

///|
pub impl @caps_process.ProcessDriver for LinuxProcessDriver with fn run(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::run(self.fallback, spec)
  }
  let argv : Array[String] = [spec.command]
  for a in spec.args {
    argv.push(a)
  }
  try {
    let sub = @Gio.Subprocess::newv(
      argv,
      flags=@Gio.SubprocessFlags::stdout_pipe() |
        @Gio.SubprocessFlags::stderr_pipe(),
    )
    ignore(sub.wait())
    let cap = spec.max_output_bytes.to_int()
    let ob = match sub.stdout_pipe() {
      Some(s) => s.read_bytes((cap + 1).to_uint64())
      None => b""
    }
    let eb = match sub.stderr_pipe() {
      Some(s) => s.read_bytes((cap + 1).to_uint64())
      None => b""
    }
    let truncated = ob.length() > cap || eb.length() > cap
    Ok({
      exit_code: sub.exit_status(),
      stdout: if ob.length() > cap {
        ob[:cap].to_owned()
      } else {
        ob
      },
      stderr: if eb.length() > cap {
        eb[:cap].to_owned()
      } else {
        eb
      },
      truncated,
    })
  } catch {
    err => Err("Gio.Subprocess failed: \{err}")
  }
}

///|
pub impl @caps_process.ProcessDriver for LinuxProcessDriver with fn spawn(
  self,
  spec,
) {
  if self.headless {
    return @caps_process.ProcessDriver::spawn(self.fallback, spec)
  }
  Err(
    "Linux streaming ProcessDriver::spawn is not bound; use run() or PtyDriver",
  )
}

///|
