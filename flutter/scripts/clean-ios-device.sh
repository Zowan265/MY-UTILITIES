#!/usr/bin/env bash
# Full clean before a physical iPhone build — fixes stale simulator slices in native assets.
set -euo pipefail
export LANG="${LANG:-en_US.UTF-8}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if command -v flutter >/dev/null 2>&1; then
  FLUTTER=flutter
elif [ -x "$HOME/development/flutter/bin/flutter" ]; then
  FLUTTER="$HOME/development/flutter/bin/flutter"
else
  echo "Flutter not found on PATH"
  exit 1
fi

echo "Cleaning Flutter build and native-asset caches..."
"$FLUTTER" clean
rm -rf build .dart_tool/flutter_build
rm -rf ios/build ios/.symlinks
rm -rf ~/Library/Developer/Xcode/DerivedData/Runner-*

"$FLUTTER" pub get
(cd ios && pod install --no-repo-update)

echo "Done. Build for device with: flutter run -d <your-iphone-id>"
echo "Or open ios/Runner.xcworkspace and Run (⌘R) with your iPhone selected."
