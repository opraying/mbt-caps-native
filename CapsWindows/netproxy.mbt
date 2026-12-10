///|
/// Platform implementation of `opraying/caps/NetProxy` (WindowsNetProxyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct WindowsNetProxyDriver {
  priv _unused : Int32
}

///|
pub fn WindowsNetProxyDriver::new() -> WindowsNetProxyDriver {
  { _unused: 0, }
}

///|
pub impl @caps_netproxy.ProxyResolverDriver for WindowsNetProxyDriver with fn resolve_os_proxy(
  _self,
  target_url,
) {
  let key = if target_url.has_prefix("https://") {
    "HTTPS_PROXY"
  } else {
    "HTTP_PROXY"
  }
  match @env.get_env_var(key) {
    Some(u) if u != "" =>
      {
        scheme: if u.has_prefix("socks") {
          Socks5
        } else if u.has_prefix("https") {
          Https
        } else {
          Http
        },
        url: Some(u),
        source: "win32-env",
      }
    _ => @caps_netproxy.ProxyConfig::direct(source="win32-winhttp")
  }
}

///|
