#!/bin/bash
# End-to-end proof of self-updating, without any real key: builds versions A and B with a
# throwaway identifier, update key and certificate, serves the feed from this Mac, and checks
# that A turns into B by itself and that a tampered update is refused. Cleans up afterwards.
# The test app shows invented data only. It opens a window and a menu bar icon for a short while.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(cd "$(mktemp -d /tmp/askchats-update.XXXXXX)" && pwd -P)"
ID="com.elbedwehy.askchats.updatetest.$$"
APP="$WORK/installed/AskChats.app"
SERVER=""
KEYCHAINS="$(security list-keychains -d user)"
CACHE="$HOME/Library/Caches/Sparkle_generate_appcast"
CACHE_BEFORE="$(ls "$CACHE" 2>/dev/null || true)"

stop_apps() {
  pkill -f "$APP/Contents/MacOS" 2>/dev/null || true
  pkill -f "$ID" 2>/dev/null || true
}

cleanup() {
  local status=$?
  set +e
  stop_apps
  [[ -n "$SERVER" ]] && kill "$SERVER" 2>/dev/null
  launchctl list | awk -v id="$ID" 'index($3, id) { print $3 }' | while read -r job; do launchctl remove "$job"; done
  sleep 1
  local lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  "$lsregister" -u "$APP" "$WORK/a/AskChats.app" "$WORK/b/AskChats.app" >/dev/null 2>&1
  defaults delete "$ID" >/dev/null 2>&1
  rm -rf "$HOME/Library/Preferences/$ID.plist" "$HOME/Library/Caches/$ID" "$HOME/Library/HTTPStorages/$ID" \
    "$HOME/Library/Saved Application State/$ID.savedState" "$HOME/Library/Application Support/$ID"
  if [[ -d "$CACHE" ]]; then
    comm -13 <(sort <<<"$CACHE_BEFORE") <(ls "$CACHE" | sort) | while read -r entry; do
      [[ -n "$entry" ]] && rm -rf "${CACHE:?}/$entry"
    done
  fi
  security delete-keychain "$WORK/signing/signing.keychain-db" >/dev/null 2>&1
  rm -rf "$WORK"
  if [[ "$(security list-keychains -d user)" != "$KEYCHAINS" ]]; then
    echo "WARNING: the keychain search list differs from before:" >&2
    security list-keychains -d user >&2
    status=1
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

fail() {
  echo "FAILED: $*" >&2
  [[ -f "$WORK/server.log" ]] && sed 's/^/  server: /' "$WORK/server.log" >&2
  /usr/bin/log show --last 3m --style compact --predicate "process == 'AskChats' OR process == 'Autoupdate'" 2>/dev/null |
    grep -i -e sparkle -e update | tail -20 >&2
  exit 1
}
version() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$1/Contents/Info.plist" 2>/dev/null; }
pid() { pgrep -f "^$APP/Contents/MacOS/AskChats" | head -1 || true; }
requirement() { codesign -d -r- "$1" 2>/dev/null | sed -n 's/^#* *designated => //p'; }
# wait_for <seconds> <command...>
wait_for() {
  local limit=$((SECONDS + $1))
  shift
  until "$@"; do
    [[ $SECONDS -lt $limit ]] || return 1
    sleep 1
  done
}
running() { [[ -n "$(pid)" ]]; }
relaunched_as_new() { [[ "$(version "$APP")" == 0.0.2 && -n "$(pid)" && "$(pid)" != "$FIRST" ]]; }
# Sparkle's installer names the failed download, which is under this run's throwaway identifier.
rejected() {
  /usr/bin/log show --last 5m --style compact 2>/dev/null \
    --predicate "process == 'Autoupdate' AND eventMessage CONTAINS '$ID' AND eventMessage CONTAINS 'signature validation'" |
    grep -q "failed for update"
}

mkdir -p "$WORK/feed" "$WORK/installed" "$WORK/signing"
export ASKCHATS_SIGNING_DIR="$WORK/signing"
scripts/signing-identity.sh >/dev/null

# A throwaway update key: a random seed in a file, and the public half that goes into the app.
(umask 077 && /usr/bin/openssl rand -base64 32 >"$WORK/update.key")
PUBLIC_KEY="$(swift - "$WORK/update.key" <<'SWIFT'
import CryptoKit
import Foundation

let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
let seed = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines))!
print(try Curve25519.Signing.PrivateKey(rawRepresentation: seed).publicKey.rawRepresentation.base64EncodedString())
SWIFT
)"

