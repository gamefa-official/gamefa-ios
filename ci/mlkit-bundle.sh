#!/usr/bin/env bash
# Google's resource bundle for its on-device translation: a Swift package cannot carry it (see the package's README), so it is
# fetched into App/MLKit before `xcodegen`, the file it must be and no other.
set -euo pipefail
cd "$(dirname "$0")/.."
V=9.0.4
SUM=7b4b92ba0499a4e92e1d19f01722eb8603b04be29170532564dc2d4e52eec2d1
[ -d App/MLKit/MLKitTranslate_resource.bundle ] && exit 0
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
curl -fsSL --retry 4 -o "$T/b.zip" "https://github.com/d-date/google-mlkit-swiftpm/releases/download/$V/MLKitTranslate_resource.bundle.zip"
echo "$SUM  $T/b.zip" | shasum -a 256 -c -
mkdir -p App/MLKit
unzip -q "$T/b.zip" -d App/MLKit
