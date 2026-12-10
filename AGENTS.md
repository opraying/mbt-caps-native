# opraying/caps-native — agent notes

- One package per platform. Only `CapsApple` is shared (by the Apple packages).
- Depend on `opraying/caps` and platform bindings only. No UI framework, no JS
  engine. Views belong to ui-host plugins.
- No app or product names in identifiers, keys, env vars or fixtures.
- Run `./scripts/ci.sh` before publishing; publish to the local registry only.
