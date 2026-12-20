#!/usr/bin/env bash
# Build AppRetro as an unsigned .tipa package for TrollStore.
# Requires: Xcode command line tools, xcodegen (run bootstrap.sh first).
set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT=AppRetro.xcodeproj
SCHEME=AppRetro
CONFIG=Release
DERIVED_DATA=$(pwd)/build/DerivedData
BUILD_DIR=$(pwd)/build
APP_PATH=
TIPA_NAME=AppRetro.tipa
ENTITLEMENTS=AppRetro/App/entitlements.plist

if ! command -v ldid >/dev/null 2>&1; then
    echo "ldid is required for TrollStore builds. Install via: brew install ldid"
    exit 1
fi

if [ ! -d "$PROJECT" ]; then
    echo "Xcode project not found — running bootstrap.sh"
    Scripts/bootstrap.sh
fi

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> xcodebuild"
xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration "$CONFIG" \
    -sdk iphoneos \
    -derivedDataPath "$DERIVED_DATA" \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    ENTITLEMENTS_REQUIRED=NO \
    ONLY_ACTIVE_ARCH=NO \
    ARCHS=arm64 \
    build

APP_PATH="$DERIVED_DATA/Build/Products/${CONFIG}-iphoneos/${SCHEME}.app"
if [ ! -d "$APP_PATH" ]; then
    echo "Build output missing: $APP_PATH"
    exit 1
fi

echo "==> Packaging $TIPA_NAME"
STAGE="$BUILD_DIR/stage"
mkdir -p "$STAGE/Payload"
cp -R "$APP_PATH" "$STAGE/Payload/"

# Strip any accidental embedded signatures (TrollStore signs on install)
codesign --remove-signature "$STAGE/Payload/${SCHEME}.app/${SCHEME}" || true

# Embed entitlements. TrollStore reads these from the ad-hoc signature and
# honors them when loading the binary, so platform-application + itunesstored
# access actually works at runtime.
echo "==> Applying entitlements with ldid"
ldid -S"$ENTITLEMENTS" "$STAGE/Payload/${SCHEME}.app/${SCHEME}"

pushd "$STAGE" >/dev/null
zip -r -X "../$TIPA_NAME" Payload >/dev/null
popd >/dev/null

echo "==> Done: $BUILD_DIR/$TIPA_NAME"
echo "   Transfer to device and open with TrollStore to install."
