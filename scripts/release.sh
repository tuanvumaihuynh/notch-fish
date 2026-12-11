#!/bin/bash
# Cuts a release from this Mac: bumps VERSION, builds the universal zip, signs the appcast,
# tags v<version>, and publishes a GitHub release with both files. Installed apps pick it up
# through Sparkle (feed: releases/latest/download/appcast.xml).
#
#   scripts/release.sh 0.3.1 ["release notes"]
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?usage: scripts/release.sh <major.minor.patch> [notes]}
notes=${2:-"NotchFish $version"}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must be major.minor.patch" >&2; exit 2; }
[[ -z "$(git status --porcelain)" ]] || { echo "commit your changes first" >&2; exit 1; }

echo "$version" > VERSION
git commit -qm "Release $version" VERSION || true
./build.sh dist
scripts/appcast.sh "$version"
git tag -a "v$version" -m "NotchFish $version"
git push origin HEAD "v$version"
gh release create "v$version" --repo tuanvumaihuynh/notch-fish --title "NotchFish $version" --notes "$notes" \
  "build/NotchFish-$version.zip" build/appcast.xml
echo "released v$version"
