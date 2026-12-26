#!/bin/bash
# Writes Extension/firefox/page.js from the Swift source and zips the extension into
# dist/askchats-firefox-unsigned.zip. Release versions of Firefox refuse unsigned add-ons: see sign-extension.sh.
#
#   make-extension.sh --page <file>     only write the script there
#   make-extension.sh --stage <folder>  copy the files the extension ships
#   make-extension.sh --hash            print the hash of their contents
#   make-extension.sh --signed          print the signed add-on, or fail when it does not match the sources
set -euo pipefail
cd "$(dirname "$0")/.."

SOURCE=Sources/AskChatsCore/Pull/Page/PageScript.swift

page() {
  echo "// Generated from $SOURCE by scripts/make-extension.sh. Do not edit."
  awk '/^"""#$/ { inside = 0 } inside { print } /static let source = #"""$/ { inside = 1; found = 1 }
       END { exit !found }' "$SOURCE"
}

# What the extension ships. The signed add-on is tied to exactly these.
FILES=(manifest.json background.js protocol.js page.js icon.svg)
SIGNED=Extension/signed

shipped_hash() {
  (cd Extension/firefox && shasum -a 256 "${FILES[@]}") | shasum -a 256 | awk '{ print $1 }'
}

if [[ "${1:-}" == "--page" ]]; then
  page > "$2"
  exit
fi

page > Extension/firefox/page.js
case "${1:-}" in
  "")
    mkdir -p dist
    rm -f dist/askchats-firefox-unsigned.zip
    (cd Extension/firefox && zip -q -X ../../dist/askchats-firefox-unsigned.zip "${FILES[@]}")
    echo "Packed dist/askchats-firefox-unsigned.zip"
    ;;
  --stage)
    mkdir -p "$2"
    for file in "${FILES[@]}"; do cp "Extension/firefox/$file" "$2/"; done
    ;;
  --hash) shipped_hash ;;
  --signed)
    [[ -f "$SIGNED/askchats-firefox.xpi" && -f "$SIGNED/source.sha256" &&
      "$(cat "$SIGNED/source.sha256")" == "$(shipped_hash)" ]] || exit 1
    echo "$SIGNED/askchats-firefox.xpi"
    ;;
  *) echo "usage: scripts/make-extension.sh [--page <file> | --stage <folder> | --hash | --signed]" >&2; exit 1 ;;
esac
