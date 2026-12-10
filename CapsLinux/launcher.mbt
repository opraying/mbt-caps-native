///|
/// Platform implementation of `opraying/caps` (launcher) (LinuxLauncherDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxLauncherDriver {
  priv headless : Bool
  priv fallback : @caps_desktop_io.MemoryLauncherDriver
  priv app_dirs : Array[String]
}

///|
/// Creates a `LinuxLauncherDriver`.
pub fn LinuxLauncherDriver::new(
  headless~ : Bool = false,
  fallback_apps~ : Array[@caps_desktop_io.InstalledApp] = [],
  app_dirs~ : Array[String]? = None,
) -> LinuxLauncherDriver {
  let dirs = match app_dirs {
    Some(d) => d.copy()
    None => linux_xdg_application_dirs()
  }
  {
    headless,
    fallback: @caps_desktop_io.MemoryLauncherDriver::new(apps=fallback_apps),
    app_dirs: dirs,
  }
}

///|
/// Returns the configured XDG `.desktop` scan directories.
pub fn LinuxLauncherDriver::app_dirs(
  self : LinuxLauncherDriver,
) -> Array[String] {
  self.app_dirs.copy()
}

///|
/// Access the underlying `MemoryLauncherDriver` for test simulation.
pub fn LinuxLauncherDriver::fallback(
  self : LinuxLauncherDriver,
) -> @caps_desktop_io.MemoryLauncherDriver {
  self.fallback
}

///|
pub extend LinuxLauncherDriver with @caps_desktop_io.LauncherDriver::{
  is_supported,
  list_installed_apps,
  launch_app,
  frontmost_app,
}

///|
pub impl @caps_desktop_io.LauncherDriver for LinuxLauncherDriver with fn is_supported(
  self,
) {
  !self.headless && linux_ecosystem_native_host()
}

///|
pub impl @caps_desktop_io.LauncherDriver for LinuxLauncherDriver with fn list_installed_apps(
  self,
) {
  if self.headless {
    return @caps_desktop_io.LauncherDriver::list_installed_apps(self.fallback)
  }
  if !linux_ecosystem_native_host() {
    return []
  }
  let out : Array[@caps_desktop_io.InstalledApp] = []
  let seen : Map[String, Bool] = Map([])
  for dir in self.app_dirs {
    let entries = @GLib.Dir::list_names(dir) catch { _ => [] }
    for name in entries {
      if !name.has_suffix(".desktop") || seen.contains(name) {
        continue
      }
      let full_path = "\{dir}/\{name}"
      match linux_fs_read_all(full_path) {
        Ok(bytes) => {
          let text = @utf8.decode_lossy(bytes[:])
          match parse_xdg_desktop_entry(name, full_path, text) {
            Some(app) => {
              seen.set(name, true)
              out.push(app)
            }
            None => ()
          }
        }
        Err(_) => ()
      }
    }
  }
  out
}

///|
pub impl @caps_desktop_io.LauncherDriver for LinuxLauncherDriver with fn launch_app(
  self,
  target,
) {
  let clean = target.trim().to_owned()
  if clean == "" {
    return Err("launch target must not be empty")
  }
  if self.headless {
    return @caps_desktop_io.LauncherDriver::launch_app(self.fallback, clean)
  }
  if !linux_ecosystem_native_host() {
    return Err("Linux app launcher requires a Linux host")
  }
  // 1. URI targets: prefer Gio default URI handler, fallback to xdg-open
  if clean.contains("://") {
    let launched = @Gio.AppInfo::launch_default_for_uri(clean) catch {
      _ => false
    }
    if launched {
      return Ok(())
    }
    try {
      ignore(
        @Gio.Subprocess::newv(
          ["xdg-open", clean],
          flags=@Gio.SubprocessFlags::none(),
        ),
      )
      return Ok(())
    } catch {
      err => return Err("xdg-open failed for '\{clean}': \{err}")
    }
  }
  // 2. Desktop entry IDs (*.desktop): spawn via gtk-launch, fallback to xdg-open
  if clean.has_suffix(".desktop") && !clean.contains("/") {
    try {
      ignore(
        @Gio.Subprocess::newv(
          ["gtk-launch", clean],
          flags=@Gio.SubprocessFlags::none(),
        ),
      )
      return Ok(())
    } catch {
      _ => ()
    }
  }
  // 3. Direct executable / command spawn via Gio.Subprocess, fallback to xdg-open
  let argv = linux_split_argv(clean)
  if argv.length() > 0 {
    try {
      ignore(@Gio.Subprocess::newv(argv[:], flags=@Gio.SubprocessFlags::none()))
      return Ok(())
    } catch {
      _ => ()
    }
  }
  try {
    ignore(
      @Gio.Subprocess::newv(
        ["xdg-open", clean],
        flags=@Gio.SubprocessFlags::none(),
      ),
    )
    Ok(())
  } catch {
    err => Err("failed to launch '\{clean}' via xdg-open/spawn: \{err}")
  }
}

