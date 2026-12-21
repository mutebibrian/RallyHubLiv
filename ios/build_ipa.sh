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

# Remove the previous build first so its files don't end up in the Xcode project
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Generating Xcode project..."
xcodegen generate
# XcodeGen rewrites Info.plist; put the committed copy back when we finish so `git pull` never complains
trap 'git checkout -- Info.plist 2>/dev/null || true' EXIT

echo "==> Building app (no code signing)..."
set +e
xcodebuild \
  -project "$APP.xcodeproj" \
  -destination "generic/platform=iOS" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  DEVELOPMENT_TEAM="" \
  build > "$BUILD_DIR/build.log" 2>&1
BUILD_STATUS=$?
set -e

if [ $BUILD_STATUS -ne 0 ]; then
  echo ""
  echo "ERROR: build failed. Compiler errors:"
  grep -E "error:" "$BUILD_DIR/build.log" | sort -u | head -30
  echo ""
  echo "Full log: $BUILD_DIR/build.log"
  exit 1
fi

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
