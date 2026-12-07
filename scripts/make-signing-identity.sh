#!/usr/bin/env bash
# One-time: create a stable self-signed code-signing identity in a DEDICATED keychain.
# Never touches the login keychain. Never regenerates an existing identity: a new
# certificate would make macOS forget every permission granted to the app.
set -euo pipefail

KEYCHAIN="$HOME/Library/Keychains/quickdictation-signing.keychain-db"
PASSFILE="$HOME/.config/quick-dictation/keychain-password"
CN="Quick Dictation Local Signing"

if [[ -f "$KEYCHAIN" ]] && security find-certificate -c "$CN" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "Signing identity '$CN' already exists in $KEYCHAIN — leaving it unchanged."
  exit 0
fi

mkdir -p "$(dirname "$PASSFILE")"
( umask 077; openssl rand -hex 24 > "$PASSFILE" )
chmod 600 "$PASSFILE"
PASS="$(cat "$PASSFILE")"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$CN
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CNF
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" >/dev/null 2>&1
openssl pkcs12 -export -legacy -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -out "$TMP/id.p12" -passout "pass:$PASS"

[[ -f "$KEYCHAIN" ]] || security create-keychain -p "$PASS" "$KEYCHAIN"
security unlock-keychain -p "$PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"   # no auto-lock timeout
security import "$TMP/id.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASS" "$KEYCHAIN" >/dev/null

echo "Created signing identity '$CN' in $KEYCHAIN"
