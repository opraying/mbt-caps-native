///|
/// Platform implementation of `opraying/caps/NetProxy` (LinuxNetProxyDriver).
/// Wired into `NativeCapBundle` by `cap_bundle.mbt`.
pub struct LinuxNetProxyDriver {
  headless : Bool
}

///|
pub fn LinuxNetProxyDriver::new(
  headless~ : Bool = false,
) -> LinuxNetProxyDriver {
  { headless, }
}

///|
pub impl @caps_netproxy.ProxyResolverDriver for LinuxNetProxyDriver with fn resolve_os_proxy(
  self,
  target_url,
) {
  if !self.headless {
    let res = @Gio.ProxyResolver::get_default()
    if res.is_supported() {
      try {
        let proxies = res.lookup(target_url)
        if proxies.length() > 0 && proxies[0] != "direct://" {
          let u = proxies[0]
          return {
            scheme: if u.has_prefix("socks") {
              Socks5
            } else if u.has_prefix("https") {
              Https
            } else {
              Http
            },
            url: Some(u),
            source: "gio-proxy-resolver",
          }
        }
      } catch {
        _ => ()
      }
    }
  }
  @caps_netproxy.ProxyConfig::direct(source="linux-os")
}

///|
