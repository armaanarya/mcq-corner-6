#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
xcrun swiftc -swift-version 5 -module-cache-path "$stage/cache" \
    "$project/Sources/ShortcutBinding.swift" "$project/Sources/Shortcut.swift" \
    "$project/Tests/ShortcutTests.swift" -o "$stage/check"
"$stage/check"
