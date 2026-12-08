#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
shortcut="${MCQ_SHORTCUT:-control+shift}"
output="${1:-$project/dist}"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
stage="$(mktemp -d "$output/.mcq-build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
name='MCQ Corner 6.app'
app="$stage/$name"
target="$output/$name"

mkdir -p "$app/Contents/MacOS"
binary="$app/Contents/MacOS/MCQCorner"
xcrun swiftc -swift-version 5 -O -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$stage/cache" "$project"/Sources/*.swift -o "$binary"
label="$("$binary" --validate-shortcut "$shortcut")"
cp "$project/Sources/Info.plist" "$app/Contents/Info.plist"
/usr/bin/plutil -replace MCQShortcut -string "$label" "$app/Contents/Info.plist"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"

if [[ -e "$target" || -L "$target" ]]; then
    printf 'An app already exists at %s. Use a fresh output directory.\n' "$target" >&2
    exit 1
fi
mv "$app" "$target"
printf 'Built %s with shortcut %s\n' "$target" "$label"
