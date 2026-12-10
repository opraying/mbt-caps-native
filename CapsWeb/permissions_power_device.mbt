///|
/// Browser-backed honest `WebPermissionDriver`, `WebPowerDriver`, and
/// `WebDeviceDriver` replacing `MemoryPermissionDriver`, `MemoryPowerDriver`,
/// and `MemoryDeviceDriver` when `headless == false`.

// ---- WebPermissionDriver ----

///|
extern "js" fn js_web_notif_permission_code() -> Int32 =
  #| () => {
  #|   try {
  #|     if (typeof globalThis === "undefined" || typeof globalThis.Notification !== "function") return 3;
  #|     const p = globalThis.Notification.permission;
  #|     if (p === "granted") return 0;
  #|     if (p === "denied") return 1;
  #|     if (p === "default") return 2;
  #|     return 3;
  #|   } catch {
  #|     return 3;
  #|   }
  #| }

///|
extern "js" fn js_web_has_media_devices() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.mediaDevices && typeof navigator.mediaDevices.getUserMedia === "function"

///|
extern "js" fn js_web_has_display_media() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.mediaDevices && typeof navigator.mediaDevices.getDisplayMedia === "function"

///|
extern "js" fn js_web_has_geolocation() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.geolocation && typeof navigator.geolocation.getCurrentPosition === "function"

///|
extern "js" fn js_web_query_permission_async(
  name : String,
  on_state : (Int32) -> Unit,
) -> Unit =
  #| (name, onState) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.permissions || typeof navigator.permissions.query !== "function") return;
  #|     const mapState = (s) => s === "granted" ? 0 : (s === "denied" ? 1 : (s === "prompt" ? 2 : 3));
  #|     Promise.resolve(navigator.permissions.query({ name: String(name) }))
  #|       .then((st) => {
  #|         if (!st) return;
  #|         onState(mapState(st.state) | 0);
  #|         if ("onchange" in st) {
  #|           st.onchange = () => { try { onState(mapState(st.state) | 0); } catch {} };
  #|         }
  #|       })
  #|       .catch(() => {});
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_request_permission_async(
  kind_tag : Int32,
  on_state : (Int32) -> Unit,
) -> Unit =
  #| (tag, onState) => {
  #|   try {
  #|     // 0=Camera, 1=Microphone, 2=ScreenRecording, 3=Notifications, 4=Location
  #|     if (tag === 3) {
  #|       if (typeof globalThis === "undefined" || typeof globalThis.Notification !== "function" || typeof globalThis.Notification.requestPermission !== "function") {
  #|         onState(3);
  #|         return;
  #|       }
  #|       Promise.resolve(globalThis.Notification.requestPermission())
  #|         .then((r) => onState(r === "granted" ? 0 : (r === "denied" ? 1 : 2)))
  #|         .catch(() => onState(1));
  #|       return;
  #|     }
  #|     if (tag === 0 || tag === 1) {
  #|       if (typeof navigator === "undefined" || !navigator.mediaDevices || typeof navigator.mediaDevices.getUserMedia !== "function") {
  #|         onState(3);
  #|         return;
  #|       }
  #|       const constraints = tag === 0 ? { video: true } : { audio: true };
  #|       Promise.resolve(navigator.mediaDevices.getUserMedia(constraints))
  #|         .then((stream) => {
  #|           try { if (stream && typeof stream.getTracks === "function") stream.getTracks().forEach((t) => t.stop()); } catch {}
  #|           onState(0);
  #|         })
  #|         .catch(() => onState(1));
  #|       return;
  #|     }
  #|     if (tag === 2) {
  #|       if (typeof navigator === "undefined" || !navigator.mediaDevices || typeof navigator.mediaDevices.getDisplayMedia !== "function") {
  #|         onState(3);
  #|         return;
  #|       }
  #|       Promise.resolve(navigator.mediaDevices.getDisplayMedia({ video: true }))
  #|         .then((stream) => {
  #|           try { if (stream && typeof stream.getTracks === "function") stream.getTracks().forEach((t) => t.stop()); } catch {}
  #|           onState(0);
  #|         })
  #|         .catch(() => onState(1));
  #|       return;
  #|     }
  #|     if (tag === 4) {
  #|       if (typeof navigator === "undefined" || !navigator.geolocation || typeof navigator.geolocation.getCurrentPosition !== "function") {
  #|         onState(3);
  #|         return;
  #|       }
  #|       navigator.geolocation.getCurrentPosition(
  #|         () => onState(0),
  #|         () => onState(1),
  #|         { timeout: 10000 }
  #|       );
  #|       return;
  #|     }
  #|     onState(3);
  #|   } catch {
  #|     onState(3);
  #|   }
  #| }

