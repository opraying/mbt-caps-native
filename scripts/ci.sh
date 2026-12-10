#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${REPO_ROOT}/scripts/setup-env.sh"
cd "${REPO_ROOT}"

./scripts/check-fmt.sh

echo "==> [check] native"
moon check --deny-warn --target native

echo "==> [check] js"
moon check --deny-warn --target js

case "$(uname -s)" in
  Darwin)
    echo "==> [test] native (Apple)"
    moon test --target native -p opraying/caps-native/CapsApple -p opraying/caps-native/CapsMacos -p opraying/caps-native/CapsIos
    ;;
  Linux)
    echo "==> [test] native (Linux)"
    moon test --target native -p opraying/caps-native/CapsLinux
    ;;
esac

echo "==> [test] js (CapsWeb)"
moon test --target js -p opraying/caps-native/CapsWeb

echo "caps-native ci: PASS"
