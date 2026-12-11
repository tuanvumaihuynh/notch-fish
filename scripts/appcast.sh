#!/bin/bash
# Signs build/NotchFish-<version>.zip with the Sparkle EdDSA key and writes build/appcast.xml.
#
#   scripts/appcast.sh 0.3.0
#
# The private key (32-byte Ed25519 seed, base64) comes from $SPARKLE_PRIVATE_KEY (CI secret),
# else from the login Keychain item "notchfish-sparkle-ed25519".
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?usage: scripts/appcast.sh <major.minor.patch>}
zip="build/NotchFish-$version.zip"
[[ -f "$zip" ]] || { echo "no $zip: run ./build.sh dist first" >&2; exit 1; }

key=${SPARKLE_PRIVATE_KEY:-$(security find-generic-password -s notchfish-sparkle-ed25519 -w 2>/dev/null || true)}
key=$(printf '%s' "$key" | tr -d '[:space:]')
[[ -n "$key" ]] || { echo "no Sparkle private key (SPARKLE_PRIVATE_KEY or Keychain)" >&2; exit 1; }

gen=$(find .build/artifacts -path "*Sparkle/bin/generate_appcast" | head -1)
[[ -x "$gen" ]] || { echo "no generate_appcast: run swift package resolve" >&2; exit 1; }

repo=${GITHUB_REPOSITORY:-tuanvumaihuynh/notch-fish}
staging=$(mktemp -d); trap 'rm -rf "$staging"' EXIT
cp "$zip" "$staging/"
printf '%s\n' "$key" | "$gen" --ed-key-file - \
  --download-url-prefix "https://github.com/$repo/releases/download/v$version/" \
  --link "https://github.com/$repo/releases/tag/v$version" \
  -o "$staging/appcast.xml" "$staging"
grep -q 'sparkle:edSignature="' "$staging/appcast.xml" || { echo "appcast is not signed" >&2; exit 1; }
cp "$staging/appcast.xml" build/appcast.xml
echo "wrote build/appcast.xml"
