#!/bin/bash
# 編譯 SnapMark.app（給這台 Mac 用）
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SnapMark"
APP="build/${APP_NAME}.app"
MIN_OS="14.0"

# 簽章用的憑證放在 SnapMark 專用的鑰匙圈裡，只存在這台 Mac。
# 每次編譯都用同一張憑證簽章，macOS 才會認得是同一個 App，「螢幕錄製」權限不用重新允許。
SIGN_NAME="SnapMark Local Signing"
SIGN_KEYCHAIN="${HOME}/Library/Keychains/SnapMark-signing.keychain-db"
SIGN_PASSWORD="snapmark"

# 第一次編譯時建立自簽憑證
make_signing_identity() {
  local tmp
  tmp="$(mktemp -d)" || return 1
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -subj "/CN=${SIGN_NAME}" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -addext "basicConstraints=critical,CA:false" \
    -keyout "${tmp}/key.pem" -out "${tmp}/cert.pem" \
  && /usr/bin/openssl pkcs12 -export -inkey "${tmp}/key.pem" -in "${tmp}/cert.pem" \
    -name "${SIGN_NAME}" -passout "pass:${SIGN_PASSWORD}" -out "${tmp}/identity.p12" \
  && security create-keychain -p "${SIGN_PASSWORD}" "${SIGN_KEYCHAIN}" \
  && security set-keychain-settings "${SIGN_KEYCHAIN}" \
  && security unlock-keychain -p "${SIGN_PASSWORD}" "${SIGN_KEYCHAIN}" \
  && security import "${tmp}/identity.p12" -k "${SIGN_KEYCHAIN}" -P "${SIGN_PASSWORD}" -T /usr/bin/codesign \
  && security set-key-partition-list -S apple-tool:,apple: -s -k "${SIGN_PASSWORD}" "${SIGN_KEYCHAIN}"
  local result=$?
  rm -rf "${tmp}"
  if [[ ${result} -ne 0 ]]; then
    security delete-keychain "${SIGN_KEYCHAIN}" 2>/dev/null || rm -f "${SIGN_KEYCHAIN}"
  fi
  return ${result}
}

sign_app() {
  if [[ ! -f "${SIGN_KEYCHAIN}" ]]; then
    make_signing_identity || return 1
  fi
  security unlock-keychain -p "${SIGN_PASSWORD}" "${SIGN_KEYCHAIN}" || return 1
  codesign --force --sign "${SIGN_NAME}" --keychain "${SIGN_KEYCHAIN}" "${APP}"
}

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
if ! sign_app >/dev/null 2>&1; then
  echo "沒辦法用固定憑證簽章，改用臨時簽章（每次重新安裝後要重新允許「螢幕錄製」權限）。"
  codesign --force --sign - "$APP"
fi
echo "完成：$(pwd)/$APP"
