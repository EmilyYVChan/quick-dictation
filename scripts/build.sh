#!/usr/bin/env bash
# Build, package, sign (always with entitlements) and install QuickDictation.app.
set -euo pipefail
cd "$(dirname "$0")/.."

KEYCHAIN="$HOME/Library/Keychains/quickdictation-signing.keychain-db"
PASSFILE="$HOME/.config/quick-dictation/keychain-password"
CN="Quick Dictation Local Signing"
APP="dist/QuickDictation.app"
ENTITLEMENTS="Resources/QuickDictation.entitlements"

[[ -f "$KEYCHAIN" && -f "$PASSFILE" ]] || { echo "No signing identity. Run scripts/make-signing-identity.sh first." >&2; exit 1; }

swift build -c release
BIN="$(swift build -c release --show-bin-path)/QuickDictation"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/QuickDictation"

security unlock-keychain -p "$(cat "$PASSFILE")" "$KEYCHAIN"
SHA1="$(security find-identity -p codesigning "$KEYCHAIN" | awk -v cn="\"$CN\"" '$0 ~ cn {print $2; exit}')"
[[ -n "$SHA1" ]] || { echo "Identity '$CN' not found in $KEYCHAIN" >&2; exit 1; }

codesign --force --options runtime --entitlements "$ENTITLEMENTS" \
  --keychain "$KEYCHAIN" -s "$SHA1" "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -q audio-input \
  || { echo "Signed app is missing the audio-input entitlement" >&2; exit 1; }

osascript -e 'quit app "QuickDictation"' >/dev/null 2>&1 || true
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/QuickDictation.app"
cp -R "$APP" "$HOME/Applications/"
echo "Installed $HOME/Applications/QuickDictation.app"
