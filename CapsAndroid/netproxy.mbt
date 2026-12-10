///|
/// Platform implementation of `opraying/caps/NetProxy` (AndroidProxyResolverDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct AndroidProxyResolverDriver {
  headless : Bool
}

///|
pub fn AndroidProxyResolverDriver::new(
  headless~ : Bool = false,
) -> AndroidProxyResolverDriver {
  { headless, }
}

///|
pub impl @caps_netproxy.ProxyResolverDriver for AndroidProxyResolverDriver with fn resolve_os_proxy(
  self,
  target_url,
) {
  if self.headless || !@JniRuntime.is_android() {
    return @caps_netproxy.ProxyConfig::direct(source="host")
  }
  let is_https = target_url.has_prefix("https://") ||
    target_url.has_prefix("wss://")
  let host_key = if is_https { "https.proxyHost" } else { "http.proxyHost" }
  let port_key = if is_https { "https.proxyPort" } else { "http.proxyPort" }
  let host_opt = match @JavaLang.System::get_property(host_key) {
    Some(h) if h != "" => Some(h)
    _ => @JavaLang.System::get_property("http.proxyHost")
  }
  match host_opt {
    Some(host) if host != "" => {
      let port = match @JavaLang.System::get_property(port_key) {
        Some(p) if p != "" => p
        _ =>
          match @JavaLang.System::get_property("http.proxyPort") {
            Some(p) if p != "" => p
            _ => if is_https { "443" } else { "8080" }
          }
      }
      {
        scheme: if is_https {
          @caps_netproxy.ProxyScheme::Https
        } else {
          @caps_netproxy.ProxyScheme::Http
        },
        url: Some("http://\{host}:\{port}"),
        source: "android-system-properties",
      }
    }
    _ => @caps_netproxy.ProxyConfig::direct(source="android")
  }
}

///|
/// Android Camera2 driver over `@AndroidHardwareCamera2.CameraManager`
/// with deterministic `MemoryCameraDriver` fallback on non-Android hosts.
