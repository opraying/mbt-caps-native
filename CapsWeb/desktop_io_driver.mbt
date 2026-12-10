///|
/// Pure-MoonBit Web `SubtleCrypto` (`globalThis.crypto.getRandomValues` with
/// Node/SSR `MemoryCryptoDriver` fallback), Web `Notification` driver, and
/// browser dialog / DnD host constructors.

///|
extern "js" fn js_web_get_random_values(len : Int32) -> Bytes =
  #| (len) => {
  #|   try {
  #|     const c = typeof globalThis !== "undefined" ? globalThis.crypto : null;
  #|     if (!c || typeof c.getRandomValues !== "function") return new Uint8Array(0);
  #|     const out = new Uint8Array(len | 0);
  #|     c.getRandomValues(out);
  #|     return out instanceof Uint8Array ? out : new Uint8Array(0);
  #|   } catch {
  #|     return new Uint8Array(0);
  #|   }
  #| }

///|
extern "js" fn js_web_notify_show(
  title : String,
  body : String,
  silent : Bool,
) -> Bool =
  #| (title, body, silent) => {
  #|   try {
  #|     if (typeof globalThis === "undefined") return false;
  #|     const N = globalThis.Notification;
  #|     if (typeof N !== "function" || N.permission !== "granted") return false;
  #|     new N(title, { body, silent: Boolean(silent) });
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
pub struct WebCryptoDriver {
  headless : Bool
  fallback : @caps_crypto.MemoryCryptoDriver
}

///|
pub fn WebCryptoDriver::new(headless~ : Bool = false) -> WebCryptoDriver {
  { headless, fallback: @caps_crypto.MemoryCryptoDriver::new(), }
}

///|
pub extend WebCryptoDriver with @caps_crypto.CryptoDriver::{fill_random}

///|
pub impl @caps_crypto.CryptoDriver for WebCryptoDriver with fn fill_random(
  self,
  len,
) {
  if len <= 0 {
    return b""
  }
  let b = js_web_get_random_values(len)
  if b.length() == len {
    b
  } else if self.headless {
    @caps_crypto.CryptoDriver::fill_random(self.fallback, len)
  } else {
    abort(
      "caps-web: WebCrypto CSPRNG (crypto.getRandomValues) is unavailable in non-headless mode",
    )
  }
}

///|
pub struct WebNotificationDriver {
  active : Map[String, Bool]
}

///|
pub fn WebNotificationDriver::new() -> WebNotificationDriver {
  { active: Map([]), }
}

///|
pub extend WebNotificationDriver with @caps_desktop_io.NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl @caps_desktop_io.NotificationDriver for WebNotificationDriver with fn show(
  self,
  spec,
) {
  self.active.set(spec.id, true)
  ignore(js_web_notify_show(spec.title, spec.body, spec.silent))
}

///|
pub impl @caps_desktop_io.NotificationDriver for WebNotificationDriver with fn close(
  self,
  id,
) {
  self.active.remove(id)
}

///|
pub impl @caps_desktop_io.NotificationDriver for WebNotificationDriver with fn close_all(
  self,
) {
  self.active.clear()
}

///|
pub fn new_web_crypto_session() -> @caps_crypto.CryptoSession {
  @caps_crypto.CryptoSession::new(WebCryptoDriver::new())
}

///|
pub fn new_web_dialog_host() -> @caps_desktop_io.DialogHost {
  @caps_desktop_io.DialogHost::new(@caps_desktop_io.NoopDialogDriver::new())
}

///|
pub fn new_web_notification_host() -> @caps_desktop_io.NotificationHost {
  @caps_desktop_io.NotificationHost::new(WebNotificationDriver::new())
}

///|
pub fn new_web_dnd_host() -> @caps_desktop_io.DndHost {
  @caps_desktop_io.DndHost::new()
}
