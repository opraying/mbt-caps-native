///|
/// Platform implementation of `opraying/caps/NetProxy` (MacosNetProxyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct MacosNetProxyDriver {
  priv _unused : Int32
}

///|
pub fn MacosNetProxyDriver::new() -> MacosNetProxyDriver {
  { _unused: 0, }
}

///|
pub impl @caps_netproxy.ProxyResolverDriver for MacosNetProxyDriver with fn resolve_os_proxy(
  _self,
  target_url,
) {
  let scheme_key = if target_url.has_prefix("https://") {
    "HTTPS_PROXY"
  } else {
    "HTTP_PROXY"
  }
  match @env.get_env_var(scheme_key) {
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
        source: "macos-env",
      }
    _ => @caps_netproxy.ProxyConfig::direct(source="macos-os")
  }
}

///|
/// macOS DNS-SD Bonjour service discovery host.
