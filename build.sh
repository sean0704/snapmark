#!/bin/bash
# 編譯 SnapMark.app（給這台 Mac 用）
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

ARCH="$(uname -m)"
echo "編譯中（${ARCH}）…"
xcrun swiftc -O -swift-version 5 -target "${ARCH}-apple-macos${MIN_OS}" Sources/*.swift -o "${APP}/Contents/MacOS/${APP_NAME}"

cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "完成：$(pwd)/$APP"
