#!/usr/bin/env bash
set -euo pipefail
export LANG="${LANG:-en_US.UTF-8}"
export LC_ALL="${LC_ALL:-en_US.UTF-8}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Install Flutter: https://docs.flutter.dev/get-started/install/macos"
  exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Install Xcode from the Mac App Store, then:"
  echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

flutter pub get
flutter precache --ios
(cd ios && pod install --no-repo-update)

echo ""
echo "Open in Xcode (signing: select your Team on Runner target):"
echo "  open ios/Runner.xcworkspace"
echo ""
echo "Run on iPhone (USB, unlock device, trust this Mac):"
echo "  flutter devices"
echo "  flutter run -d <device-id>"
echo ""
echo "If the app installs but debugging hangs, allow Local Network when iOS prompts."
