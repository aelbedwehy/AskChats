#!/bin/bash
# Proves that macOS will see two versions as the same app, so that permissions survive an update.
#   check-requirement.sh                  builds two versions for this Mac and compares them
#   check-requirement.sh <a.app> <b.app>  compares two builds
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "check-requirement: $*" >&2; exit 1; }
requirement() { codesign -d -r- "$1" 2>/dev/null | sed -n 's/^#* *designated => //p'; }
cdhash() { codesign -dvvv "$1" 2>&1 | sed -n 's/^CDHash=//p'; }
version() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$1/Contents/Info.plist"; }

if [[ $# -eq 2 ]]; then
  A="$1"
  B="$2"
else
  scripts/signing-identity.sh find >/dev/null || fail "there is no signing identity. Run scripts/signing-identity.sh first."
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  ARCHS="${ARCHS:-$(uname -m)}" ASKCHATS_VERSION=9.0.1 ASKCHATS_OUTPUT="$WORK/a" scripts/build-app.sh
  ARCHS="${ARCHS:-$(uname -m)}" ASKCHATS_VERSION=9.0.2 ASKCHATS_OUTPUT="$WORK/b" scripts/build-app.sh
  A="$WORK/a/AskChats.app"
  B="$WORK/b/AskChats.app"
fi

[[ "$(version "$A")" != "$(version "$B")" ]] || fail "both are version $(version "$A"); compare two different versions."
for item in "" /Contents/Helpers/askchats; do
  name="AskChats.app$item"
  codesign --verify --deep --strict "$A$item" || fail "$name of the first build has a broken signature."
  codesign --verify --deep --strict "$B$item" || fail "$name of the second build has a broken signature."
  first="$(requirement "$A$item")"
  second="$(requirement "$B$item")"
  # The helper may well be unchanged between versions; the app never is.
  [[ -n "$item" || "$(cdhash "$A")" != "$(cdhash "$B")" ]] || fail "$name is byte for byte the same in both."
  [[ "$first" == *"certificate leaf"* && "$first" != *cdhash* ]] ||
    fail "$name is not bound to the certificate (ad hoc?): $first"
  [[ "$first" == "$second" ]] || fail "$name has different requirements: $first / $second"
  codesign --verify -R="$first" "$B$item" || fail "the second $name does not satisfy the first one's requirement."
  echo "$name $(version "$A") and $(version "$B"): $first"
done
echo "Same requirement: permissions will survive the update."
