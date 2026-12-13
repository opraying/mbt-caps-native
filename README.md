# opraying/caps-native

Platform drivers for `opraying/caps` across Apple platforms (`CapsMacos`, `CapsIos`, `CapsTvos`, `CapsWatchos`, `CapsVisionos`, shared `CapsApple`), Android (`CapsAndroid`), Linux (`CapsLinux`), Windows (`CapsWindows`), and the browser (`CapsWeb`). Each package constructs a `NativeCapBundle` (`@CapBundle.NativeCapBundle`) over platform APIs.

- **Supported targets**: `native+js` (OS packages are `native`; `CapsWeb` is `js`-only)

## Packages

| Package | Target | Factory | Bindings |
| --- | --- | --- | --- |
| `opraying/caps-native/CapsApple` | `native` | — | Shared Apple helpers over `opraying/objc2` |
| `opraying/caps-native/CapsMacos` | `native` | `macos_cap_bundle` | `opraying/objc2` (AppKit, Foundation, StoreKit, Sqlite3, …) |
| `opraying/caps-native/CapsIos` | `native` | `ios_cap_bundle` | `opraying/objc2` (UIKit, CoreLocation, …) |
| `opraying/caps-native/CapsTvos` | `native` | `tvos_cap_bundle` | `opraying/objc2` (UIKit, TVUIKit, …) |
| `opraying/caps-native/CapsWatchos` | `native` | `watchos_cap_bundle` | `opraying/objc2` (WatchKit, WatchConnectivity, …) |
| `opraying/caps-native/CapsVisionos` | `native` | `visionos_cap_bundle` | `opraying/objc2` (UIKit, LocalAuthentication, …) |
| `opraying/caps-native/CapsAndroid` | `native` | `android_cap_bundle` | `opraying/jni` |
| `opraying/caps-native/CapsLinux` | `native` | `linux_cap_bundle` | `opraying/linux` (GTK, GLib, portals) |
| `opraying/caps-native/CapsWindows` | `native` | `windows_cap_bundle` | `opraying/win32` |
| `opraying/caps-native/CapsWeb` | `js` | `web_cap_bundle` | `opraying/js` (IndexedDB, Storage, Fetch, WebAudioBrowser, …) |

## Usage

Add to `moon.mod`:

```json
"import": {
  "opraying/caps-native": "0.1.4"
}
```

Build and install the bundle for your target platform:

```moonbit
// Example: watchOS / tvOS / visionOS headless or live bundle
let bundle = @CapsWatchos.watchos_cap_bundle(headless=true)
@CapBundle.set_cap_bundle(bundle)
```

On the browser (`CapsWeb`, `js` target):

```moonbit
let bundle = @CapsWeb.web_cap_bundle(core=core_hooks, headless=false)
@CapBundle.set_cap_bundle(bundle)
```

## Runtime Caveats

- Each platform package targets only its matching backend (`CapsWeb` requires `--target js`; OS packages require `--target native` and the host platform SDK/libraries).
- In live mode (`headless=false`), unavailable platform features use honest unsupported/unavailable drivers rather than stateful `Memory*Driver` mocks.
- `opraying/caps-native` has zero dependency on UI frameworks or JS VMs.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) and [LICENSE](LICENSE) (Apache-2.0).
