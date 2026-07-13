#!/usr/bin/env bash
# One-time Android upload keystore setup for Play Store releases.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ANDROID_DIR="$ROOT/android"
KEYSTORE="$ANDROID_DIR/upload-keystore.jks"
PROPS="$ANDROID_DIR/key.properties"
EXAMPLE="$ANDROID_DIR/key.properties.example"

echo "SmartPay Utilities — Android keystore setup"
echo "============================================"
echo ""

if [[ -f "$KEYSTORE" ]]; then
  echo "Keystore already exists: $KEYSTORE"
  echo "Skip generation unless you intentionally want a new key."
  exit 0
fi

if ! command -v keytool >/dev/null 2>&1; then
  echo "Error: keytool not found. Install a JDK (Android Studio includes one)."
  exit 1
fi

echo "You will be asked to set a keystore password and key password."
echo "Store both in a password manager — you need them for every release."
echo ""

keytool -genkey -v \
  -keystore "$KEYSTORE" \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000 \
  -alias upload \
  -dname "CN=SmartPay Utilities, OU=Mobile, O=utilities.mw, L=Lilongwe, ST=Central, C=MW"

echo ""
read -r -s -p "Enter the keystore password you just set: " STORE_PW
echo ""
read -r -s -p "Enter the key (upload) password (often same as keystore): " KEY_PW
echo ""

cat > "$PROPS" <<EOF
storePassword=$STORE_PW
keyPassword=$KEY_PW
keyAlias=upload
storeFile=upload-keystore.jks
EOF

chmod 600 "$PROPS" 2>/dev/null || true

echo ""
echo "Created:"
echo "  $KEYSTORE"
echo "  $PROPS"
echo ""
echo "Next: flutter build appbundle --release \\"
echo "  --dart-define=API_BASE_URL=https://utilities.mw/api \\"
echo "  --dart-define=USE_LOCAL_BACKEND=false"
echo ""
echo "Back up upload-keystore.jks and passwords securely."
