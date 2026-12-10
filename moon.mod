// Platform drivers for opraying/caps: Apple (shared), macOS, iOS, Android,
// Linux, Windows and the browser. Each package builds a CapBundle from the
// platform APIs; app glue decides which one to mount.

name = "opraying/caps-native"

version = "0.1.2"

repository = "https://github.com/opraying/mbt-caps-native"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "capabilities",
  "macos",
  "ios",
  "android",
  "linux",
  "windows",
  "watchos",
  "tvos",
  "visionos",
  "browser",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Platform drivers for opraying/caps over objc2 (macOS, iOS, tvOS, watchOS, visionOS), JNI (Android), GTK/GLib (Linux), Win32 and browser APIs, each producing a CapBundle."

import {
  "opraying/caps@0.1.1",
  "opraying/jni@0.1.13",
  "opraying/js@0.2.2",
  "opraying/linux@0.1.12",
  "opraying/objc2@0.9.3",
  "opraying/webaudio@0.5.12",
  "opraying/win32@0.1.19",
}