///|
pub impl @caps_desktop_io.LauncherDriver for LinuxLauncherDriver with fn frontmost_app(
  self,
) {
  if self.headless {
    @caps_desktop_io.LauncherDriver::frontmost_app(self.fallback)
  } else {
    None
  }
}

// ---------------------------------------------------------------------------
// Unit tests
// ---------------------------------------------------------------------------

///|
test "Linux XDG .desktop parser & application directory enumeration" {
  let dirs = linux_xdg_application_dirs()
  assert_true(dirs.contains("/usr/share/applications"))

  let sample =
    #|[Desktop Entry]
    #|Type=Application
    #|Name=Firefox Web Browser
    #|Exec=/usr/bin/firefox %u
    #|Icon=firefox
    #|Version=1.5
    #|
    #|[Desktop Action new-window]
    #|Name=Open a New Window
    #|Exec=/usr/bin/firefox --new-window
  match
    parse_xdg_desktop_entry(
      "firefox.desktop", "/usr/share/applications/firefox.desktop", sample,
    ) {
    Some(app) => {
      assert_eq(app.id, "firefox.desktop")
      assert_eq(app.name, "Firefox Web Browser")
      assert_eq(app.path, "/usr/bin/firefox")
      assert_eq(app.icon_path, Some("firefox"))
      assert_eq(app.version, "1.5")
    }
    None => fail("expected parsed InstalledApp")
  }

  let hidden =
    #|[Desktop Entry]
    #|Type=Application
    #|Name=Hidden Helper
    #|Exec=/usr/bin/helper
    #|NoDisplay=true
  assert_eq(
    parse_xdg_desktop_entry(
      "helper.desktop", "/usr/share/applications/helper.desktop", hidden,
    ),
    None,
  )
}

///|
test "Linux store, diagnostics, compliance, extensions, recorder, and launcher drivers in headless mode" {
  let diag = LinuxDiagnosticsDriver::new(headless=true, app_id="app-lin-test")
  assert_true(diag.diagnostics_dir().contains("app-lin-test"))
  diag.record_exit_report(
    @caps_diagnostics.ProcessExitReport::new(
      kind=@caps_diagnostics.ExitReasonKind::NativeCrash,
      timestamp_ms=1700000010000L,
      process_name="app-linux",
      description="SIGSEGV",
    ),
  )
  assert_eq(
    @caps_diagnostics.DiagnosticsHost::new(diag)
    .recent_exit_reports(limit=4)
    .length(),
    1,
  )

  let comp = LinuxComplianceDriver::new(headless=true)
  let chost = @caps_compliance.ComplianceHost::new(comp)
  assert_eq(
    chost.tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    chost.request_tracking_auth(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_true(chost.attest_device("nonce-lin-1") is Ok(_))

  let ext = LinuxExtensionsDriver::new(
    headless=true,
    app_id="app-lin-ext",
    base_dir=Some("/tmp/app-lin-ext"),
  )
  ext.register_asset_pack("pack1", Map([("data.bin", b"\xAA\xBB")]))
  let ehost = @caps_extensions.ExtensionsHost::new(ext)
  assert_eq(
    ehost.request_asset_pack("pack1"),
    Ok(
      @caps_extensions.AssetPackState::Installed(
        "/tmp/app-lin-ext/asset_packs/pack1",
      ),
    ),
  )
  assert_eq(ehost.read_asset_pack_file("pack1", "data.bin"), Ok(b"\xAA\xBB"))
  assert_true(ehost.read_asset_pack_file("pack1", "../secret") is Err(_))

  let rec = LinuxRecorderDriver::new(headless=true)
  let rhost = @caps_recorder.RecorderHost::new(rec)
  assert_eq(
    rhost.start_audio_recording(
      @caps_recorder.AudioRecordingSpec::new("take.wav"),
    ),
    Ok(()),
  )
  assert_true(rec.append_audio_pcm(Bytes::make(882, b'\x22')))
  match rhost.stop_audio_recording() {
    Ok(sum) => assert_eq(sum.bytes_written, 882L)
    Err(e) => fail("stop_audio_recording failed: \{e}")
  }
  assert_eq(rec.repair_wav_file("take.wav"), Ok(882L))

  let ldrv = LinuxLauncherDriver::new(headless=true, fallback_apps=[
    @caps_desktop_io.InstalledApp::new(
      "term.desktop", "Terminal", "/usr/bin/term",
    ),
  ])
  let lhost = @caps_desktop_io.LauncherHost::new(ldrv)
  assert_eq(lhost.list_installed_apps().length(), 1)
  assert_eq(lhost.launch_app("term.desktop"), Ok(()))
}
