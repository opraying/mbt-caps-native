///|
/// Pure-MoonBit Evergreen `WebView2` wrapper over `opraying/win32/WebView2`
/// (zero custom C stubs; zero raw C FFI).

///|
pub const WV2_VTBL_NAVIGATE : Int32 = 5

///|
pub const WV2_VTBL_NAVIGATE_TO_STRING : Int32 = 6

///|
pub const WV2_VTBL_EXECUTE_SCRIPT : Int32 = 29

///|
pub const WV2_VTBL_RELOAD : Int32 = 31

///|
pub const WV2_VTBL_GO_BACK : Int32 = 40

///|
pub const WV2_VTBL_GO_FORWARD : Int32 = 41

///|
pub const WV2_VTBL_STOP : Int32 = 43

///|
pub struct Win32WebView2Com {
  controller : UInt64
  core : UInt64
  priv ctl_obj : @WebView2.WebView2Controller
  priv core_obj : @WebView2.WebView2
}

///|
/// Return `true` when the Evergreen/fixed WebView2 Runtime (`EmbeddedBrowserWebView.dll`)
/// is available on the host (`@WebView2.is_available()`).
pub fn Win32WebView2Com::is_runtime_available() -> Bool {
  @WebView2.is_available()
}

///|
/// Discover the installed Evergreen WebView2 Runtime directory from registry / env.
pub fn Win32WebView2Com::runtime_folder() -> String? {
  @WebView2.discover_runtime_folder()
}

///|
pub fn Win32WebView2Com::create(
  hwnd : UInt64,
  user_data_dir~ : String = "",
) -> Win32WebView2Com? {
  if hwnd == 0UL || !@WebView2.is_available() {
    return None
  }
  let env_slot : Ref[
    Result[@WebView2.WebView2Environment, @Win32Runtime.Win32Failure]?,
  ] = Ref(None)
  @WebView2.create_environment(
    fn(r) { env_slot.val = Some(r) },
    user_data_folder=user_data_dir,
  ) catch {
    _ => return None
  }
  let env_deadline = @Sysinfoapi.tick_ms64() + 30000UL
  while env_slot.val is None {
    match @Winuser.pump_messages() {
      Some(code) => {
        @Winuser.post_quit(code)
        return None
      }
      None => ()
    }
    if @Sysinfoapi.tick_ms64() >= env_deadline {
      return None
    }
    @Synchapi.sleep_ms(10U)
  }
  let env = match env_slot.val {
    Some(Ok(e)) => e
    _ => return None
  }
  let ctl_slot : Ref[
    Result[@WebView2.WebView2Controller, @Win32Runtime.Win32Failure]?,
  ] = Ref(None)
  env.create_controller(hwnd, fn(r) { ctl_slot.val = Some(r) }) catch {
    _ => return None
  }
  let ctl_deadline = @Sysinfoapi.tick_ms64() + 30000UL
  while ctl_slot.val is None {
    match @Winuser.pump_messages() {
      Some(code) => {
        @Winuser.post_quit(code)
        return None
      }
      None => ()
    }
    if @Sysinfoapi.tick_ms64() >= ctl_deadline {
      return None
    }
    @Synchapi.sleep_ms(10U)
  }
  let ctl = match ctl_slot.val {
    Some(Ok(c)) => c
    _ => return None
  }
  let core = ctl.core_webview2() catch {
    _ => {
      ignore(ctl.close() catch { _ => () })
      return None
    }
  }
  Some({
    controller: ctl.raw_ptr(),
    core: core.raw_ptr(),
    ctl_obj: ctl,
    core_obj: core,
  })
}

///|
pub fn Win32WebView2Com::navigate(
  self : Win32WebView2Com,
  url : String,
) -> Bool {
  try {
    self.core_obj.navigate(url)
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::navigate_to_string(
  self : Win32WebView2Com,
  html : String,
) -> Bool {
  try {
    self.core_obj.navigate_to_string(html)
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::execute_script(
  self : Win32WebView2Com,
  script : String,
) -> Bool {
  try {
    self.core_obj.execute_script(script)
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::reload(self : Win32WebView2Com) -> Bool {
  try {
    self.core_obj.reload()
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::go_back(self : Win32WebView2Com) -> Bool {
  try {
    self.core_obj.go_back()
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::go_forward(self : Win32WebView2Com) -> Bool {
  try {
    self.core_obj.go_forward()
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::stop(self : Win32WebView2Com) -> Bool {
  try {
    self.core_obj.stop()
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::set_bounds(
  self : Win32WebView2Com,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
) -> Bool {
  try {
    self.ctl_obj.put_bounds(@WebView2.WebView2Rect::new(x, y, x + w, y + h))
    true
  } catch {
    _ => false
  }
}

///|
pub fn Win32WebView2Com::close(self : Win32WebView2Com) -> Unit {
  ignore(self.ctl_obj.close() catch { _ => () })
}
