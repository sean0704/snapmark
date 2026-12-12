#!/bin/bash
# 編譯 SnapMark.app
#   ./build.sh            只編譯這台 Mac 的晶片架構
#   ./build.sh universal  同時支援 Apple 晶片與 Intel
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SnapMark"
APP="build/${APP_NAME}.app"
MIN_OS="14.0"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "找不到 Swift 編譯器。請先在終端機執行：xcode-select --install"
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

build_arch() {
  echo "編譯中（$1）…"
  xcrun swiftc -O -swift-version 5 -target "$1-apple-macos${MIN_OS}" Sources/*.swift -o "$2"
}

if [[ "${1:-}" == "universal" ]]; then
  build_arch arm64 build/snapmark-arm64
  build_arch x86_64 build/snapmark-x86_64
  lipo -create build/snapmark-arm64 build/snapmark-x86_64 -output "$APP/Contents/MacOS/$APP_NAME"
  rm -f build/snapmark-arm64 build/snapmark-x86_64
else
  build_arch "$(uname -m)" "$APP/Contents/MacOS/$APP_NAME"
fi

cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "完成：$(pwd)/$APP"
