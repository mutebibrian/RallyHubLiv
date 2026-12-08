#!/usr/bin/env bash
set -e

APP="RallyHubLive"
SCHEME="$APP"
BUNDLE_ID="com.waltsrally.rallyhublive"
BUILD_DIR="$(pwd)/build"
PAYLOAD_DIR="$BUILD_DIR/Payload"
IPA_PATH="$BUILD_DIR/$APP.ipa"

echo "==> Checking dependencies..."

# Install xcodegen if missing
if ! command -v xcodegen &>/dev/null; then
  echo "    Installing xcodegen via Homebrew..."
  brew install xcodegen
fi

echo "==> Generating Xcode project..."
xcodegen generate

echo "==> Building app (no code signing)..."
rm -rf "$BUILD_DIR"
xcodebuild \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  DEVELOPMENT_TEAM="" \
  build \
  | xcpretty --simple 2>/dev/null || true

# Find the built .app
APP_PATH=$(find "$BUILD_DIR/DerivedData" -name "$APP.app" -path "*/Release-iphoneos/*" | head -1)

if [ -z "$APP_PATH" ]; then
  echo "ERROR: Could not find built .app — check build output above."
  exit 1
fi

echo "==> Packaging IPA..."
mkdir -p "$PAYLOAD_DIR"
cp -r "$APP_PATH" "$PAYLOAD_DIR/"
cd "$BUILD_DIR"
zip -qr "$APP.ipa" Payload/
cd - > /dev/null

echo ""
echo "✅ Done!"
echo "   IPA: $IPA_PATH"
echo ""
echo "Install with Sideloadly:"
echo "  1. Open Sideloadly on your Mac"
echo "  2. Connect your iPhone 17 Pro Max"
echo "  3. Drag $IPA_PATH into Sideloadly"
echo "  4. Enter your Apple ID and click Start"
