///|
/// Platform implementation of `opraying/caps/Hotkeys` (LinuxHotkeyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxHotkeyDriver {
  priv headless : Bool
  priv conn_provider : () -> @Gio.DBusConnection?
  priv scope_provider : () -> @LinuxRuntime.AsyncScope?
  priv wake : () -> Unit
  priv mut portal_session : @Portal.GlobalShortcutsSession?
  priv slots : Map[String, LinuxHotkeySlot]
}

///|
pub fn LinuxHotkeyDriver::new(
  headless~ : Bool = false,
  conn_provider~ : () -> @Gio.DBusConnection? = LinuxTrayDriver::default_session_bus,
  scope_provider~ : () -> @LinuxRuntime.AsyncScope? = fn() { None },
  wake~ : () -> Unit = fn() { () },
) -> LinuxHotkeyDriver {
  {
    headless,
    conn_provider,
    scope_provider,
    wake,
    portal_session: None,
    slots: Map([]),
  }
}

///|
pub fn LinuxHotkeyDriver::trigger_for(
  self : LinuxHotkeyDriver,
  id : String,
) -> String? {
  self.slots.get(id).map(fn(s) { s.trigger })
}

///|
pub async fn LinuxHotkeyDriver::sync_portal_async(
  self : LinuxHotkeyDriver,
) -> Bool {
  if self.headless || self.slots.length() == 0 {
    return false
  }
  try {
    let gs = match self.portal_session {
      Some(s) if !s.is_closed() => s
      _ => {
        let client = @Portal.PortalClient::connect_session_async()
        let s = @Portal.GlobalShortcutsSession::open(client)
        self.portal_session = Some(s)
        let slots_ref = self.slots
        let wake = self.wake
        ignore(
          s.on_activated(fn(id, _ts) {
            match slots_ref.get(id) {
              Some(slot) => {
                (slot.on_trigger)()
                wake()
              }
              None => ()
            }
          }),
        )
        s
      }
    }
    let specs : Array[@Portal.ShortcutSpec] = []
    self.slots.each(fn(_k, slot) {
      specs.push(
        @Portal.ShortcutSpec::new(
          slot.id,
          slot.id,
          preferred_trigger=slot.trigger,
        ),
      )
    })
    ignore(gs.bind(specs))
    true
  } catch {
    _ => false
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for LinuxHotkeyDriver with fn is_supported(
  self,
) {
  !self.headless
}

///|
pub impl @caps_hotkeys.HotkeyDriver for LinuxHotkeyDriver with fn register(
  self,
  id,
  accel,
  on_trigger,
) {
  if self.headless {
    return Err("global hotkeys disabled in headless mode")
  }
  let trigger = accel.to_xdg_portal_trigger(is_macos=false)
  @caps_hotkeys.HotkeyDriver::unregister(self, id)
  let mut sub : @LinuxRuntime.Subscription? = None
  match (self.conn_provider)() {
    Some(conn) => {
      let client = @Portal.PortalClient::from_connection(conn)
      let handle = match self.portal_session {
        Some(s) if !s.is_closed() => s.handle()
        _ => "/org/freedesktop/portal/desktop/session/app/hotkeys"
      }
      let local_gs = @Portal.GlobalShortcutsSession::from_handle(client, handle)
      let wake = self.wake
      sub = Some(
        local_gs.on_shortcut(id, fn(_ts) {
          on_trigger()
          wake()
        }),
      )
    }
    None => ()
  }
  self.slots.set(id, { id, trigger, on_trigger, sub, })
  match (self.scope_provider)() {
    Some(scope) =>
      scope.spawn_bg(async fn() { ignore(self.sync_portal_async()) })
    None => ()
  }
  Ok(())
}

///|
pub impl @caps_hotkeys.HotkeyDriver for LinuxHotkeyDriver with fn unregister(
  self,
  id,
) {
  match self.slots.get(id) {
    Some(slot) => {
      match slot.sub {
        Some(s) => s.cancel()
        None => ()
      }
      ignore(self.slots.remove(id))
    }
    None => ()
  }
}

///|
pub impl @caps_hotkeys.HotkeyDriver for LinuxHotkeyDriver with fn unregister_all(
  self,
) {
  self.slots.each(fn(_k, slot) {
    match slot.sub {
      Some(s) => s.cancel()
      None => ()
    }
  })
  self.slots.clear()
  match self.portal_session {
    Some(gs) => gs.close()
    None => ()
  }
  self.portal_session = None
}
