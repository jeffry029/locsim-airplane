#!/usr/bin/env bash
# Build Frameworks/libwgloopback.a, the WireGuard peer inside LocSim (Packages/WGLoopback), for
# iPhones. Needs Go and Xcode. Skips the build when the library is newer than its sources.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/Packages/WGLoopback"
OUT="$ROOT/Frameworks/libwgloopback.a"
if [[ -f "$OUT" && -z "$(find "$SRC" "$0" -type f -newer "$OUT" | head -1)" ]]; then exit 0; fi
command -v go >/dev/null || { echo "error: Go is required (brew install go)" >&2; exit 1; }
MIN=17.4
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
FLAGS="-arch arm64 -isysroot $SDK -miphoneos-version-min=$MIN"
mkdir -p "$ROOT/Frameworks"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
(cd "$SRC" && GOOS=ios GOARCH=arm64 CGO_ENABLED=1 CC="$(xcrun --sdk iphoneos -f clang)" \
  CGO_CFLAGS="$FLAGS" CGO_LDFLAGS="$FLAGS" \
  go build -trimpath -ldflags="-s -w" -buildmode=c-archive -o "$TMP/libwgloopback.a" .)
mv "$TMP/libwgloopback.a" "$OUT"
echo "Built $OUT"
