#!/bin/bash
set -euo pipefail
arch="$(uname -m)"
if [[ -n "${2:-}" && "$arch" != "$2" ]]; then
  echo "Expected $2 runner, found $arch" >&2
  exit 1
fi
echo "Testing macOS package on $arch"
shasum -a 256 "$1"
work="$(mktemp -d)"
pid=
cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT
ditto -x -k "$1" "$work"
app="$work/WheekKeys.app"
exe="$app/Contents/MacOS/WheekKeys"
test -x "$exe"
lipo "$exe" -verify_arch arm64 x86_64
codesign --verify --deep --strict --verbose=2 "$app"
assets="$(dirname "$0")/../assets"
resources="$app/Contents/Resources"
for source in "$assets"/{avatar.png,qq-group.png,keyboard-layout.txt,cursor-roles.txt} "$assets"/pixel/{*.png,doze.txt,coats/*.png}; do
  cmp "$source" "$resources/${source##*/}"
done
for source in "$assets"/drawn/*.png; do
  cmp "$source" "$resources/drawn-${source##*/}"
done
for source in "$assets"/cursors/*/*.{png,ani}; do
  theme="${source%/*}"
  cmp "$source" "$resources/cursor-${theme##*/}-${source##*/}"
done
"$exe" --smoke-test macos-frame.png --update-package "$1" --peer-cases "$(dirname "$0")/../tools/fixtures/room-peer-cases.txt"
"$exe" >"$work/startup.log" 2>&1 &
pid=$!
sleep 5
if ! kill -0 "$pid" 2>/dev/null; then
  cat "$work/startup.log"
  exit 1
fi
echo "WheekKeys.app started on $arch and is still running after 5 seconds."
