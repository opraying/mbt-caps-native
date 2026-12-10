///|
/// Platform implementation of `opraying/caps/Recorder` (LinuxRecorderDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxRecorderDriver {
  priv headless : Bool
  priv fallback : @caps_recorder.MemoryRecorderDriver
  priv active_wav_path : Ref[String?]
}

///|
/// Creates a `LinuxRecorderDriver`.
pub fn LinuxRecorderDriver::new(
  headless~ : Bool = false,
) -> LinuxRecorderDriver {
  {
    headless,
    fallback: @caps_recorder.MemoryRecorderDriver::new(
      available=true,
      clock_ms=linux_now_ms(),
    ),
    active_wav_path: Ref(None),
  }
}

///|
/// Streams raw PCM bytes into the active crash-safe WAV recording and flushes
/// to disk on native non-headless Linux hosts.
pub fn LinuxRecorderDriver::append_audio_pcm(
  self : LinuxRecorderDriver,
  pcm_bytes : Bytes,
) -> Bool {
  let ok = self.fallback.append_audio_pcm(pcm_bytes)
  if ok && !self.headless && linux_ecosystem_native_host() {
    match (self.active_wav_path.val, self.fallback.in_flight_wav_bytes()) {
      (Some(path), Some(raw)) => ignore(linux_fs_write_all(path, raw))
      _ => ()
    }
  }
  ok
}

///|
/// Returns the un-repaired in-flight WAV buffer of an active recording.
pub fn LinuxRecorderDriver::in_flight_wav_bytes(
  self : LinuxRecorderDriver,
) -> Bytes? {
  self.fallback.in_flight_wav_bytes()
}

///|
/// Returns the finalized, header-repaired WAV bytes recorded for `output_path`.
pub fn LinuxRecorderDriver::recorded_wav_bytes(
  self : LinuxRecorderDriver,
  output_path : String,
) -> Bytes? {
  self.fallback.recorded_wav_bytes(output_path)
}

