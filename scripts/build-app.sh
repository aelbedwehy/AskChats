#!/bin/bash
# Builds dist/OldNumber.app for Apple silicon and Intel, ad hoc signed.
# For a quicker build for this Mac only: ARCHS="$(uname -m)" scripts/build-app.sh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(cat VERSION)"
ARCHS="${ARCHS:-arm64 x86_64}"
SLICES=()
for arch in $ARCHS; do
  swift build -c release --product OldNumber --triple "$arch-apple-macosx14.0"
  BIN="$(swift build -c release --triple "$arch-apple-macosx14.0" --show-bin-path)"
  SLICES+=("$BIN/OldNumber")
done
APP="dist/OldNumber.app"
ICONSET=".build/OldNumber.iconset"

rm -rf "$APP" "$ICONSET"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/OldNumber"
strip -x "$APP/Contents/MacOS/OldNumber"
cp LICENSE THIRD_PARTY_LICENSES.txt "$APP/Contents/Resources/"
# Resource bundles of dependencies, when there are any.
for bundle in "$BIN"/*.bundle; do
  if [[ -d "$bundle" ]]; then cp -R "$bundle" "$APP/Contents/Resources/"; fi
done

swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/OldNumber.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>OldNumber</string>
  <key>CFBundleIconFile</key><string>OldNumber</string>
  <key>CFBundleIdentifier</key><string>com.elbedwehy.oldnumber</string>
  <key>CFBundleName</key><string>OldNumber</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>UTExportedTypeDeclarations</key>
  <array><dict>
    <key>UTTypeIdentifier</key><string>com.elbedwehy.oldnumber.archive</string>
    <key>UTTypeDescription</key><string>OldNumber Archive</string>
    <key>UTTypeConformsTo</key><array><string>com.apple.package</string></array>
    <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>oldnumber</string></array></dict>
  </dict></array>
  <key>NSAppleEventsUsageDescription</key>
  <string>OldNumber asks your browser for the WhatsApp number that is signed in, and reads your chats only after you approve a backup. It never sends or changes anything.</string>
</dict>
</plist>
PLIST

plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"
