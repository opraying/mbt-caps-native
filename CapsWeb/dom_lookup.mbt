///|
/// Resolve a Mode-3 / page node by its `data-host-id` attribute.
extern "js" fn js_web_lookup_data_node_id(id : Int32) -> @JsRuntime.Any =
  #| (id) => {
  #|   try {
  #|     if (typeof document === "undefined" || !document || typeof document.querySelector !== "function") return null;
  #|     const el = document.querySelector('[data-host-id="' + String(id | 0) + '"]');
  #|     if (!el) return null;
  #|     if (typeof el.querySelector === "function") {
  #|       const inner = el.querySelector("iframe,video,canvas");
  #|       if (inner) return inner;
  #|     }
  #|     return el;
  #|   } catch {
  #|     return null;
  #|   }
  #| }

///|
pub fn web_lookup_data_node_id(id : Int32) -> @JsRuntime.Any? {
  let el = js_web_lookup_data_node_id(id)
  if @JsRuntime.is_object(el) {
    Some(el)
  } else {
    None
  }
}
