///|
/// Platform implementation of `opraying/caps/Permissions` (AndroidPermissionDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.

///|
/// Android runtime permission driver backed by `Context.checkSelfPermission`
/// and `Activity.requestPermissions`, with deterministic host fallback.
pub struct AndroidPermissionDriver {
  headless : Bool
  context : @AndroidContent.Context?
  activity : @AndroidApp.Activity?
  priv mem : @caps_permissions.MemoryPermissionDriver
  priv mut next_req_code : Int32
  priv active_subs : Array[@JniRuntime.Subscription]
}

///|
pub fn AndroidPermissionDriver::new(
  headless~ : Bool = false,
  context~ : @AndroidContent.Context? = None,
  activity~ : @AndroidApp.Activity? = None,
) -> AndroidPermissionDriver {
  {
    headless,
    context,
    activity,
    mem: @caps_permissions.MemoryPermissionDriver::new(),
    next_req_code: 4100,
    active_subs: [],
  }
}

///|
fn AndroidPermissionDriver::effective_context(
  self : AndroidPermissionDriver,
) -> @AndroidContent.Context? {
  match self.context {
    Some(c) => Some(c)
    None =>
      match self.activity {
        Some(a) => Some(a.as_context())
        None => get_android_context()
      }
  }
}

///|
pub impl @caps_permissions.PermissionDriver for AndroidPermissionDriver with fn check_status(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::check_status(self.mem, kind)
  }
  if !@JniRuntime.is_android() {
    return @caps_permissions.PermissionStatus::NotDetermined
  }
  match (android_permission_name(kind), self.effective_context()) {
    (Some(perm), Some(ctx)) =>
      if ctx.check_self_permission(perm) ==
        @AndroidContentPm.PackageManager_PERMISSION_GRANTED {
        @caps_permissions.PermissionStatus::Granted
      } else {
        @caps_permissions.PermissionStatus::Denied
      }
    (None, _) => @caps_permissions.PermissionStatus::NotDetermined
    (_, None) => @caps_permissions.PermissionStatus::NotDetermined
  }
}

///|
pub impl @caps_permissions.PermissionDriver for AndroidPermissionDriver with fn request_permission(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::request_permission(
      self.mem,
      kind,
    )
  }
  if !@JniRuntime.is_android() {
    return @caps_permissions.PermissionStatus::Denied
  }
  let cur = @caps_permissions.PermissionDriver::check_status(self, kind)
  if cur == @caps_permissions.PermissionStatus::Granted {
    return cur
  }
  match (android_permission_name(kind), self.activity) {
    (Some(perm), Some(act)) => {
      let jstr = @JniRuntime.jstring(perm).map(@JavaLang.JString::from_jobject)
      match @JniRuntime.JObjectArray::from_array([jstr][:]) {
        Some(arr) => {
          let code = self.next_req_code
          self.next_req_code += 1
          act.request_permissions(arr, code)
        }
        None => ()
      }
      @caps_permissions.PermissionDriver::check_status(self, kind)
    }
    _ => cur
  }
}

///|
pub impl @caps_permissions.PermissionDriver for AndroidPermissionDriver with fn request_permission_async(
  self,
  kind,
  on_result,
) {
  if self.headless {
    on_result(
      @caps_permissions.PermissionDriver::request_permission(self.mem, kind),
    )
    return
  }
  if !@JniRuntime.is_android() {
    on_result(@caps_permissions.PermissionStatus::Denied)
    return
  }
  let cur = @caps_permissions.PermissionDriver::check_status(self, kind)
  if cur == @caps_permissions.PermissionStatus::Granted {
    on_result(cur)
    return
  }
  match (android_permission_name(kind), self.activity) {
    (Some(perm), Some(act)) => {
      let sub = act.request_permissions_callback([perm][:], fn(res_map) {
        let granted = res_map.get(perm).unwrap_or(false)
        on_result(
          if granted {
            @caps_permissions.PermissionStatus::Granted
          } else {
            @caps_permissions.PermissionStatus::Denied
          },
        )
      })
      if sub.is_active() {
        self.active_subs.push(sub)
      }
    }
    _ => on_result(cur)
  }
}

///|
pub impl @caps_permissions.PermissionDriver for AndroidPermissionDriver with fn open_system_settings(
  self,
  kind,
) {
  if self.headless {
    return @caps_permissions.PermissionDriver::open_system_settings(
      self.mem,
      kind,
    )
  }
  if !@JniRuntime.is_android() {
    return false
  }
  match self.effective_context() {
    Some(ctx) => {
      let action = match kind {
        Accessibility => "android.settings.ACCESSIBILITY_SETTINGS"
        _ => "android.settings.APPLICATION_DETAILS_SETTINGS"
      }
      let intent = if action == "android.settings.APPLICATION_DETAILS_SETTINGS" {
        let uri = @AndroidNet.Uri::from_parts("package", ctx.package_name(), "")
        @AndroidContent.Intent::new_string_uri(action, uri)
      } else {
        @AndroidContent.Intent::new_string(action)
      }
      ignore(intent.add_flags(@AndroidContent.Intent_FLAG_ACTIVITY_NEW_TASK))
      ctx.start_activity(intent)
      @JniRuntime.check_jni() catch {
        _ => return false
      }
      true
    }
    None => false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for AndroidPermissionDriver with fn show_guide_panel(
  self,
  spec,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::show_guide_panel(self.mem, spec)
  } else {
    false
  }
}

///|
pub impl @caps_permissions.PermissionDriver for AndroidPermissionDriver with fn hide_guide_panel(
  self,
) {
  if self.headless {
    @caps_permissions.PermissionDriver::hide_guide_panel(self.mem)
  }
}

///|
/// Android haptics driver backed by `@AndroidContent.{has_vibrator, vibrate_predefined, vibrate_one_shot}`.
