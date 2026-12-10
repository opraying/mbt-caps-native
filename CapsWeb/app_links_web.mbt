///|
/// Browser URL / `DeepLinkHost` wiring (`window.location.href` + `popstate` /
/// `hashchange`) and cross-tab `SingleInstanceDriver` using `BroadcastChannel`
/// + `localStorage` heartbeat leases.

///|
extern "js" fn js_web_location_href() -> String =
  #| () => {
  #|   try {
  #|     if (typeof window !== "undefined" && window.location && typeof window.location.href === "string") {
  #|       return window.location.href;
  #|     }
  #|   } catch {}
  #|   return "";
  #| }

///|
extern "js" fn js_web_attach_url_listeners(
  on_url : (String) -> Unit,
) -> @JsRuntime.Any =
  #| (onUrl) => {
  #|   try {
  #|     if (typeof window === "undefined" || typeof window.addEventListener !== "function") return null;
  #|     const handler = () => {
  #|       try {
  #|         const href = window.location && typeof window.location.href === "string" ? window.location.href : "";
  #|         if (href) onUrl(href);
  #|       } catch {}
  #|     };
  #|     window.addEventListener("popstate", handler);
  #|     window.addEventListener("hashchange", handler);
  #|     return () => {
  #|       try {
  #|         window.removeEventListener("popstate", handler);
  #|         window.removeEventListener("hashchange", handler);
  #|       } catch {}
  #|     };
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
extern "js" fn js_web_invoke_cleanup(fn_any : @JsRuntime.Any) -> Unit =
  #| (f) => { try { if (typeof f === "function") f(); } catch {} }

///|
/// Read the current browser `window.location.href` (returns `None` outside a browser window).
pub fn web_current_location_href() -> String? {
  let href = js_web_location_href()
  if href == "" {
    None
  } else {
    Some(href)
  }
}

///|
/// Subscribe `DeepLinkHost` to browser `popstate` and `hashchange` navigations.
pub fn attach_web_popstate_listeners(
  host : @caps_app_links.DeepLinkHost,
  on_wake~ : () -> Unit = fn() { () },
) -> () -> Unit {
  let cleanup = js_web_attach_url_listeners(fn(href) {
    host.push_url(href)
    on_wake()
  })
  fn() { js_web_invoke_cleanup(cleanup) }
}

///|
extern "js" fn js_web_bc_available() -> Bool =
  #| () => typeof BroadcastChannel === "function"

///|
extern "js" fn js_web_date_now_ms() -> Double =
  #| () => Date.now()

///|
extern "js" fn js_web_random_tab_id() -> String =
  #| () => {
  #|   try {
  #|     if (typeof globalThis !== "undefined" && globalThis.crypto && typeof globalThis.crypto.randomUUID === "function") {
  #|       return globalThis.crypto.randomUUID();
  #|     }
  #|   } catch {}
  #|   return "tab-" + String(Date.now()) + "-" + String(Math.floor(Math.random() * 1e9));
  #| }

///|
extern "js" fn js_web_bc_open(
  channel_name : String,
  on_msg : (String) -> Unit,
) -> @JsRuntime.Any =
  #| (name, onMsg) => {
  #|   try {
  #|     if (typeof BroadcastChannel !== "function") return null;
  #|     const bc = new BroadcastChannel(String(name));
  #|     bc.onmessage = (ev) => {
  #|       try {
  #|         if (ev && typeof ev.data === "string") onMsg(ev.data);
  #|       } catch {}
  #|     };
  #|     return bc;
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
extern "js" fn js_web_bc_post(
  channel_name : String,
  payload_json : String,
) -> Bool =
  #| (name, payload) => {
  #|   try {
  #|     if (typeof BroadcastChannel !== "function") return false;
  #|     const bc = new BroadcastChannel(String(name));
  #|     bc.postMessage(String(payload));
  #|     bc.close();
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_web_bc_close(bc : @JsRuntime.Any) -> Unit =
  #| (bc) => { try { if (bc && typeof bc.close === "function") bc.close(); } catch {} }

///|
extern "js" fn js_web_start_heartbeat(
  interval_ms : Int32,
  cb : () -> Unit,
) -> @JsRuntime.Any =
  #| (ms, cb) => {
  #|   try {
  #|     if (typeof setInterval !== "function") return null;
  #|     const id = setInterval(() => { try { cb(); } catch {} }, ms | 0);
  #|     return () => { try { clearInterval(id); } catch {} };
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
/// Cross-tab `SingleInstanceDriver` using `BroadcastChannel` + `localStorage`
/// heartbeat lease (`10s` TTL). Fails honestly when neither `BroadcastChannel`
/// nor `localStorage` is available.
pub struct WebSingleInstanceDriver {
  priv tab_id : String
  priv channels : Map[String, @JsRuntime.Any]
  priv heartbeats : Map[String, @JsRuntime.Any]
  priv mut on_second_instance : ((@caps_app_links.SecondInstancePayload) -> Unit)?
}

///|
pub fn WebSingleInstanceDriver::new() -> WebSingleInstanceDriver {
  {
    tab_id: js_web_random_tab_id(),
    channels: Map([]),
    heartbeats: Map([]),
    on_second_instance: None,
  }
}

