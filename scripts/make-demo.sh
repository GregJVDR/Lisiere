#!/bin/bash
# Régénère docs/demo.webp à partir du vrai HUD. Nécessite img2webp (brew install webp)
# et la version Debug produite par scripts/test.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
frames="build.noindex/demo"
rm -rf "$frames"
build.noindex/TestData/Build/Products/Debug/Lisiere.app/Contents/MacOS/Lisiere --demo "$frames"
img2webp -loop 0 -min_size -mixed -d 25 -q 78 -m 4 "$frames"/*.png -o docs/demo.webp
rm -rf "$frames"
ls -lh docs/demo.webp