///|
fn perm_status_from_code(code : Int32) -> @caps_permissions.PermissionStatus {
  match code {
    0 => Granted
    1 => Denied
    2 => NotDetermined
    _ => Restricted
  }
}

///|
fn perm_kind_key(kind : @caps_permissions.PermissionKind) -> String {
  match kind {
    Camera => "camera"
    Microphone => "microphone"
    ScreenRecording => "screen"
    Accessibility => "accessibility"
    Notifications => "notifications"
    Location => "geolocation"
    Photos => "photos"
    Contacts => "contacts"
  }
}

///|
pub struct WebPermissionDriver {
  priv cache : Map[String, @caps_permissions.PermissionStatus]
  priv on_wake : () -> Unit
}

///|
pub fn WebPermissionDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebPermissionDriver {
  let drv : WebPermissionDriver = { cache: Map([]), on_wake, }
  for name in ["camera", "microphone", "geolocation", "notifications"] {
    js_web_query_permission_async(name, fn(code) {
      drv.cache.set(name, perm_status_from_code(code))
      (drv.on_wake)()
    })
  }
  drv
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn check_status(
  self,
  kind,
) {
  match kind {
    Accessibility | Photos | Contacts => Restricted
    Notifications => perm_status_from_code(js_web_notif_permission_code())
    Camera =>
      match self.cache.get("camera") {
        Some(st) => st
        None =>
          if js_web_has_media_devices() {
            NotDetermined
          } else {
            Restricted
          }
      }
    Microphone =>
      match self.cache.get("microphone") {
        Some(st) => st
        None =>
          if js_web_has_media_devices() {
            NotDetermined
          } else {
            Restricted
          }
      }
    ScreenRecording =>
      match self.cache.get("screen") {
        Some(st) => st
        None =>
          if js_web_has_display_media() {
            NotDetermined
          } else {
            Restricted
          }
      }
    Location =>
      match self.cache.get("geolocation") {
        Some(st) => st
        None =>
          if js_web_has_geolocation() {
            NotDetermined
          } else {
            Restricted
          }
      }
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn request_permission_async(
  self,
  kind,
  cb,
) {
  let tag : Int32 = match kind {
    Camera => 0
    Microphone => 1
    ScreenRecording => 2
    Notifications => 3
    Location => 4
    Accessibility | Photos | Contacts => -1
  }
  if tag < 0 {
    cb(Restricted)
    return
  }
  let key = perm_kind_key(kind)
  js_web_request_permission_async(tag, fn(code) {
    let st = perm_status_from_code(code)
    self.cache.set(key, st)
    cb(st)
    (self.on_wake)()
  })
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn request_permission(
  self,
  kind,
) {
  let cur = @caps_permissions.PermissionDriver::check_status(self, kind)
  if cur == NotDetermined {
    @caps_permissions.PermissionDriver::request_permission_async(self, kind, fn(
      _,
    ) {
      ()
    })
  }
  cur
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn open_system_settings(
  _self,
  _kind,
) {
  false
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn show_guide_panel(
  _self,
  _spec,
) {
  false
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn hide_guide_panel(
  _self,
) {
  ()
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn check_tcc(
  self,
  tcc,
) {
  match tcc.to_permission_kind() {
    Some(k) => @caps_permissions.PermissionDriver::check_status(self, k)
    None => Restricted
  }
}

///|
pub impl @caps_permissions.PermissionDriver for WebPermissionDriver with fn request_tcc(
  self,
  tcc,
) {
  match tcc.to_permission_kind() {
    Some(k) => @caps_permissions.PermissionDriver::request_permission(self, k)
    None => Restricted
  }
}

// ---- WebPowerDriver ----

///|
extern "js" fn js_web_has_wake_lock() -> Bool =
  #| () => typeof navigator !== "undefined" && !!navigator.wakeLock && typeof navigator.wakeLock.request === "function"

///|
extern "js" fn js_web_acquire_wake_lock(
  on_acquired : (@JsRuntime.Any) -> Unit,
  on_released : () -> Unit,
) -> Bool =
  #| (onAcq, onRel) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.wakeLock || typeof navigator.wakeLock.request !== "function") return false;
  #|     Promise.resolve(navigator.wakeLock.request("screen"))
  #|       .then((sentinel) => {
  #|         if (!sentinel) { onRel(); return; }
  #|         onAcq(sentinel);
  #|         if (typeof sentinel.addEventListener === "function") {
  #|           sentinel.addEventListener("release", () => { try { onRel(); } catch {} });
  #|         }
  #|       })
  #|       .catch(() => { try { onRel(); } catch {} });
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_release_wake_lock(sentinel : @JsRuntime.Any) -> Unit =
  #| (s) => { try { if (s && typeof s.release === "function") Promise.resolve(s.release()).catch(() => {}); } catch {} }

///|
extern "js" fn js_web_navigator_online() -> Bool =
  #| () => {
  #|   try {
  #|     if (typeof navigator !== "undefined" && typeof navigator.onLine === "boolean") return navigator.onLine;
  #|   } catch {}
  #|   return true;
  #| }

///|
extern "js" fn js_web_connection_info_csv() -> String =
  #| () => {
  #|   try {
  #|     if (typeof navigator === "undefined") return "other,0,0";
  #|     const c = navigator.connection || navigator.mozConnection || navigator.webkitConnection;
  #|     if (!c) return "other,0,0";
  #|     const t = String(c.type || c.effectiveType || "other").toLowerCase();
  #|     const save = c.saveData ? "1" : "0";
  #|     const slow = (c.effectiveType === "slow-2g" || c.effectiveType === "2g") ? "1" : "0";
  #|     return t + "," + save + "," + slow;
  #|   } catch {
  #|     return "other,0,0";
  #|   }
  #| }

///|
extern "js" fn js_web_probe_battery_async(
  on_bat : (Double, Bool) -> Unit,
) -> Unit =
  #| (onBat) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || typeof navigator.getBattery !== "function") return;
  #|     Promise.resolve(navigator.getBattery()).then((b) => {
  #|       if (!b) return;
  #|       const emit = () => {
  #|         try {
  #|           const lvl = typeof b.level === "number" && Number.isFinite(b.level) ? b.level : 1.0;
  #|           onBat(lvl, Boolean(b.charging));
  #|         } catch {}
  #|       };
  #|       emit();
  #|       if (typeof b.addEventListener === "function") {
  #|         b.addEventListener("levelchange", emit);
  #|         b.addEventListener("chargingchange", emit);
  #|       }
  #|     }).catch(() => {});
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_attach_network_listeners(
  on_change : () -> Unit,
) -> @JsRuntime.Any =
  #| (onChange) => {
  #|   try {
  #|     if (typeof window === "undefined" || typeof window.addEventListener !== "function") return null;
  #|     const h = () => { try { onChange(); } catch {} };
  #|     window.addEventListener("online", h);
  #|     window.addEventListener("offline", h);
  #|     const c = typeof navigator !== "undefined" ? (navigator.connection || navigator.mozConnection || navigator.webkitConnection) : null;
  #|     if (c && typeof c.addEventListener === "function") c.addEventListener("change", h);
  #|     return () => {
  #|       try {
  #|         window.removeEventListener("online", h);
  #|         window.removeEventListener("offline", h);
  #|         if (c && typeof c.removeEventListener === "function") c.removeEventListener("change", h);
  #|       } catch {}
  #|     };
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
fn read_browser_network_status() -> @caps_power.NetworkStatus {
  let online = js_web_navigator_online()
  if !online {
    return @caps_power.NetworkStatus::new(online=false, kind=Offline)
  }
  let parts : Array[String] = []
  for p in js_web_connection_info_csv().split(",") {
    parts.push(p.to_owned())
  }
  let kind_str = if parts.length() > 0 { parts[0] } else { "other" }
  let metered = parts.length() > 1 && parts[1] == "1"
  let constrained = parts.length() > 2 && parts[2] == "1"
  let kind : @caps_power.NetworkKind = match kind_str {
    "wifi" => Wifi
    "cellular" | "2g" | "3g" | "4g" | "slow-2g" => Cellular
    "ethernet" => Ethernet
    "none" => Offline
    _ => Other
  }
  @caps_power.NetworkStatus::new(online~, kind~, metered~, constrained~)
}

///|
pub struct WebPowerDriver {
  priv mut battery_state : @caps_power.BatteryState
  priv mut display_wake_requested : Bool
  priv mut wake_sentinel : @JsRuntime.Any?
  priv mut last_activity_ms : Double
  priv net_listeners : Array[(@caps_power.NetworkStatus) -> Unit]
  priv lifecycle_listeners : Array[(@caps_power.PowerLifecycleEvent) -> Unit]
  priv on_wake : () -> Unit
}

///|
pub fn WebPowerDriver::new(
  on_wake~ : () -> Unit = fn() { () },
) -> WebPowerDriver {
  let drv : WebPowerDriver = {
    battery_state: @caps_power.BatteryState::new(),
    display_wake_requested: false,
    wake_sentinel: None,
    last_activity_ms: js_web_date_now_ms(),
    net_listeners: [],
    lifecycle_listeners: [],
    on_wake,
  }
  js_web_probe_battery_async(fn(level, charging) {
    drv.battery_state = @caps_power.BatteryState::new(
      level~,
      charging~,
      low_power_mode=false,
    )
    (drv.on_wake)()
  })
  ignore(
    js_web_attach_network_listeners(fn() {
      let st = read_browser_network_status()
      for cb in drv.net_listeners {
        cb(st)
      }
      (drv.on_wake)()
    }),
  )
  drv
}

///|
pub fn WebPowerDriver::record_user_activity(self : WebPowerDriver) -> Unit {
  self.last_activity_ms = js_web_date_now_ms()
}

///|
pub fn WebPowerDriver::emit_lifecycle(
  self : WebPowerDriver,
  ev : @caps_power.PowerLifecycleEvent,
) -> Unit {
  for cb in self.lifecycle_listeners {
    cb(ev)
  }
  if ev == Resume && self.display_wake_requested && self.wake_sentinel is None {
    ignore(@caps_power.PowerDriver::set_keep_awake(self, Display, true))
  }
}

///|
pub fn WebPowerDriver::release_wake_lock(self : WebPowerDriver) -> Unit {
  self.display_wake_requested = false
  match self.wake_sentinel {
    Some(s) => js_web_release_wake_lock(s)
    None => ()
  }
  self.wake_sentinel = None
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn battery(self) {
  self.battery_state
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn thermal_state(_self) {
  @caps_power.ThermalState::Nominal
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn set_keep_awake(
  self,
  kind,
  keep,
) {
  match kind {
    System => false
    Display => {
      if !keep {
        self.release_wake_lock()
        return true
      }
      if !js_web_has_wake_lock() {
        self.display_wake_requested = false
        return false
      }
      self.display_wake_requested = true
      js_web_acquire_wake_lock(
        fn(sentinel) { self.wake_sentinel = Some(sentinel) },
        fn() { self.wake_sentinel = None },
      )
    }
  }
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn is_keep_awake(
  self,
  kind,
) {
  match kind {
    System => false
    Display => self.wake_sentinel is Some(_) || self.display_wake_requested
  }
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn network_status(
  _self,
) {
  read_browser_network_status()
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn on_network_change(
  self,
  cb,
) {
  self.net_listeners.push(cb)
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn on_lifecycle(
  self,
  cb,
) {
  self.lifecycle_listeners.push(cb)
}

///|
pub impl @caps_power.PowerDriver for WebPowerDriver with fn idle_seconds(self) {
  let diff = (js_web_date_now_ms() - self.last_activity_ms) / 1000.0
  if diff > 0.0 {
    diff
  } else {
    0.0
  }
}

// ---- WebDeviceDriver ----

///|
extern "js" fn js_web_pointer_lock_request() -> Bool =
  #| () => {
  #|   try {
  #|     if (typeof document === "undefined" || !document.documentElement || typeof document.documentElement.requestPointerLock !== "function") return false;
  #|     Promise.resolve(document.documentElement.requestPointerLock()).catch(() => {});
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_pointer_lock_exit() -> Bool =
  #| () => {
  #|   try {
  #|     if (typeof document === "undefined" || typeof document.exitPointerLock !== "function") return false;
  #|     document.exitPointerLock();
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_is_pointer_locked() -> Bool =
  #| () => {
  #|   try {
  #|     return typeof document !== "undefined" && document.pointerLockElement !== null && document.pointerLockElement !== undefined;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_screen_orientation_lock(mode : String) -> Unit =
  #| (mode) => {
  #|   try {
  #|     if (typeof screen === "undefined" || !screen.orientation) return;
  #|     if (mode === "unlock") {
  #|       if (typeof screen.orientation.unlock === "function") screen.orientation.unlock();
  #|     } else if (typeof screen.orientation.lock === "function") {
  #|       Promise.resolve(screen.orientation.lock(String(mode))).catch(() => {});
  #|     }
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_storage_estimate_async(
  on_est : (Double, Double) -> Unit,
) -> Unit =
  #| (onEst) => {
  #|   try {
  #|     if (typeof navigator === "undefined" || !navigator.storage || typeof navigator.storage.estimate !== "function") return;
  #|     Promise.resolve(navigator.storage.estimate()).then((e) => {
  #|       if (!e) return;
  #|       const quota = typeof e.quota === "number" && Number.isFinite(e.quota) ? e.quota : 0;
  #|       const usage = typeof e.usage === "number" && Number.isFinite(e.usage) ? e.usage : 0;
  #|       onEst(quota, Math.max(0, quota - usage));
  #|     }).catch(() => {});
  #|   } catch {}
  #| }

///|
extern "js" fn js_web_set_theme_color_meta(color_hex : String) -> Bool =
  #| (hex) => {
  #|   try {
  #|     if (typeof document === "undefined" || !document.head) return false;
  #|     let meta = document.querySelector('meta[name="theme-color"]');
  #|     if (!meta) {
  #|       meta = document.createElement("meta");
  #|       meta.setAttribute("name", "theme-color");
  #|       document.head.appendChild(meta);
  #|     }
  #|     meta.setAttribute("content", String(hex));
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_is_pwa_standalone() -> Bool =
  #| () => {
  #|   try {
  #|     if (typeof window !== "undefined" && typeof window.matchMedia === "function") {
  #|       return Boolean(window.matchMedia("(display-mode: standalone)").matches);
  #|     }
  #|   } catch {}
  #|   return false;
  #| }

///|
extern "js" fn js_web_user_agent() -> String =
  #| () => { try { return typeof navigator !== "undefined" && navigator.userAgent ? String(navigator.userAgent) : "web"; } catch { return "web"; } }

///|
extern "js" fn js_web_platform_model() -> String =
  #| () => { try { return typeof navigator !== "undefined" && navigator.platform ? String(navigator.platform) : "web"; } catch { return "web"; } }

///|
extern "js" fn js_web_safe_area_insets_csv() -> String =
  #| () => {
  #|   try {
  #|     if (typeof document === "undefined" || typeof getComputedStyle !== "function" || !document.documentElement) return "0,0,0,0";
  #|     const num = (s) => { const v = parseFloat(s || "0"); return Number.isFinite(v) && v > 0 ? v : 0; };
  #|     const rcs = getComputedStyle(document.documentElement);
  #|     let t = num(rcs.getPropertyValue("--app-safe-area-top"));
  #|     let r = num(rcs.getPropertyValue("--app-safe-area-right"));
  #|     let b = num(rcs.getPropertyValue("--app-safe-area-bottom"));
  #|     let l = num(rcs.getPropertyValue("--app-safe-area-left"));
  #|     if (document.body && typeof document.createElement === "function") {
  #|       let probe = typeof document.querySelector === "function" ? document.querySelector('[data-host-safe-area-probe="1"]') : null;
  #|       if (!probe) {
  #|         probe = document.createElement("div");
  #|         if (probe && probe.setAttribute) {
  #|           probe.setAttribute("data-host-safe-area-probe", "1");
  #|           probe.setAttribute("aria-hidden", "true");
  #|           probe.style.cssText = "position:fixed;top:0;left:0;width:0;height:0;visibility:hidden;pointer-events:none;padding-top:var(--app-safe-area-top,env(safe-area-inset-top,0px));padding-right:var(--app-safe-area-right,env(safe-area-inset-right,0px));padding-bottom:var(--app-safe-area-bottom,env(safe-area-inset-bottom,0px));padding-left:var(--app-safe-area-left,env(safe-area-inset-left,0px));";
  #|           document.body.appendChild(probe);
  #|         }
  #|       }
  #|       if (probe) {
  #|         const pcs = getComputedStyle(probe);
  #|         t = Math.max(t, num(pcs.paddingTop));
  #|         r = Math.max(r, num(pcs.paddingRight));
  #|         b = Math.max(b, num(pcs.paddingBottom));
  #|         l = Math.max(l, num(pcs.paddingLeft));
  #|       }
  #|     }
  #|     return `${t},${r},${b},${l}`;
  #|   } catch {
  #|     return "0,0,0,0";
  #|   }
  #| }

///|
pub struct WebDeviceDriver {
  priv mut disk : @caps_device.DiskSpaceInfo
  priv mut bars : @caps_device.SystemBarsSpec
  priv orientation_stack : @caps_device.OrientationLockStack
}

///|
pub fn WebDeviceDriver::new() -> WebDeviceDriver {
  let drv : WebDeviceDriver = {
    disk: @caps_device.DiskSpaceInfo::new(
      total_bytes=0L,
      available_bytes=0L,
      opportunistic_bytes=0L,
    ),
    bars: @caps_device.SystemBarsSpec::default(),
    orientation_stack: @caps_device.OrientationLockStack::new(),
  }
  js_web_storage_estimate_async(fn(quota, avail) {
    drv.disk = @caps_device.DiskSpaceInfo::new(
      total_bytes=quota.to_int64(),
      available_bytes=avail.to_int64(),
      opportunistic_bytes=0L,
    )
  })
  drv
}

///|
fn orientation_lock_to_web_mode(lock : @caps_device.OrientationLock) -> String {
  match lock {
    Unspecified | All => "unlock"
    Portrait => "portrait-primary"
    PortraitUpsideDown => "portrait-secondary"
    Landscape => "landscape"
    LandscapeLeft => "landscape-primary"
    LandscapeRight => "landscape-secondary"
  }
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn supports_alternate_icons(
  _self,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn current_app_icon(
  _self,
) {
  None
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn set_app_icon(
  _self,
  _name,
) {
  Err("caps-web: alternate app icons are unsupported in browsers")
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn brightness(_self) {
  1.0
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn set_brightness(
  _self,
  _level,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn capture_screen_png(
  _self,
  _target,
) {
  Err(
    "caps-web: synchronous screen capture is unsupported in browsers (requires async getDisplayMedia user gesture)",
  )
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn push_orientation_lock(
  self,
  scope,
  lock,
) {
  let eff = self.orientation_stack.push(scope, lock)
  js_web_screen_orientation_lock(orientation_lock_to_web_mode(eff))
  eff
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn pop_orientation_lock(
  self,
  scope,
) {
  let eff = self.orientation_stack.pop(scope)
  js_web_screen_orientation_lock(orientation_lock_to_web_mode(eff))
  eff
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn effective_orientation_lock(
  self,
) {
  self.orientation_stack.effective()
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn set_deferred_system_gestures(
  _self,
  _edges,
  _rects,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn set_pointer_lock(
  _self,
  locked,
) {
  if locked {
    js_web_pointer_lock_request()
  } else {
    js_web_pointer_lock_exit()
  }
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn is_pointer_locked(
  _self,
) {
  js_web_is_pointer_locked()
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn install_provenance(
  _self,
) {
  let installer : String? = if js_web_is_pwa_standalone() {
    Some("pwa-standalone")
  } else {
    None
  }
  @caps_device.InstallProvenance::new(source=Web, installer_package=installer)
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn disk_space(self) {
  self.disk
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn device_identity(
  _self,
) {
  @caps_device.DeviceIdentity::new(
    device_name="Browser",
    device_model=js_web_platform_model(),
    os_version=js_web_user_agent(),
  )
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn open_app_settings(
  _self,
) {
  false
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn set_system_bars(
  self,
  spec,
) {
  self.bars = spec
  match spec.status_bar_color_hex {
    Some(hex) if hex != "" => js_web_set_theme_color_meta(hex)
    _ => false
  }
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn system_bars(self) {
  self.bars
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn form_factor(
  _self,
) {
  @caps_device.DeviceFormFactor::Web
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn safe_area_insets(
  _self,
) {
  let parts : Array[Double] = []
  for p in js_web_safe_area_insets_csv().split(",") {
    let parsed = @json.parse(p.to_owned()) catch { _ => Json::number(0.0) }
    match parsed {
      Number(n, ..) if n > 0.0 => parts.push(n)
      _ => parts.push(0.0)
    }
  }
  if parts.length() == 4 {
    @caps_device.SafeAreaInsets::new(
      top=parts[0],
      right=parts[1],
      bottom=parts[2],
      left=parts[3],
    )
  } else {
    @caps_device.SafeAreaInsets::zero()
  }
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn fold_info(_self) {
  @caps_device.FoldFeatureInfo::flat()
}

///|
pub impl @caps_device.DeviceDriver for WebDeviceDriver with fn ambient_state(
  _self,
) {
  @caps_device.AmbientDisplayState::inactive()
}
