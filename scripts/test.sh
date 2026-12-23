#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project Lisiere.xcodeproj -scheme Lisiere -destination "platform=macOS,arch=$(uname -m)" \
  -derivedDataPath build.noindex/TestData -quiet test && echo "Tests réussis"
