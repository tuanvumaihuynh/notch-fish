#!/bin/bash
# Starts a release: bumps VERSION, commits, tags v<version> and pushes. The Release workflow
# (.github/workflows/release.yaml) builds, smoke-tests, signs the appcast and drafts the GitHub release.
#
#   scripts/release.sh 0.3.1
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?usage: scripts/release.sh <major.minor.patch>}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must be major.minor.patch" >&2; exit 2; }
[[ -z "$(git status --porcelain)" ]] || { echo "commit your changes first" >&2; exit 1; }
git rev-parse -q --verify "refs/tags/v$version" >/dev/null && { echo "tag v$version already exists" >&2; exit 1; }

if [[ "$(tr -d '[:space:]' < VERSION)" != "$version" ]]; then
  echo "$version" > VERSION
  git commit -qm "Release $version" VERSION
fi
git tag -a "v$version" -m "NotchFish $version"
git push origin HEAD "v$version"
echo "pushed v$version: the Release workflow will draft the GitHub release"
