///|
/// Browser `DiagnosticsDriver` persisting uncaught JS error reports, unhandled
/// promise rejections, and PerformanceObserver `longtask` hangs into
/// `localStorage` so crash/hang diagnostics survive tab reload.

///|
extern "js" fn js_web_attach_diagnostics_hooks(
  on_error : (String, String, Double) -> Unit,
  on_hang : (Double, String, Double) -> Unit,
) -> @JsRuntime.Any =
  #| (onError, onHang) => {
  #|   try {
  #|     if (typeof window === "undefined" || typeof window.addEventListener !== "function") return null;
  #|     const errHandler = (ev) => {
  #|       try {
  #|         const msg = ev && ev.message ? String(ev.message) : "uncaught error";
  #|         const stack = ev && ev.error && ev.error.stack ? String(ev.error.stack).slice(0, 1024) : "";
  #|         onError(msg, stack, Date.now());
  #|       } catch {}
  #|     };
  #|     const rejHandler = (ev) => {
  #|       try {
  #|         const r = ev ? ev.reason : null;
  #|         const msg = r && r.message ? String(r.message) : String(r || "unhandled rejection");
  #|         const stack = r && r.stack ? String(r.stack).slice(0, 1024) : "";
  #|         onError("unhandledrejection: " + msg, stack, Date.now());
  #|       } catch {}
  #|     };
  #|     window.addEventListener("error", errHandler);
  #|     window.addEventListener("unhandledrejection", rejHandler);
  #|     let po = null;
  #|     if (typeof PerformanceObserver === "function") {
  #|       try {
  #|         po = new PerformanceObserver((list) => {
  #|           try {
  #|             for (const entry of list.getEntries()) {
  #|               const dur = typeof entry.duration === "number" ? entry.duration : 0;
  #|               if (dur >= 50) {
  #|                 onHang(dur, String(entry.name || "longtask"), Date.now());
  #|               }
  #|             }
  #|           } catch {}
  #|         });
  #|         po.observe({ entryTypes: ["longtask"] });
  #|       } catch {}
  #|     }
  #|     return () => {
  #|       try { window.removeEventListener("error", errHandler); } catch {}
  #|       try { window.removeEventListener("unhandledrejection", rejHandler); } catch {}
  #|       try { if (po) po.disconnect(); } catch {}
  #|     };
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
const WEB_DIAG_MAX_REPORTS : Int32 = 32

///|
pub struct WebDiagnosticsDriver {
  priv app_id : String
  priv exits : Array[@caps_diagnostics.ProcessExitReport]
  priv hangs : Array[@caps_diagnostics.HangReport]
  priv cleanup : @JsRuntime.Any
}

///|
fn WebDiagnosticsDriver::exits_key(self : WebDiagnosticsDriver) -> String {
  "app:diag:\{self.app_id}:exits"
}

///|
fn WebDiagnosticsDriver::hangs_key(self : WebDiagnosticsDriver) -> String {
  "app:diag:\{self.app_id}:hangs"
}

///|
fn WebDiagnosticsDriver::hydrate(self : WebDiagnosticsDriver) -> Unit {
  if !web_has_local_storage() {
    return
  }
  match @Storage.safe_storage_get(self.exits_key()) {
    Some(raw) => {
      let parsed = @json.parse(raw) catch { _ => Json::null() }
      match parsed {
        Array(xs) =>
          for x in xs {
            match @caps_diagnostics.ProcessExitReport::from_json(x) {
              Ok(rep) => self.exits.push(rep)
              Err(_) => ()
            }
          }
        _ => ()
      }
    }
    None => ()
  }
  match @Storage.safe_storage_get(self.hangs_key()) {
    Some(raw) => {
      let parsed = @json.parse(raw) catch { _ => Json::null() }
      match parsed {
        Array(xs) =>
          for x in xs {
            match @caps_diagnostics.HangReport::from_json(x) {
              Ok(rep) => self.hangs.push(rep)
              Err(_) => ()
            }
          }
        _ => ()
      }
    }
    None => ()
  }
}

