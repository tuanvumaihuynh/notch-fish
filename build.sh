#!/bin/bash
# Build NotchFish and package it into build/NotchFish.app
#   ./build.sh          release build + bundle
#   ./build.sh run      ...and (re)launch it
#   ./build.sh debug    debug build (enables DEBUG menu items)
#   ./build.sh dist     universal (arm64+x86_64) release build + build/NotchFish-<version>.zip to share
set -euo pipefail
cd "$(dirname "$0")"

CONFIG=release
# Version lives in VERSION (major.minor.patch); the build number counts commits so it only grows.
VERSION=${NOTCHFISH_VERSION:-$(tr -d '[:space:]' < VERSION)}
BUILD_NUMBER=${NOTCHFISH_BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}
# Sparkle: updates are read from the latest GitHub release's appcast and must be signed
# with the private key matching this public key.
SPARKLE_PUBLIC_KEY=${SPARKLE_PUBLIC_KEY:-$(tr -d '[:space:]' < sparkle-public-key.txt 2>/dev/null || true)}
SPARKLE_FEED_URL=${SPARKLE_FEED_URL:-https://github.com/tuanvumaihuynh/notch-fish/releases/latest/download/appcast.xml}
[[ "${1:-}" == "debug" || "${2:-}" == "debug" ]] && CONFIG=debug

ARCHS=()
[[ "${1:-}" == "dist" ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"}
BIN="$(swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)/NotchFish"

APP=build/NotchFish.app
mkdir -p build
# Icon (regenerated only when the script changes)
ICNS=build/AppIcon.icns
if [[ ! -f "$ICNS" || scripts/make_icon.swift -nt "$ICNS" ]]; then
  rm -rf build/AppIcon.iconset
  swift scripts/make_icon.swift build/AppIcon.iconset >/dev/null
  iconutil -c icns build/AppIcon.iconset -o "$ICNS"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/NotchFish"
# Sparkle.framework (universal) next to the binary; the binary's rpath points here.
SPARKLE_FW=$(find .build/artifacts -path "*macos-arm64_x86_64/Sparkle.framework" -maxdepth 6 | head -1)
ditto "$SPARKLE_FW" "$APP/Contents/Frameworks/Sparkle.framework"
# Game assets (skins art, audio) → Contents/Resources (loaded via Bundle.main; see Assets.swift)
mkdir -p "$APP/Contents/Resources"
rsync -a --delete --exclude "preview.png" Sources/NotchFish/Resources/ "$APP/Contents/Resources/Game/"
cp "$ICNS" "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>NotchFish</string>
  <key>CFBundleDisplayName</key><string>NotchFish</string>
  <key>CFBundleIdentifier</key><string>dev.personal.notchfish</string>
  <key>CFBundleExecutable</key><string>NotchFish</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>SUFeedURL</key><string>$SPARKLE_FEED_URL</string>
  <key>SUPublicEDKey</key><string>$SPARKLE_PUBLIC_KEY</string>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUAutomaticallyUpdate</key><false/>
  <key>SUScheduledCheckInterval</key><integer>86400</integer>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSSupportsAutomaticTermination</key><false/>
  <key>NSSupportsSuddenTermination</key><false/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
# Ad-hoc signature, inside-out (no hardened runtime: its library validation would refuse
# the embedded Sparkle framework, since ad-hoc code has no Team ID).
codesign --force --deep -s - "$APP/Contents/Frameworks/Sparkle.framework" >/dev/null
codesign --force -s - "$APP" >/dev/null
echo "Built $APP ($CONFIG)"

if [[ "${1:-}" == "dist" ]]; then
  VER=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
  ZIP="build/NotchFish-$VER.zip"
  rm -f "$ZIP"
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
  echo "Packaged $ZIP ($(du -h "$ZIP" | cut -f1))"
fi

if [[ "${1:-}" == "run" || "${2:-}" == "run" ]]; then
  pkill -x NotchFish 2>/dev/null || true
  sleep 0.5
  open "$APP"
fi
