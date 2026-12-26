#!/bin/bash
# Has Mozilla sign the Firefox extension as an unlisted add-on, which only the app hands out: release versions
# of Firefox refuse unsigned ones. The result and the hash of what was signed go to Extension/signed/, to commit.
#
#   sign-extension.sh <file with the JWT issuer> <file with the JWT secret>
#
# Both are made at https://addons.mozilla.org/developers/addon/api/key/. addons.mozilla.org takes each version
# in manifest.json once, so raise it after changing the extension.
set -euo pipefail
set +x

fail() { echo "sign-extension: $*" >&2; exit 1; }
WEB_EXT="web-ext@10.10.0"

[[ $# -eq 2 && -f "$1" && -f "$2" ]] ||
  fail "usage: scripts/sign-extension.sh <file with the issuer> <file with the secret>"
ISSUER="$(tr -d '[:space:]' <"$1")"
SECRET="$(tr -d '[:space:]' <"$2")"
[[ -n "$ISSUER" && -n "$SECRET" ]] || fail "one of the two files is empty."
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
scripts/make-extension.sh --stage "$WORK/source"
HASH="$(scripts/make-extension.sh --hash)"

# The keys travel in the environment, never on a command line. Running from the scratch folder keeps any
# configuration of this folder out of it.
(cd "$WORK" && WEB_EXT_API_KEY="$ISSUER" WEB_EXT_API_SECRET="$SECRET" npx --yes "$WEB_EXT" sign \
  --channel unlisted --no-config-discovery --source-dir "$WORK/source" --artifacts-dir "$WORK/signed") ||
  fail "Mozilla did not sign it. Read the message above; a version already signed needs a higher one in manifest.json."

shopt -s nullglob
MADE=("$WORK/signed"/*.xpi)
[[ ${#MADE[@]} -eq 1 ]] || fail "no signed file came back. Run it again, or download it from addons.mozilla.org."
mkdir -p Extension/signed
cp "${MADE[0]}" Extension/signed/askchats-firefox.xpi
echo "$HASH" >Extension/signed/source.sha256
echo "Signed. Commit Extension/signed/."