///|
fn WebDiagnosticsDriver::persist_exits(self : WebDiagnosticsDriver) -> Unit {
  if !web_has_local_storage() {
    return
  }
  let arr = Json::array(self.exits.map(fn(r) { r.to_json() }))
  @Storage.safe_storage_set(self.exits_key(), arr.stringify())
}

///|
fn WebDiagnosticsDriver::persist_hangs(self : WebDiagnosticsDriver) -> Unit {
  if !web_has_local_storage() {
    return
  }
  let arr = Json::array(self.hangs.map(fn(r) { r.to_json() }))
  @Storage.safe_storage_set(self.hangs_key(), arr.stringify())
}

///|
pub fn WebDiagnosticsDriver::record_error(
  self : WebDiagnosticsDriver,
  description : String,
  stack : String,
  timestamp_ms : Int64,
) -> Unit {
  let trace : String? = if stack == "" { None } else { Some(stack) }
  let rep = @caps_diagnostics.ProcessExitReport::new(
    kind=@caps_diagnostics.ExitReasonKind::Other("js_uncaught_error"),
    timestamp_ms~,
    process_name=self.app_id,
    description~,
    trace_excerpt=trace,
  )
  self.exits.push(rep)
  while self.exits.length() > WEB_DIAG_MAX_REPORTS {
    ignore(self.exits.remove(0))
  }
  self.persist_exits()
}

///|
pub fn WebDiagnosticsDriver::record_hang(
  self : WebDiagnosticsDriver,
  duration_ms : Int64,
  stack_summary : String,
  timestamp_ms : Int64,
) -> Unit {
  let rep = @caps_diagnostics.HangReport::new(
    duration_ms~,
    thread_name="main",
    stack_summary~,
    timestamp_ms~,
  )
  self.hangs.push(rep)
  while self.hangs.length() > WEB_DIAG_MAX_REPORTS {
    ignore(self.hangs.remove(0))
  }
  self.persist_hangs()
}

///|
pub fn WebDiagnosticsDriver::new(app_id~ : String) -> WebDiagnosticsDriver {
  let drv : WebDiagnosticsDriver = {
    app_id,
    exits: [],
    hangs: [],
    cleanup: @JsRuntime.null(),
  }
  drv.hydrate()
  let clean = js_web_attach_diagnostics_hooks(
    fn(msg, stack, ts) { drv.record_error(msg, stack, ts.to_int64()) },
    fn(dur, name, ts) { drv.record_hang(dur.to_int64(), name, ts.to_int64()) },
  )
  { ..drv, cleanup: clean, }
}

///|
pub fn WebDiagnosticsDriver::dispose(self : WebDiagnosticsDriver) -> Unit {
  js_web_invoke_cleanup(self.cleanup)
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WebDiagnosticsDriver with fn last_exit_report(
  self,
) {
  let n = self.exits.length()
  if n == 0 {
    None
  } else {
    Some(self.exits[n - 1])
  }
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WebDiagnosticsDriver with fn recent_exit_reports(
  self,
  limit,
) {
  let cap = if limit <= 0 { self.exits.length() } else { limit }
  let n = self.exits.length()
  let start = if n > cap { n - cap } else { 0 }
  let out : Array[@caps_diagnostics.ProcessExitReport] = []
  for i in start..<n {
    out.push(self.exits[i])
  }
  out
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WebDiagnosticsDriver with fn recent_hang_reports(
  self,
  limit,
) {
  let cap = if limit <= 0 { self.hangs.length() } else { limit }
  let n = self.hangs.length()
  let start = if n > cap { n - cap } else { 0 }
  let out : Array[@caps_diagnostics.HangReport] = []
  for i in start..<n {
    out.push(self.hangs[i])
  }
  out
}

///|
pub impl @caps_diagnostics.DiagnosticsDriver for WebDiagnosticsDriver with fn clear_reports(
  self,
) {
  self.exits.clear()
  self.hangs.clear()
  if web_has_local_storage() {
    @Storage.safe_storage_remove(self.exits_key())
    @Storage.safe_storage_remove(self.hangs_key())
  }
}
