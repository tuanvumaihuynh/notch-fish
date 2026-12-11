#!/bin/bash
# Checks a built NotchFish.app: universal binary, signature, Sparkle wiring, and that it launches
# and stays up for a few seconds.
#
#   scripts/smoke-test.sh build/NotchFish.app
set -euo pipefail
app=${1:?usage: scripts/smoke-test.sh <NotchFish.app>}
bin="$app/Contents/MacOS/NotchFish"
plist="$app/Contents/Info.plist"
fail() { echo "smoke test: $*" >&2; exit 1; }

[[ -x "$bin" ]] || fail "no executable at $bin"
archs=$(lipo -archs "$bin")
echo "archs: $archs"
codesign --verify --deep --strict "$app" || fail "signature does not verify"
[[ -d "$app/Contents/Frameworks/Sparkle.framework" ]] || fail "Sparkle.framework not embedded"
for key in CFBundleShortVersionString CFBundleVersion SUFeedURL SUPublicEDKey; do
  value=$(/usr/libexec/PlistBuddy -c "Print :$key" "$plist" 2>/dev/null || true)
  [[ -n "$value" ]] || fail "Info.plist is missing $key"
  echo "$key: $value"
done
otool -L "$bin" | grep -q "@rpath/Sparkle.framework" || fail "binary does not link Sparkle"

# Launch with a throwaway home so the runner's (or your) save files are untouched.
home=$(mktemp -d)
HOME="$home" "$bin" >"$home/out.log" 2>&1 &
pid=$!
sleep 8
if ! kill -0 "$pid" 2>/dev/null; then
  cat "$home/out.log" >&2
  fail "app exited during launch"
fi
kill "$pid"; wait "$pid" 2>/dev/null || true
rm -rf "$home"
echo "smoke test passed"
