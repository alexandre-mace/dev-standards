#!/bin/zsh
# Creates, once per Mac, the certificate build-app.sh signs with, in the login keychain. The key
# stays on this Mac and cannot be exported; macOS asks for the user's consent when codesign uses it.
set -e
if security find-identity -p codesigning | grep -q '^ *1)'; then
  echo "Un certificat de signature existe déjà, build-app.sh s'en sert :"
  security find-identity -p codesigning | grep '^ *[0-9]*)' | sort -u
  exit 0
fi
umask 077
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
export P12_PASSWORD="$(/usr/bin/openssl rand -hex 24)"
/usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 3650 -config /dev/stdin \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>"$WORK/log" <<'CONF' || { cat "$WORK/log" >&2; exit 1 }
[req]
distinguished_name = name
x509_extensions = usage
prompt = no
[name]
CN = Local apps
[usage]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "Local apps" \
  -out "$WORK/local.p12" -passout env:P12_PASSWORD
security import "$WORK/local.p12" -x -P "$P12_PASSWORD" >/dev/null
echo "Certificat « Local apps » ajouté au trousseau de session"
