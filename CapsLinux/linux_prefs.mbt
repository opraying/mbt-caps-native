///|
/// Pure GLib / LinuxRuntime INI preferences & machine identity helpers
/// (`LinuxAppPrefs`, INI parser, `device_identity_id`) in `opraying/caps-native/CapsLinux`.

///|
/// Persistent INI preferences store backed by `@GLib.AppPrefs` and `@GLib.KeyFile`.
pub struct LinuxAppPrefs {
  priv inner : @GLib.AppPrefs
}

///|
pub fn LinuxAppPrefs::open(app_id : String, dir? : String) -> LinuxAppPrefs {
  { inner: @GLib.AppPrefs::open(app_id, dir?), }
}

///|
pub fn LinuxAppPrefs::path(self : LinuxAppPrefs) -> String {
  self.inner.path()
}

///|
pub fn LinuxAppPrefs::get_string(
  self : LinuxAppPrefs,
  key : String,
  group? : String,
) -> String? {
  match group {
    Some(g) => self.inner.get_string(key, group=g)
    None => self.inner.get_string(key)
  }
}

///|
pub fn LinuxAppPrefs::set_string(
  self : LinuxAppPrefs,
  key : String,
  value : String,
  group? : String,
) -> Unit {
  match group {
    Some(g) => self.inner.set_string(key, value, group=g)
    None => self.inner.set_string(key, value)
  }
}

///|
pub fn LinuxAppPrefs::get_int(
  self : LinuxAppPrefs,
  key : String,
  group? : String,
) -> Int32? {
  match group {
    Some(g) => self.inner.get_int(key, group=g)
    None => self.inner.get_int(key)
  }
}

///|
pub fn LinuxAppPrefs::set_int(
  self : LinuxAppPrefs,
  key : String,
  value : Int32,
  group? : String,
) -> Unit {
  match group {
    Some(g) => self.inner.set_int(key, value, group=g)
    None => self.inner.set_int(key, value)
  }
}

///|
pub fn LinuxAppPrefs::get_bool(
  self : LinuxAppPrefs,
  key : String,
  group? : String,
) -> Bool? {
  match group {
    Some(g) => self.inner.get_bool(key, group=g)
    None => self.inner.get_bool(key)
  }
}

///|
pub fn LinuxAppPrefs::set_bool(
  self : LinuxAppPrefs,
  key : String,
  value : Bool,
  group? : String,
) -> Unit {
  match group {
    Some(g) => self.inner.set_bool(key, value, group=g)
    None => self.inner.set_bool(key, value)
  }
}

///|
pub fn LinuxAppPrefs::remove(
  self : LinuxAppPrefs,
  key : String,
  group? : String,
) -> Unit {
  match group {
    Some(g) => self.inner.remove(key, group=g)
    None => self.inner.remove(key)
  }
}

///|
pub fn LinuxAppPrefs::save(self : LinuxAppPrefs) -> Result[Unit, String] {
  try {
    self.inner.save()
    Ok(())
  } catch {
    err => Err(err.to_string())
  }
}

///|
/// Parse raw INI text into a `@GLib.KeyFile` for preference inspection.
pub fn parse_ini_keyfile(ini_text : String) -> Result[@GLib.KeyFile, String] {
  let kf = @GLib.KeyFile::new()
  try {
    ignore(kf.load_from_string(ini_text))
    Ok(kf)
  } catch {
    err => Err(err.to_string())
  }
}

///|
fn read_trimmed_file(path : String) -> String {
  match linux_fs_read_all(path) {
    Ok(bytes) => @utf8.decode_lossy(bytes[:]).trim().to_owned()
    Err(_) => ""
  }
}

///|
fn resolve_platform_uuid(
  hostname : String,
  sysname : String,
  machine : String,
) -> String {
  if @GLib.machine_id() is Some(id) {
    let trimmed = id.trim().to_owned()
    if trimmed != "" {
      return trimmed
    }
  }
  for path in ["/etc/machine-id", "/var/lib/dbus/machine-id"] {
    let id = read_trimmed_file(path)
    if id != "" {
      return id
    }
  }
  if sysname != "Linux" {
    let seed = "app-linux-test:\{hostname}:\{sysname}:\{machine}"
    return @GLib.compute_checksum_for_string(
      @GLib.ChecksumType::Sha256,
      seed,
      -1L,
    ).unwrap_or("")
  }
  ""
}

///|
fn resolve_model_identifier(sysname : String, machine : String) -> String {
  for
    path in [
      "/sys/class/dmi/id/product_name", "/sys/class/dmi/id/board_name", "/proc/device-tree/model",
    ] {
    let m = read_trimmed_file(path)
    if m != "" {
      return m
    }
  }
  if sysname != "" && machine != "" {
    "\{sysname} \{machine}"
  } else if sysname != "" {
    sysname
  } else {
    machine
  }
}

///|
/// Pure-GLib Linux identity tuple `(platform_uuid, model_identifier, hostname)`.
pub fn linux_identity_facts() -> Result[(String, String, String), String] {
  let raw_host = @GLib.get_host_name().trim().to_owned()
  let hostname = if raw_host == "" { "localhost" } else { raw_host }
  let (sysname, _release, machine) = @GLib.uname_info().unwrap_or(
    ("Linux", "", "unknown"),
  )
  let uuid = resolve_platform_uuid(hostname, sysname, machine)
  if uuid == "" {
    return Err("machine-id / platform uuid unavailable")
  }
  let model = resolve_model_identifier(sysname, machine)
  if model == "" {
    return Err("uname / DMI model unavailable")
  }
  Ok((uuid, model, hostname))
}

///|
/// Best-effort trimmed Linux device identifier (`machine-id` / fallback hash).
pub fn device_identity_id() -> String {
  let raw_host = @GLib.get_host_name().trim().to_owned()
  let hostname = if raw_host == "" { "localhost" } else { raw_host }
  let (sysname, _release, machine) = @GLib.uname_info().unwrap_or(
    ("Linux", "", "unknown"),
  )
  resolve_platform_uuid(hostname, sysname, machine)
}
