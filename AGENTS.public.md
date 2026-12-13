# opraying/caps-native — Consumer Guide

## Architecture

`opraying/caps-native` implements `opraying/caps` driver traits against native platform SDKs and W3C browser APIs. Each platform package exports a `*_cap_bundle(...)` factory that produces an `@CapBundle.NativeCapBundle` ready to install via `@CapBundle.set_cap_bundle` or pass into `opraying/caps-hermes`.

## Packages

- Shared Apple (`native`): `CapsApple` (common `objc2` drivers and helpers).
- Desktop & XR (`native`): `CapsMacos` (`macos_cap_bundle`), `CapsLinux` (`linux_cap_bundle`), `CapsWindows` (`windows_cap_bundle`), `CapsVisionos` (`visionos_cap_bundle`).
- Mobile & TV/Watch (`native`): `CapsIos` (`ios_cap_bundle`), `CapsTvos` (`tvos_cap_bundle`), `CapsWatchos` (`watchos_cap_bundle`), `CapsAndroid` (`android_cap_bundle`).
- Browser (`js`): `CapsWeb` (`web_cap_bundle`, `WebIndexedDbStore`, `WebEncryptedSecretStore`).

## Common Usage Patterns

```moonbit
// Select the bundle in a platform-specific entrypoint and activate it
let bundle = @CapsVisionos.visionos_cap_bundle(headless=true, app_id="example.app")
@CapBundle.set_cap_bundle(bundle)
// App code uses @CapBundle.* or @Caps* hosts, then resets on teardown:
@CapBundle.reset_cap_bundle()
```

```moonbit
// Browser entrypoint (`--target js` with CapsWeb)
let bundle = @CapsWeb.web_cap_bundle(core=core_hooks, headless=false)
@CapBundle.set_cap_bundle(bundle)
```

- Pass `headless=true` in automated tests without a window server or browser DOM, and `headless=false` (default) in live app shells.

## Consumer Invariants & Pitfalls

- **Match target & OS**: only import `CapsWeb` in `supported_targets = "js"` packages, and only link OS packages (`CapsMacos`, `CapsLinux`, `CapsWindows`, `CapsAndroid`, etc.) on their respective native toolchains.
- **No fake success in live mode**: `headless=false` never substitutes `Memory*Driver` for missing OS permissions/hardware; handle `Result::Err` or unsupported capabilities explicitly.
- **Keep capability code target-neutral**: shared app code should depend on `opraying/caps` (`CapBundle` / capability traits), leaving `opraying/caps-native` only in platform entrypoints.
