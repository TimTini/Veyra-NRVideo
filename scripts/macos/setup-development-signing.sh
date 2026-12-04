#!/bin/bash
set -eu
umask 077
cd "$(dirname "$0")/../.."
k="$PWD/work/local-signing"
if [ "${1:-}" = "--help" ]; then
    echo "Usage: bash scripts/macos/setup-development-signing.sh"
    echo "Create this checkout's local Veyra signing identity once. package.py reuses it."
    exit 0
fi
if [ -f "$k/Veyra.keychain-db" ]; then
    test -s "$k/unlock" || { echo "Existing identity is missing its unlock file" >&2; exit 1; }
    echo "Keeping existing Veyra development keychain"
    exit 0
fi
mkdir -p work
mkdir -m 700 "$k"
kc="$k/Veyra.keychain-db"
openssl rand -hex 32 > "$k/unlock"
pw=$(cat "$k/unlock")
security create-keychain -p "$pw" "$kc"
security unlock-keychain -p "$pw" "$kc"
tmp=$(mktemp -d "$k/init.XXXXXX")
trap 'rm -f "$tmp/key.pem" "$tmp/local.p12" "$tmp/dev.pem" "$tmp/cert.cnf"; rmdir "$tmp"' EXIT
cat >"$tmp/cert.cnf" <<'CERT'
[req]
prompt=no
distinguished_name=name
x509_extensions=ext
[name]
CN=Veyra Local Development
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CERT
/usr/bin/openssl req -new -x509 -newkey rsa:2048 -nodes -days 1825 -config "$tmp/cert.cnf" -keyout "$tmp/key.pem" -out "$tmp/dev.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/dev.pem" -out "$tmp/local.p12" -passout file:"$k/unlock"
security import "$tmp/local.p12" -k "$kc" -P "$pw" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$pw" "$kc" >/dev/null
security find-certificate -c "Veyra Local Development" "$kc" >/dev/null
