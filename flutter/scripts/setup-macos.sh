#!/usr/bin/env bash
# Setup and build My Utilities for macOS (Xcode)
set -euo pipefail

export LANG="${LANG:-en_US.UTF-8}"
export LC_ALL="${LC_ALL:-en_US.UTF-8}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter SDK not found. Install from https://docs.flutter.dev/get-started/install/macos"
  echo "Then add flutter to your PATH and re-run this script."
  exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Xcode not found. Install Xcode from the Mac App Store, then run:"
  echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

echo "==> Enabling macOS desktop"
flutter config --enable-macos-desktop
flutter precache --macos
flutter pub get

echo "==> Installing CocoaPods (via Bundler)"
if ! command -v bundle >/dev/null 2>&1; then
  echo "Ruby Bundler not found. Install with: gem install bundler"
  exit 1
fi
bundle config set --local path 'vendor/bundle'
bundle install

export PATH="$ROOT/bin:$PATH"
(cd macos && bundle exec pod install)

echo ""
echo "Setup complete. Run the app with:"
echo "  export PATH=\"$ROOT/bin:\$PATH\""
echo "  flutter run -d macos"
echo ""
echo "Or open in Xcode:"
echo "  open macos/Runner.xcworkspace"
