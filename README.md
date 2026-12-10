# opraying/caps-native

Platform drivers for [`opraying/caps`](https://github.com/opraying/mbt-caps).
Each package implements the capability driver traits over one platform's APIs
and exposes a `*_cap_bundle(...)` factory that returns a `CapBundle`.

| Package | Platform | Bindings |
| --- | --- | --- |
| `CapsApple` | shared Apple helpers | `opraying/objc2` |
| `CapsMacos` | macOS | `opraying/objc2` (AppKit, ...) |
| `CapsIos` | iOS | `opraying/objc2` (UIKit, ...) |
| `CapsTvos` | tvOS | `opraying/objc2` (UIKit, TVUIKit, ...) |
| `CapsWatchos` | watchOS | `opraying/objc2` (WatchKit, WatchConnectivity, ...) |
| `CapsVisionos` | visionOS | `opraying/objc2` (UIKit, LocalAuthentication, ...) |
| `CapsAndroid` | Android | `opraying/jni` |
| `CapsLinux` | Linux | `opraying/linux` (GTK, GLib, portals) |
| `CapsWindows` | Windows | `opraying/win32` |
| `CapsWeb` | browser | `opraying/js` |

The packages do not depend on a UI framework. The app's glue picks the
package for its platform, builds the bundle and mounts it.

## Development

```sh
source scripts/setup-env.sh
./scripts/ci.sh
```

On macOS CI runs the Apple tests and the browser tests; Linux runs the Linux
tests. Android and Windows packages are type-checked only.
