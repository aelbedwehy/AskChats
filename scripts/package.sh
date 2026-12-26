#!/bin/bash
# Builds the app and packs it as dist/OldNumber-<version>.dmg with a checksum.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(cat VERSION)"
./scripts/build-app.sh
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto dist/OldNumber.app "$STAGE/OldNumber.app"
ln -s /Applications "$STAGE/Applications"
cp docs/install/*.txt "$STAGE/"
DMG="OldNumber-$VERSION.dmg"
rm -f "dist/$DMG" "dist/$DMG.sha256"
hdiutil create -quiet -volname "OldNumber $VERSION" -srcfolder "$STAGE" -format UDZO "dist/$DMG"
(cd dist && shasum -a 256 "$DMG" > "$DMG.sha256")
echo "Packed dist/$DMG"