///|
pub fn WebSingleInstanceDriver::set_second_instance_handler(
  self : WebSingleInstanceDriver,
  cb : (@caps_app_links.SecondInstancePayload) -> Unit,
) -> Unit {
  self.on_second_instance = Some(cb)
}

///|
fn single_lock_key(app_id : String) -> String {
  "app:single_lock:\{app_id}"
}

///|
fn single_channel_name(app_id : String) -> String {
  "app:single_instance:\{app_id}"
}

///|
fn parse_lease_owner_ts(raw : String) -> (String, Double)? {
  match raw.find("|") {
    Some(idx) => {
      let owner = raw[:idx].to_owned()
      let ts_str = raw[idx + 1:].to_owned()
      let parsed = @json.parse(ts_str) catch { _ => return None }
      match parsed {
        Number(n, ..) => Some((owner, n))
        _ => None
      }
    }
    None => None
  }
}

///|
fn decode_second_instance_json(
  raw : String,
) -> @caps_app_links.SecondInstancePayload? {
  let parsed = @json.parse(raw) catch { _ => return None }
  match parsed {
    Object(obj) => {
      let args : Array[String] = []
      match obj.get("args") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              String(s) => args.push(s)
              _ => ()
            }
          }
        _ => ()
      }
      let cwd = match obj.get("cwd") {
        Some(String(s)) => s
        _ => ""
      }
      let activation_token = match obj.get("activationToken") {
        Some(String(s)) if s != "" => Some(s)
        _ => None
      }
      Some({ args, cwd, activation_token, })
    }
    _ => None
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WebSingleInstanceDriver with fn try_acquire_lock(
  self,
  app_id,
) {
  if !web_has_local_storage() && !js_web_bc_available() {
    return false
  }
  let now = js_web_date_now_ms()
  let key = single_lock_key(app_id)
  if web_has_local_storage() {
    match @Storage.safe_storage_get(key) {
      Some(existing) =>
        match parse_lease_owner_ts(existing) {
          Some((owner, ts)) if owner != self.tab_id && now - ts < 10000.0 =>
            return false
          _ => ()
        }
      None => ()
    }
    @Storage.safe_storage_set(key, "\{self.tab_id}|\{now}")
  }
  if js_web_bc_available() && !self.channels.contains(app_id) {
    let bc = js_web_bc_open(single_channel_name(app_id), fn(raw) {
      match decode_second_instance_json(raw) {
        Some(payload) =>
          match self.on_second_instance {
            Some(cb) => cb(payload)
            None => ()
          }
        None => ()
      }
    })
    if @JsRuntime.is_object(bc) {
      self.channels.set(app_id, bc)
    }
  }
  if web_has_local_storage() && !self.heartbeats.contains(app_id) {
    let tab_id = self.tab_id
    let stop = js_web_start_heartbeat(3000, fn() {
      @Storage.safe_storage_set(key, "\{tab_id}|\{js_web_date_now_ms()}")
    })
    self.heartbeats.set(app_id, stop)
  }
  true
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WebSingleInstanceDriver with fn send_to_primary(
  _self,
  app_id,
  payload,
) {
  if !js_web_bc_available() {
    return Err(
      "caps-web: BroadcastChannel is unavailable for cross-tab single-instance handoff",
    )
  }
  let obj : Map[String, Json] = {
    "args": Json::array(payload.args.map(Json::string)),
    "cwd": Json::string(payload.cwd),
  }
  match payload.activation_token {
    Some(tok) => obj["activationToken"] = Json::string(tok)
    None => ()
  }
  if js_web_bc_post(single_channel_name(app_id), Json::object(obj).stringify()) {
    Ok(())
  } else {
    Err("caps-web: failed to broadcast second-instance payload to primary tab")
  }
}

///|
pub impl @caps_app_links.SingleInstanceDriver for WebSingleInstanceDriver with fn release_lock(
  self,
  app_id,
) {
  match self.heartbeats.get(app_id) {
    Some(stop) => js_web_invoke_cleanup(stop)
    None => ()
  }
  self.heartbeats.remove(app_id)
  match self.channels.get(app_id) {
    Some(bc) => js_web_bc_close(bc)
    None => ()
  }
  self.channels.remove(app_id)
  if web_has_local_storage() {
    let key = single_lock_key(app_id)
    match @Storage.safe_storage_get(key) {
      Some(existing) =>
        match parse_lease_owner_ts(existing) {
          Some((owner, _)) if owner == self.tab_id =>
            @Storage.safe_storage_remove(key)
          _ => ()
        }
      None => ()
    }
  }
}

///|
pub fn WebSingleInstanceDriver::release_all(
  self : WebSingleInstanceDriver,
) -> Unit {
  let keys : Array[String] = []
  self.channels.each(fn(k, _v) { keys.push(k) })
  self.heartbeats.each(fn(k, _v) { if !keys.contains(k) { keys.push(k) } })
  for k in keys {
    @caps_app_links.SingleInstanceDriver::release_lock(self, k)
  }
}