PORT="$(python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
python3 -I -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK/feed" >>"$WORK/server.log" 2>&1 &
SERVER=$!

export ARCHS="${ARCHS:-$(uname -m)}"
export ASKCHATS_BUNDLE_ID="$ID" ASKCHATS_UPDATE_TEST=1 ASKCHATS_PUBLIC_KEY="$PUBLIC_KEY"
export ASKCHATS_FEED_URL="http://127.0.0.1:$PORT/appcast.xml"
export ASKCHATS_DOWNLOAD_PREFIX="http://127.0.0.1:$PORT/" ASKCHATS_ED_KEY_FILE="$WORK/update.key"
echo "== Building version 0.0.1"
ASKCHATS_VERSION=0.0.1 ASKCHATS_OUTPUT="$WORK/a" scripts/build-app.sh >"$WORK/build.log" 2>&1 ||
  { cat "$WORK/build.log" >&2; fail "version A did not build"; }
echo "== Building and packing version 0.0.2"
mkdir -p "$WORK/b"
ASKCHATS_VERSION=0.0.2 ASKCHATS_OUTPUT="$WORK/b" scripts/package.sh >"$WORK/build.log" 2>&1 ||
  { cat "$WORK/build.log" >&2; fail "version B did not build"; }
cp "$WORK/b/AskChats-0.0.2.zip" "$WORK/b/appcast.xml" "$WORK/feed/"
scripts/check-requirement.sh "$WORK/a/AskChats.app" "$WORK/b/AskChats.app"

echo "== A tampered update must be refused"
# Same length, one byte changed: only the signature can tell.
printf 'X' | dd of="$WORK/feed/AskChats-0.0.2.zip" bs=1 seek=1000 conv=notrunc 2>/dev/null
cmp -s "$WORK/b/AskChats-0.0.2.zip" "$WORK/feed/AskChats-0.0.2.zip" &&
  printf 'Y' | dd of="$WORK/feed/AskChats-0.0.2.zip" bs=1 seek=1000 conv=notrunc 2>/dev/null
ditto "$WORK/a/AskChats.app" "$APP"
# A redirect through user defaults must have no effect.
defaults write "$ID" SUFeedURL "http://127.0.0.1:$PORT/redirected.xml"
open -g -n "$APP"
wait_for 30 running || fail "version A did not start"
FIRST="$(pid)"
wait_for 90 rejected || fail "version A did not fetch the update by itself and reject its signature"
sleep 5
[[ "$(version "$APP")" == 0.0.1 ]] || fail "a tampered update was installed"
[[ "$(pid)" == "$FIRST" ]] || fail "version A did not keep running after the bad update"
! grep -q redirected.xml "$WORK/server.log" || fail "a user default redirected the feed"
echo "Refused; version A keeps running."
stop_apps
defaults delete "$ID" >/dev/null 2>&1 || true
rm -rf "$HOME/Library/Caches/$ID"

echo "== Version A must become version B by itself"
cp "$WORK/b/AskChats-0.0.2.zip" "$WORK/feed/"
: >"$WORK/server.log"
rm -rf "$APP"
ditto "$WORK/a/AskChats.app" "$APP"
BEFORE="$(requirement "$APP")"
open -g -n "$APP"
wait_for 30 running || fail "version A did not start"
FIRST="$(pid)"
wait_for 180 relaunched_as_new || fail "version A did not turn into B and relaunch (now $(version "$APP"))"
sleep 5
relaunched_as_new || fail "version B did not keep running"
codesign --verify --deep --strict "$APP" || fail "the installed update has a broken signature"
[[ "$(requirement "$APP")" == "$BEFORE" ]] || fail "the designated requirement changed"

echo "Version 0.0.1 (process $FIRST) updated itself to $(version "$APP") and relaunched (process $(pid))."
echo "Designated requirement, unchanged: $BEFORE"
grep -o '"GET [^"]*"' "$WORK/server.log" | sed 's/^/Served: /'
echo "PASSED"
