#!/bin/bash
# Prépare l'archive publique dans build.noindex/release.
# Signature ad hoc par défaut : un certificat « Apple Development » contiendrait l'identité
# du développeur sans éviter l'avertissement de macOS.
set -euo pipefail
cd "$(dirname "$0")/.."
product="build.noindex/PackageData/Build/Products/Release/Lisiere.app"
release="build.noindex/release"

xcodebuild -project Lisiere.xcodeproj -scheme Lisiere -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build.noindex/PackageData -quiet build

rm -rf "$release"
mkdir -p "$release"
ditto --norsrc --noextattr "$product" "$release/Lisière.app"
rm -rf "$product"
# La table de débogage contient les chemins du dossier personnel : on la retire avant de signer.
strip -S -x "$release/Lisière.app/Contents/MacOS/Lisiere"
if LC_ALL=C grep -aq "$HOME" "$release/Lisière.app/Contents/MacOS/Lisiere"; then
  echo "Le binaire contient encore des chemins personnels." >&2
  exit 1
fi
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$release/Lisière.app"
codesign --verify --strict "$release/Lisière.app"
version="$(defaults read "$PWD/$release/Lisière.app/Contents/Info" CFBundleShortVersionString)"
ditto -c -k --norsrc --keepParent "$release/Lisière.app" "$release/Lisiere-$version.zip"
rm -rf "$release/Lisière.app"
(cd "$release" && shasum -a 256 "Lisiere-$version.zip")
