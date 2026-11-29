#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export PATH="/opt/homebrew/bin:$PATH"
export GOPATH="$ROOT/.build/go"
export GOCACHE="$ROOT/.build/go-cache"
export MACOSX_DEPLOYMENT_TARGET=13.0
export CGO_ENABLED=1
export GOARCH=arm64
export GOOS=darwin

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
  echo "Run this build on an Apple Silicon Mac." >&2
  exit 1
fi
for tool in go cmake pkg-config swift swiftc iconutil hdiutil codesign ditto; do
  command -v "$tool" >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
done
xcrun --find SetFile >/dev/null
if [[ ! -f .build/opencv/lib/pkgconfig/opencv4.pc ]]; then
  bash packaging/macos/build-opencv.sh
fi
export PKG_CONFIG_LIBDIR="$ROOT/.build/opencv/lib/pkgconfig"
export PKG_CONFIG_PATH="$PKG_CONFIG_LIBDIR"

STAGE="$ROOT/.build/dmg-stage"
APP="$STAGE/Auto Click.app"
if [[ -e "$STAGE" ]]; then
  echo "Remove the previous .build/dmg-stage directory before rebuilding." >&2
  exit 1
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Licenses" dist
cp packaging/macos/Info.plist "$APP/Contents/Info.plist"
swift -module-cache-path "$ROOT/.build/swift-cache" packaging/macos/render-icon.swift \
  "$ROOT/packaging/macos/AutoClick.svg" "$ROOT/.build/AutoClick.iconset"
iconutil -c icns "$ROOT/.build/AutoClick.iconset" -o "$APP/Contents/Resources/AutoClick.icns"
go build -tags opencvstatic -trimpath -ldflags='-s -w' -o "$APP/Contents/MacOS/auto-click" .
cat packaging/macos/Permissions.swift packaging/macos/Launcher.swift > "$ROOT/.build/Launcher.swift"
swiftc -O -target arm64-apple-macos13.0 -module-cache-path "$ROOT/.build/swift-cache" \
  "$ROOT/.build/Launcher.swift" -o "$APP/Contents/MacOS/AutoClick" \
  -framework AppKit -framework ApplicationServices -framework CoreGraphics -framework ScreenCaptureKit

# Fail rather than accidentally requiring Homebrew on recipients' Macs.
for binary in "$APP/Contents/MacOS/"*; do
  while IFS= read -r dependency; do
    case "$dependency" in
      /System/Library/*|/usr/lib/*) ;;
      *) echo "Unbundled dependency in $binary: $dependency" >&2; exit 1 ;;
    esac
  done < <(otool -L "$binary" | tail -n +2 | awk '{print $1}')
done

cp packaging/macos/READ-ME.txt "$STAGE/READ ME.txt"
cp -R img "$STAGE/Example Images"
ln -s /Applications "$STAGE/Applications"
cp .build/opencv-4.12.0/LICENSE "$APP/Contents/Resources/Licenses/OpenCV.txt"
cp -R .build/opencv/share/licenses/opencv4 "$APP/Contents/Resources/Licenses/OpenCV-installed"
cp .build/opencv-4.12.0/3rdparty/libjpeg-turbo/README.ijg \
  "$APP/Contents/Resources/Licenses/JPEG-README.ijg"
mkdir -p "$APP/Contents/Resources/Licenses/Go-runtime"
GOROOT_PATH="$(go env GOROOT)"
GO_LICENSE="$GOROOT_PATH/LICENSE"
# Homebrew moves LICENSE from libexec to the keg root.
[[ -f "$GO_LICENSE" ]] || GO_LICENSE="$(dirname "$GOROOT_PATH")/LICENSE"
cp "$GO_LICENSE" "$GOROOT_PATH/PATENTS" "$APP/Contents/Resources/Licenses/Go-runtime/"
find .build/opencv-4.12.0/3rdparty -type f \
  \( -iname '*license*' -o -iname '*copying*' -o -iname '*copyright*' -o -iname '*notice*' \) \
  | while IFS= read -r license; do
    relative="${license#.build/opencv-4.12.0/}"
    destination="$APP/Contents/Resources/Licenses/OpenCV/$relative"
    mkdir -p "$(dirname "$destination")"
    cp "$license" "$destination"
  done
# Include licenses from each Go module in the build dependency graph.
go list -tags opencvstatic -deps -f '{{with .Module}}{{.Path}} {{.Dir}}{{end}}' . \
  | sort -u | while read -r module directory; do
  [[ -d "$directory" && "$module" != auto-click ]] || continue
  destination="$APP/Contents/Resources/Licenses/Go/$module"
  for license in "$directory"/[Ll][Ii][Cc][Ee][Nn][Ss][Ee]* "$directory"/COPYING* "$directory"/NOTICE*; do
    [[ -f "$license" ]] || continue
    mkdir -p "$destination"
    cp "$license" "$destination/"
  done
done

IDENTITY="${SIGN_IDENTITY:--}"
SIGN_ARGS=(--force --sign "$IDENTITY")
if [[ "$IDENTITY" != - ]]; then
  SIGN_ARGS+=(--options runtime --timestamp)
fi
codesign "${SIGN_ARGS[@]}" "$APP/Contents/MacOS/auto-click"
codesign "${SIGN_ARGS[@]}" "$APP"
codesign --verify --deep --strict "$APP"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  if [[ "$IDENTITY" == - ]]; then
    echo "Notarization requires SIGN_IDENTITY set to a Developer ID Application identity." >&2
    exit 1
  fi
  ditto -c -k --keepParent "$APP" "$ROOT/.build/AutoClick-notarize.zip"
  xcrun notarytool submit "$ROOT/.build/AutoClick-notarize.zip" \
    --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
fi

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' packaging/macos/Info.plist)
DMG="$ROOT/dist/Auto-Click-$VERSION-apple-silicon.dmg"
WRITABLE_DMG="$ROOT/.build/AutoClick-writable.dmg"
MOUNT="$ROOT/.build/dmg-mount"
cp "$APP/Contents/Resources/AutoClick.icns" "$STAGE/.VolumeIcon.icns"
hdiutil create -volname "Auto Click" -fs HFS+ -srcfolder "$STAGE" -format UDRW -ov "$WRITABLE_DMG"
hdiutil attach -readwrite -nobrowse -mountpoint "$MOUNT" "$WRITABLE_DMG"
trap 'hdiutil detach "$MOUNT" >/dev/null 2>&1 || true' EXIT
xcrun SetFile -a C "$MOUNT"
hdiutil detach "$MOUNT"
trap - EXIT
hdiutil convert "$WRITABLE_DMG" -format UDZO -ov -o "$DMG"
# Finder's downloaded-file icon lives in metadata, unlike the mounted volume icon.
swift -module-cache-path "$ROOT/.build/swift-cache" packaging/macos/set-file-icon.swift \
  "$APP/Contents/Resources/AutoClick.icns" "$DMG"
if [[ "$IDENTITY" != - ]]; then
  codesign --force --sign "$IDENTITY" --timestamp "$DMG"
fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
fi
hdiutil verify "$DMG"
ditto -c -k --sequesterRsrc "$DMG" "$DMG.zip"
cd "$ROOT/dist"
shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256"
shasum -a 256 "$(basename "$DMG").zip" > "$(basename "$DMG").zip.sha256"
echo "Built: $DMG"
