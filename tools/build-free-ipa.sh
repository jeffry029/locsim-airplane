#!/usr/bin/env bash
# Build an unsigned LocSim-FreeSign.ipa (without paid extensions/entitlements)
# for self-signing via SideStore / AltStore / Sideloadly.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

IDEVICE_VERSION="v0.1.68"
IDEVICE_SHA256="c9eccdd1942de756d746a2569d93302774ab0eff1cff314ec8118f768b3d8dc7"
IDEVICE_URL="https://github.com/jkcoxson/idevice/releases/download/${IDEVICE_VERSION}/idevice-xcframework-${IDEVICE_VERSION}.zip"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is required (brew install xcodegen)" >&2
  exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "error: full Xcode (27.1+) is required to build the iOS target" >&2
  exit 1
fi

if [ ! -d "Frameworks/IDevice.xcframework" ]; then
  echo "Fetching IDevice.xcframework (${IDEVICE_VERSION})..."
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  curl -fL "$IDEVICE_URL" -o "$TMP_DIR/idevice.zip"
  echo "${IDEVICE_SHA256}  $TMP_DIR/idevice.zip" | shasum -a 256 -c -
  unzip -q "$TMP_DIR/idevice.zip" -d "$TMP_DIR/idevice"
  mkdir -p Frameworks
  mv "$TMP_DIR/idevice/swift/IDevice.xcframework" Frameworks/
fi

tools/build-wgloopback.sh

echo "Generating Xcode project..."
xcodegen generate

echo "Building unsigned Release app..."
xcodebuild -project LocSim.xcodeproj -scheme LocSim -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build

APP_PATH="build/Build/Products/Release-iphoneos/LocSim.app"
if [ ! -d "$APP_PATH" ]; then
  echo "error: expected app bundle not found at $APP_PATH" >&2
  exit 1
fi

if [ -d "$APP_PATH/PlugIns" ] && find "$APP_PATH/PlugIns" -maxdepth 1 -name "*.appex" | grep -q .; then
  echo "error: free-signing build must not contain .appex extensions in PlugIns/" >&2
  exit 1
fi

STAGE_DIR="build/ipa-stage"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/Payload"
cp -R "$APP_PATH" "$STAGE_DIR/Payload/LocSim.app"

OUT_IPA="build/LocSim-FreeSign.ipa"
rm -f "$OUT_IPA"
(cd "$STAGE_DIR" && zip -qry "$ROOT/$OUT_IPA" Payload)
rm -rf "$STAGE_DIR"

echo "Built unsigned IPA: $ROOT/$OUT_IPA"