///|
/// Repairs a crash-interrupted RIFF/WAVE file on disk by patching its RIFF and
/// `data` chunk lengths from the actual file length, returning the repaired PCM
/// payload byte count.
pub fn LinuxRecorderDriver::repair_wav_file(
  self : LinuxRecorderDriver,
  path : String,
) -> Result[Int64, String] {
  if path.trim().to_owned() == "" {
    return Err("wav path must not be empty")
  }
  if self.headless || !linux_ecosystem_native_host() {
    match self.fallback.recorded_wav_bytes(path) {
      Some(raw) => {
        let repaired = @caps_recorder.repair_wav_header(raw)
        let data_len = if repaired.length() >= 44 {
          (repaired.length() - 44).to_int64()
        } else {
          0L
        }
        return Ok(data_len)
      }
      None => return Err("wav file not found: \{path}")
    }
  }
  match linux_fs_read_all(path) {
    Err(e) => Err("failed to read wav file '\{path}': \{e}")
    Ok(raw) => {
      if raw.length() < 44 {
        return Err("wav file shorter than 44-byte RIFF header")
      }
      let repaired = @caps_recorder.repair_wav_header(raw)
      match linux_fs_write_all(path, repaired) {
        Err(e) => Err("failed to write repaired wav file '\{path}': \{e}")
        Ok(_) => Ok((repaired.length() - 44).to_int64())
      }
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn start_audio_recording(
  self,
  spec,
) {
  if self.headless {
    self.fallback.set_clock_ms(linux_now_ms())
    let res = @caps_recorder.RecorderDriver::start_audio_recording(
      self.fallback,
      spec,
    )
    if res is Ok(_) {
      self.active_wav_path.val = Some(spec.output_path)
    }
    return res
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux audio recording requires a Linux host")
  }
  self.fallback.set_clock_ms(linux_now_ms())
  match
    @caps_recorder.RecorderDriver::start_audio_recording(self.fallback, spec) {
    Err(e) => Err(e)
    Ok(_) => {
      self.active_wav_path.val = Some(spec.output_path)
      let placeholder = @caps_recorder.build_wav_header(spec.wav_spec, 0)
      match linux_fs_write_all(spec.output_path, placeholder) {
        Err(e) => {
          ignore(
            @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback),
          )
          self.active_wav_path.val = None
          return Err("failed to initialize wav file: \{e}")
        }
        Ok(_) => Ok(())
      }
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn stop_audio_recording(
  self,
) {
  if self.headless {
    self.active_wav_path.val = None
    return @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback)
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux audio recording requires a Linux host")
  }
  let out_path = self.active_wav_path.val
  self.active_wav_path.val = None
  match @caps_recorder.RecorderDriver::stop_audio_recording(self.fallback) {
    Err(e) => Err(e)
    Ok(summary) => {
      let target = match out_path {
        Some(p) => p
        None => summary.output_path
      }
      match self.fallback.recorded_wav_bytes(target) {
        Some(repaired) => ignore(linux_fs_write_all(target, repaired))
        None => ()
      }
      Ok(summary)
    }
  }
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn audio_recording_state(
  self,
) {
  if !self.headless && !linux_ecosystem_native_host() {
    return @caps_recorder.AudioRecordingState::Idle
  }
  @caps_recorder.RecorderDriver::audio_recording_state(self.fallback)
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn begin_video_export(
  self,
  spec,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::begin_video_export(self.fallback, spec)
  } else {
    Err("Linux GStreamer/FFmpeg video export is not yet bound")
  }
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn write_video_rgba_frame(
  self,
  session,
  rgba_bytes,
  pts_ms,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::write_video_rgba_frame(
      self.fallback,
      session,
      rgba_bytes,
      pts_ms,
    )
  } else {
    Err("Linux GStreamer/FFmpeg video export is not yet bound")
  }
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn write_video_pcm_chunk(
  self,
  session,
  pcm_bytes,
  pts_ms,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::write_video_pcm_chunk(
      self.fallback,
      session,
      pcm_bytes,
      pts_ms,
    )
  } else {
    Err("Linux GStreamer/FFmpeg video export is not yet bound")
  }
}

///|
pub impl @caps_recorder.RecorderDriver for LinuxRecorderDriver with fn finish_video_export(
  self,
  session,
) {
  if self.headless {
    @caps_recorder.RecorderDriver::finish_video_export(self.fallback, session)
  } else {
    Err("Linux GStreamer/FFmpeg video export is not yet bound")
  }
}

// ---------------------------------------------------------------------------
// 5. LinuxLauncherDriver (XDG .desktop scanner + xdg-open / Gio.Subprocess)
// ---------------------------------------------------------------------------

///|
/// Returns the ordered list of XDG `.desktop` application directories
/// (user `~/.local/share/applications` before `/usr/share/applications`).
pub fn linux_xdg_application_dirs() -> Array[String] {
  let dirs : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  fn push_unique(p : String) -> Unit {
    let trimmed = p.trim().to_owned()
    if trimmed != "" && !seen.contains(trimmed) {
      seen.set(trimmed, true)
      dirs.push(trimmed)
    }
  }
  match @env.get_env_var("XDG_DATA_HOME") {
    Some(d) if d != "" => push_unique("\{d}/applications")
    _ =>
      match @env.get_env_var("HOME") {
        Some(h) if h != "" => push_unique("\{h}/.local/share/applications")
        _ => ()
      }
  }
  match @env.get_env_var("XDG_DATA_DIRS") {
    Some(raw) if raw != "" =>
      for seg in raw.split(":") {
        let s = seg.to_owned().trim().to_owned()
        if s != "" {
          let clean = if s.has_suffix("/") {
            s[:s.length() - 1].to_owned()
          } else {
            s
          }
          push_unique("\{clean}/applications")
        }
      }
    _ => {
      push_unique("/usr/local/share/applications")
      push_unique("/usr/share/applications")
    }
  }
  push_unique("/usr/share/applications")
  dirs
}

///|
/// Strips freedesktop.org Desktop Entry `Exec=` field codes (`%u`, `%U`, `%f`,
/// `%F`, `%i`, `%c`, `%k`, etc.) and returns a clean command string.
pub fn strip_desktop_exec_field_codes(raw_exec : String) -> String {
  let out : Array[String] = []
  for tok in raw_exec.split(" ") {
    let s = tok.to_owned().trim().to_owned()
    if s == "" {
      continue
    }
    if s == "%u" ||
      s == "%U" ||
      s == "%f" ||
      s == "%F" ||
      s == "%i" ||
      s == "%c" ||
      s == "%k" ||
      s == "%d" ||
      s == "%D" ||
      s == "%n" ||
      s == "%N" ||
      s == "%v" ||
      s == "%m" {
      continue
    }
    out.push(s)
  }
  let sb = StringBuilder()
  for i, part in out {
    if i > 0 {
      sb.write_char(' ')
    }
    sb.write_string(part)
  }
  sb.to_string()
}

///|
/// Parses a freedesktop.org `.desktop` entry file into an `InstalledApp`.
/// Returns `None` for non-`Application` entries, `NoDisplay=true`,
/// `Hidden=true`, or entries lacking a `Name`.
pub fn parse_xdg_desktop_entry(
  desktop_id : String,
  file_path : String,
  content : String,
) -> @caps_desktop_io.InstalledApp? {
  let mut in_desktop_entry = false
  let mut entry_type = ""
  let mut name = ""
  let mut exec_cmd = ""
  let mut icon_path : String? = None
  let mut version = ""
  let mut no_display = false
  let mut hidden = false
  for raw_line in content.split("\n") {
    let line = raw_line.to_owned().trim().to_owned()
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") {
      in_desktop_entry = line == "[Desktop Entry]"
      continue
    }
    if !in_desktop_entry {
      continue
    }
    match line.find("=") {
      None => continue
      Some(eq_idx) => {
        let key = line[:eq_idx].to_owned().trim().to_owned()
        let val = line[eq_idx + 1:].to_owned().trim().to_owned()
        if key == "Type" {
          entry_type = val
        } else if key == "Name" && name == "" {
          name = val
        } else if key == "Exec" && exec_cmd == "" {
          exec_cmd = strip_desktop_exec_field_codes(val)
        } else if key == "Icon" && icon_path is None && val != "" {
          icon_path = Some(val)
        } else if key == "Version" && version == "" {
          version = val
        } else if key == "NoDisplay" && val.to_lower() == "true" {
          no_display = true
        } else if key == "Hidden" && val.to_lower() == "true" {
          hidden = true
        }
      }
    }
  }
  if no_display || hidden || name == "" {
    return None
  }
  if entry_type != "" && entry_type != "Application" {
    return None
  }
  let resolved_path = if exec_cmd != "" { exec_cmd } else { file_path }
  Some(
    @caps_desktop_io.InstalledApp::new(
      desktop_id,
      name,
      resolved_path,
      version~,
      icon_path~,
    ),
  )
}

///|
fn linux_split_argv(cmd : String) -> Array[String] {
  let out : Array[String] = []
  for part in cmd.split(" ") {
    let s = part.to_owned().trim().to_owned()
    if s != "" {
      out.push(s)
    }
  }
  out
}

///|
/// Native Linux application launcher scanning XDG `.desktop` entries under
/// `~/.local/share/applications` and `/usr/share/applications`, and launching
/// apps/URIs via `gtk-launch`, `xdg-open`, or `@Gio.Subprocess`.
