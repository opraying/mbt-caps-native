///|
/// Platform implementation of `opraying/caps` (eyedropper) (MacosEyedropperProvider).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosEyedropperProvider {
  priv headless : Bool
  priv wake : () -> Unit
  priv mut sampler : @AppKit.NSColorSampler?
  priv mut wait_sem : @Dispatch.DispatchSemaphore?
}

///|
pub fn MacosEyedropperProvider::new(
  headless~ : Bool = false,
  wake~ : () -> Unit = fn() { () },
) -> MacosEyedropperProvider {
  { headless, wake, sampler: None, wait_sem: None, }
}

///|
pub fn MacosEyedropperProvider::is_sampling(
  self : MacosEyedropperProvider,
) -> Bool {
  self.sampler is Some(_)
}

///|
/// Present `NSColorSampler` asynchronously and deliver `EyedropperResult` to `on_done`.
/// Preferred delivery path on macOS to avoid nested main-RunLoop pumping.
pub fn MacosEyedropperProvider::pick_color_async(
  self : MacosEyedropperProvider,
  on_done : (@caps_desktop_io.EyedropperResult) -> Unit,
) -> Unit {
  if self.headless {
    on_done(
      @caps_desktop_io.EyedropperResult::Unavailable(
        "NSColorSampler disabled in headless mode",
      ),
    )
    return
  }
  if @AppKit.NSColorSampler::static_class() is None {
    on_done(
      @caps_desktop_io.EyedropperResult::Unavailable(
        "NSColorSampler unavailable",
      ),
    )
    return
  }
  if macos_ns_app_is_nil() {
    on_done(
      @caps_desktop_io.EyedropperResult::Unavailable(
        "NSColorSampler requires an active NSApplication GUI session",
      ),
    )
    return
  }
  if self.sampler is Some(_) {
    on_done(
      @caps_desktop_io.EyedropperResult::Unavailable(
        "eyedropper sampling already in progress",
      ),
    )
    return
  }
  let s = @AppKit.NSColorSampler::new()
  self.sampler = Some(s)
  s.show_sampler_with_selection_handler(fn(color_opt) {
    self.sampler = None
    match color_opt {
      None => on_done(@caps_desktop_io.EyedropperResult::Cancelled)
      Some(color) => {
        let srgb = color.color_using_color_space(
          @AppKit.NSColorSpace::extended_srgb_color_space(),
        )
        let c = srgb.unwrap_or(color)
        let pos = @AppKit.NSEvent::mouse_location()
        on_done(
          @caps_desktop_io.EyedropperResult::Picked(
            @caps_desktop_io.ScreenColorSample::new(
              c.red_component(),
              c.green_component(),
              c.blue_component(),
              a=c.alpha_component(),
              x=pos.x,
              y=pos.y,
              color_space=@caps_desktop_io.SRGB,
            ),
          ),
        )
      }
    }
  })
}

///|
/// Non-blocking `async` coroutine wrapper over `pick_color_async` (suspends
/// cleanly via `AsyncQueue` with zero main-thread RunLoop spinning).
pub async fn MacosEyedropperProvider::pick_color_coro(
  self : MacosEyedropperProvider,
) -> @caps_desktop_io.EyedropperResult {
  let q : @Objc2Runtime.AsyncQueue[@caps_desktop_io.EyedropperResult] = @Objc2Runtime.AsyncQueue::bounded(
    1,
  )
  self.pick_color_async(fn(res) { ignore(q.try_put(res)) catch { _ => () } })
  q.get() catch {
    _ => @caps_desktop_io.EyedropperResult::Cancelled
  }
}

///|
pub extend MacosEyedropperProvider with @caps_desktop_io.EyedropperProvider::{
  is_supported,
  pick_color,
  cancel,
}

///|
pub impl @caps_desktop_io.EyedropperProvider for MacosEyedropperProvider with fn pick(
  self,
  on_done,
) {
  self.pick_color_async(fn(res) {
    on_done(res)
    (self.wake)()
  })
}

///|
pub impl @caps_desktop_io.EyedropperProvider for MacosEyedropperProvider with fn is_supported(
  self,
) {
  !self.headless && @AppKit.NSColorSampler::static_class() is Some(_)
}

