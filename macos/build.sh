#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' macos/Info.plist)}"
version="${version#v}"
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]]; then
  echo "Invalid version: $version" >&2
  exit 1
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/WheekKeys.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist
cp macos/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $version" "$app/Contents/Info.plist"
cp assets/avatar.png assets/qq-group.png assets/pixel/*.png assets/pixel/coats/*.png assets/pixel/doze.txt "$app/Contents/Resources/"
for file in assets/drawn/*.png; do cp "$file" "$app/Contents/Resources/drawn-$(basename "$file")"; done
if [ -d assets/cursors ]; then
  for dir in assets/cursors/*/; do
    [ -d "$dir" ] || continue
    theme="$(basename "$dir")"
    for file in "$dir"*.png "$dir"*.ani; do
      [ -f "$file" ] || continue
      cp "$file" "$app/Contents/Resources/cursor-$theme-$(basename "$file")"
    done
  done
fi
cp assets/keyboard-layout.txt assets/cursor-roles.txt "$app/Contents/Resources/"
mkdir "$work/WheekKeys.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" assets/avatar.png --out "$work/WheekKeys.iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" assets/avatar.png --out "$work/WheekKeys.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$work/WheekKeys.iconset" -o "$app/Contents/Resources/WheekKeys.icns"
for arch in arm64 x86_64; do
  xcrun swiftc -import-objc-header macos/WheekArchive.h -swift-version 5 -parse-as-library -O -target "$arch-apple-macos11.0" \
    macos/main.swift macos/AnonymousKeyboardInput.swift macos/TabletInput.swift macos/PetSkin.swift \
    macos/CursorTheme.swift macos/CursorAnimation.swift macos/PetView.swift macos/PetMotion.swift \
    macos/PetSettings.swift macos/PetUpdateChecker.swift macos/MacUpdateInstaller.swift macos/FriendDesktop.swift \
    macos/DeskTodos.swift macos/TodoEditorView.swift macos/LocalPeers.swift macos/RoomTransport.swift macos/RoomMembership.swift macos/RoomDirectory.swift \
    macos/NetworkKeyCodes.swift macos/SmokeTest.swift macos/PetMotionSmokeTest.swift macos/UpdatePackageSmokeTest.swift macos/PeerProtocolSmokeTest.swift \
    -larchive -framework IOKit -framework Carbon -o "$work/WheekKeys-$arch"
done
lipo -create "$work/WheekKeys-arm64" "$work/WheekKeys-x86_64" -output "$app/Contents/MacOS/WheekKeys"
chmod 755 "$app/Contents/MacOS/WheekKeys"
codesign --force --sign - "$app"
codesign --verify --deep --strict --verbose=2 "$app"
lipo "$app/Contents/MacOS/WheekKeys" -verify_arch arm64 x86_64
rm -f dist/WheekKeys-macOS.zip
ditto -c -k --keepParent "$app" dist/WheekKeys-macOS.zip
