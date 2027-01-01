#!/bin/bash
set -euo pipefail
umask 077
chain="$HOME/Library/Keychains/notch-signing.keychain-db"
name='Notch Local Code Signing'
if [[ ! -f "$chain" ]]; then
    # Let security prompt for the new keychain password.
    security create-keychain "$chain"
fi
existing=()
found=false
while IFS= read -r entry; do
    existing+=("$entry")
    if [[ "$entry" == "$chain" ]]; then found=true; fi
done < <(security list-keychains -d user | sed -E 's/^[[:space:]]*"//;s/"$//')
if ! $found; then
    [[ ${#existing[@]} -gt 0 ]] || exit 1
    security list-keychains -d user -s "${existing[@]}" "$chain"
fi
security unlock-keychain "$chain"
has_identity() {
    security find-identity -p codesigning "$chain" | grep -F "\"$name\"" >/dev/null
}
if has_identity; then exit 0; fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/config" <<CONFIG
[req]
distinguished_name = dn
prompt = no
x509_extensions = extensions
[dn]
CN = $name
[extensions]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONFIG
openssl req -new -x509 -newkey rsa:2048 -nodes -days 3650 -sha256 \
    -config "$tmp/config" -keyout "$tmp/key" -out "$tmp/cert"
P12_PASSWORD=$(openssl rand -hex 24)
export P12_PASSWORD
openssl pkcs12 -export -inkey "$tmp/key" -in "$tmp/cert" -out "$tmp/identity" \
    -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 -passout env:P12_PASSWORD
security import "$tmp/identity" -f pkcs12 -k "$chain" -P "$P12_PASSWORD" -T /usr/bin/codesign
has_identity
