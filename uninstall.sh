#!/bin/bash
# 解除安裝 SnapMark：結束 App、移到垃圾桶、清掉權限紀錄、設定與登入項目
# 不會刪除這個原始碼資料夾，不需要的話可以自己丟到垃圾桶。
set -uo pipefail

APP="/Applications/SnapMark.app"
BUNDLE_ID="tw.local.SnapMark"
CERT_NAME="SnapMark Local Signing"
KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"

# 1. 結束正在執行的 SnapMark
if pkill -x SnapMark >/dev/null 2>&1; then
  echo "已結束 SnapMark。"
else
  echo "SnapMark 沒有在執行。"
fi

# 2. 從登入項目移除（要在 App 移走之前做）
if [[ -x "${APP}/Contents/MacOS/SnapMark" ]]; then
  "${APP}/Contents/MacOS/SnapMark" --remove-login-item >/dev/null 2>&1 || true
  echo "已把 SnapMark 從登入項目移除。"
fi

# 3. 把 App 移到垃圾桶（之後還能從垃圾桶救回來）
if [[ -d "${APP}" ]]; then
  if osascript -e "tell application \"Finder\" to delete (POSIX file \"${APP}\" as alias)" >/dev/null 2>&1; then
    echo "已把 SnapMark 移到垃圾桶。"
  elif mv "${APP}" "${HOME}/.Trash/SnapMark-$(date +%Y%m%d%H%M%S).app" 2>/dev/null; then
    echo "已把 SnapMark 移到垃圾桶。"
  else
    echo "沒辦法自動移到垃圾桶，請到「應用程式」把 SnapMark 拖到垃圾桶。"
  fi
else
  echo "「應用程式」裡沒有 SnapMark。"
fi

# 4. 清掉「螢幕錄製」權限紀錄
if tccutil reset ScreenCapture "${BUNDLE_ID}" >/dev/null 2>&1; then
  echo "已清掉「螢幕錄製」權限紀錄。"
else
  echo "沒有「螢幕錄製」權限紀錄要清。"
fi

# 5. 清掉設定（例如上次存檔的資料夾）
if defaults delete "${BUNDLE_ID}" >/dev/null 2>&1; then
  echo "已清掉 SnapMark 的設定。"
else
  echo "沒有 SnapMark 的設定要清。"
fi

# 6. 舊測試版留下的本機簽名憑證（有才刪）
if security find-certificate -c "${CERT_NAME}" "${KEYCHAIN}" >/dev/null 2>&1; then
  removed=0
  for _ in 1 2 3 4 5; do
    if security delete-identity -c "${CERT_NAME}" "${KEYCHAIN}" >/dev/null 2>&1 ||
       security delete-certificate -c "${CERT_NAME}" "${KEYCHAIN}" >/dev/null 2>&1; then
      removed=1
    else
      break
    fi
  done
  if [[ ${removed} -eq 1 ]]; then
    echo "已刪除鑰匙圈裡的「${CERT_NAME}」憑證。"
  else
    echo "鑰匙圈裡的「${CERT_NAME}」憑證刪不掉，可以到「鑰匙圈存取」手動刪除。"
  fi
fi

# 7. 舊方式加入的登入項目（有才移除）
if osascript -e 'tell application "System Events" to get the name of every login item' 2>/dev/null | grep -q "SnapMark"; then
  if osascript -e 'tell application "System Events" to delete login item "SnapMark"' >/dev/null 2>&1; then
    echo "已從登入項目移除 SnapMark。"
  else
    echo "沒辦法從登入項目移除，請到「系統設定 → 一般 → 登入項目與延伸功能」手動移除。"
  fi
fi

echo "完成。這個原始碼資料夾沒有刪除，不需要的話可以直接丟到垃圾桶。"
