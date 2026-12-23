#!/bin/bash
# Compile Lisière (Release, arm64 + x86_64), la signe et l'installe dans /Applications.
# Aucune copie n'est laissée ailleurs : une seule Lisière apparaît dans Spotlight et les Réglages.
# Une identité stable évite de devoir réaccorder l'Accessibilité à chaque compilation.
#   SIGN_IDENTITY="Developer ID Application: …" scripts/install.sh   pour choisir l'identité
set -euo pipefail
cd "$(dirname "$0")/.."

destination="/Applications/Lisière.app"
product="build.noindex/DerivedData/Build/Products/Release/Lisiere.app"

if [[ -e "$destination" ]] && [[ "$(defaults read "$destination/Contents/Info" CFBundleIdentifier)" != "local.lisiere.app" ]]; then
  echo "$destination est une autre app : installation annulée." >&2
  exit 1
fi

xcodebuild -project Lisiere.xcodeproj -scheme Lisiere -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build.noindex/DerivedData -quiet build

identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID Application/ {print $2; exit}')}"
if [[ -z "$identity" ]]; then
  identity="-"
  echo "Aucun certificat trouvé : signature ad hoc. L'Accessibilité sera à réaccorder après chaque compilation."
fi
codesign --force --options runtime --sign "$identity" "$product"
codesign --verify --strict "$product"

rm -rf "$destination"
ditto "$product" "$destination"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$lsregister" -u "$PWD/$product" >/dev/null 2>&1 || true
rm -rf "$product"
"$lsregister" -f "$destination"
echo "Installée : $destination ($(lipo -archs "$destination/Contents/MacOS/Lisiere"))"
