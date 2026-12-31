#!/bin/zsh
# Builds the app of this repository into build/, signed on this Mac. Everything that depends on
# the app is in Info.plist (name, identifier, usage descriptions) and Tools/make-icon: this file
# is the same in every app, copied from dev-standards (macos-menu-bar/template/), and is changed
# there first.
#
#   ./build-app.sh             build/<App>.app
#   ./build-app.sh --install   then copies it into /Applications and relaunches it
#
# SIGNING_CERTIFICATE: the SHA-1 of the certificate to sign with, "-" for an ad hoc signature.
# By default, the only code signing certificate of the keychain, ad hoc when there is none.
set -eu
cd -- "${0:A:h}"

REFERENCE="../../dev-standards/macos-menu-bar/template/build-app.sh"
if [[ -f "$REFERENCE" ]] && ! cmp -s "$REFERENCE" build-app.sh; then
  echo "Attention : build-app.sh diffère du modèle commun ($REFERENCE)" >&2
fi

NAME="$(plutil -extract CFBundleExecutable raw Info.plist)"
ID="$(plutil -extract CFBundleIdentifier raw Info.plist)"
APP="build/$NAME.app"

CERTIFICATE="${SIGNING_CERTIFICATE:-}"
if [[ -z "$CERTIFICATE" ]]; then
  FOUND=(${(f)"$(security find-identity -p codesigning | awk '$1 ~ /^[0-9]+\)$/ {print $2}' | sort -u)"})
  if (( $#FOUND > 1 )) && [[ "${1:-}" == "--install" ]]; then
    echo "Plusieurs certificats de signature : choisir avec SIGNING_CERTIFICATE=<SHA-1> (security find-identity -p codesigning)" >&2
    exit 1
  fi
  (( $#FOUND == 1 )) && CERTIFICATE="$FOUND[1]" || CERTIFICATE="-"
fi

rm -rf "$APP" build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# SwiftPM never removes the bundle of a renamed or dropped module, but writes back the current ones.
rm -rf .build/release/*.bundle(N)
swift build -c release --product "$NAME"
cp ".build/release/$NAME" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
# The resources of the modules, those of the dependencies included.
for BUNDLE in .build/release/*.bundle(N); do cp -R "$BUNDLE" "$APP/Contents/Resources/"; done
# One file, or a folder when the icon shares its drawing with the app.
swiftc -swift-version 5 -o build/make-icon Tools/make-icon.swift(N) Tools/make-icon/*.swift(N)
build/make-icon build/AppIcon.iconset
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" build/AppIcon.iconset

# macOS attaches a permission to the designated requirement. On the certificate, it holds from one
# build to the next; ad hoc, it is tied to this very build.
if [[ "$CERTIFICATE" == "-" ]]; then
  codesign --force --sign - --identifier "$ID" "$APP"
  echo "$APP prête, signée ad hoc : les autorisations macOS seront à redonner à chaque construction"
else
  codesign --force --sign "$CERTIFICATE" --identifier "$ID" \
    -r="designated => identifier \"$ID\" and certificate leaf = H\"$CERTIFICATE\"" "$APP"
  echo "$APP prête, signée avec le certificat $CERTIFICATE"
fi

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$NAME" && sleep 1 || true
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" /Applications/
  open "/Applications/$NAME.app"
  echo "Installée dans /Applications et lancée"
fi
