#!/bin/bash
# Writes Extension/firefox/page.js from the Swift source and zips the extension into dist/askchats-firefox.xpi.
# The package is not signed. With --page <file>, only writes the script there.
set -euo pipefail
cd "$(dirname "$0")/.."

SOURCE=Sources/AskChatsCore/Pull/Page/PageScript.swift

page() {
  echo "// Generated from $SOURCE by scripts/make-extension.sh. Do not edit."
  awk '/^"""#$/ { inside = 0 } inside { print } /static let source = #"""$/ { inside = 1; found = 1 }
       END { exit !found }' "$SOURCE"
}

if [[ "${1:-}" == "--page" ]]; then
  page > "$2"
  exit
fi

page > Extension/firefox/page.js
mkdir -p dist
rm -f dist/askchats-firefox.xpi
(cd Extension/firefox && zip -q -X ../../dist/askchats-firefox.xpi manifest.json background.js protocol.js page.js icon.svg)
echo "Packed dist/askchats-firefox.xpi"