///|
pub impl @caps_desktop_io.EyedropperProvider for MacosEyedropperProvider with fn pick_color(
  self,
) {
  if self.headless {
    return @caps_desktop_io.EyedropperResult::Unavailable(
      "NSColorSampler disabled in headless mode",
    )
  }
  if @AppKit.NSColorSampler::static_class() is None {
    return @caps_desktop_io.EyedropperResult::Unavailable(
      "NSColorSampler unavailable",
    )
  }
  if macos_ns_app_is_nil() {
    return @caps_desktop_io.EyedropperResult::Unavailable(
      "NSColorSampler requires an active NSApplication GUI session",
    )
  }
  if self.sampler is Some(_) {
    return @caps_desktop_io.EyedropperResult::Unavailable(
      "eyedropper sampling already in progress",
    )
  }
  let res : Ref[@caps_desktop_io.EyedropperResult?] = { val: None, }
  if !@Objc2Runtime.is_main_thread() {
    let sem = @Dispatch.DispatchSemaphore::new(value=0L)
    self.wait_sem = Some(sem)
    defer {
      self.wait_sem = None
    }
    @Dispatch.DispatchQueue::async_main(fn() {
      self.pick_color_async(fn(r) {
        res.val = Some(r)
        ignore(sem.signal())
      })
    })
    if !sem.wait_ms(30_000L) {
      self.sampler = None
    }
    return res.val.unwrap_or(@caps_desktop_io.EyedropperResult::Cancelled)
  }
  // Legacy synchronous trait fallback on main thread; prefer `pick_color_async`
  // or `pick_color_coro`. Allow a full 30s interactive sampling window instead
  // of aborting after 10ms, and stop early if `cancel()` clears `self.sampler`.
  self.pick_color_async(fn(r) { res.val = Some(r) })
  let mut ticks = 0
  while res.val is None && self.sampler is Some(_) && ticks < 3000 {
    @Objc2Runtime.pump_main_run_loop_ms(10)
    ticks += 1
  }
  if res.val is None {
    self.sampler = None
  }
  res.val.unwrap_or(@caps_desktop_io.EyedropperResult::Cancelled)
}

///|
pub impl @caps_desktop_io.EyedropperProvider for MacosEyedropperProvider with fn cancel(
  self,
) {
  self.sampler = None
  match self.wait_sem {
    Some(sem) => ignore(sem.signal())
    None => ()
  }
}

///|
fn macos_verify_staged_binary(
  exe_path : String,
) -> Unit raise @caps_updater.UpdaterError {
  let bytes = match @Foundation.NSData::data_with_contents_of_file(exe_path) {
    Some(d) => d.to_bytes()
    None =>
      raise @caps_updater.UpdaterError::SignatureError(
        "staged macOS executable unreadable: \{exe_path}",
      )
  }
  @caps_updater.verify_executable_magic(
    @caps_updater.InstallPlatform::MacOS,
    bytes,
  )
  let codesign_bin = "/usr/bin/codesign"
  if @Foundation.NSFileManager::default_manager().file_exists_at_path(
      codesign_bin,
    ) {
    let task = @Foundation.NSTask::new()
    task.set_executable_url(
      Some(@Foundation.NSURL::file_url_with_path(codesign_bin)),
    )
    let ns_args : Array[@Foundation.NSString] = [
      @Foundation.NSString::of("--verify"),
      @Foundation.NSString::of("--strict"),
      @Foundation.NSString::of(exe_path),
    ]
    task.set_arguments(Some(@Foundation.NSArrayOf::from_array(ns_args)))
    task.launch_and_return_error() catch {
      e =>
        raise @caps_updater.UpdaterError::SignatureError(
          "codesign launch failed: \{e}",
        )
    }
    task.wait_until_exit()
    if task.termination_status() != 0 {
      raise @caps_updater.UpdaterError::SignatureError(
        "codesign --verify --strict failed with status \{task.termination_status()}",
      )
    }
  }
}

///|
/// macOS native updater bridge (`caps/updater` `NativeUpdaterDriver` with `InstallPlatform::MacOS`).
pub fn macos_updater_driver(
  headless~ : Bool = false,
) -> @caps_updater.NativeUpdaterDriver {
  @caps_updater.NativeUpdaterDriver::new(
    platform=@caps_updater.InstallPlatform::MacOS,
    headless~,
    codesign_check=macos_verify_staged_binary,
  )
}
