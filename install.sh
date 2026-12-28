#!/bin/bash
# 編譯並安裝到「應用程式」資料夾，然後開啟
set -euo pipefail
cd "$(dirname "$0")"
bash ./build.sh

# 簽章的身分（designated requirement）跟已安裝的版本一樣時，「螢幕錄製」權限會沿用
requirement() { codesign -d -r- "$1" 2>/dev/null | grep 'designated =>' || true; }
OLD_REQ=""
if [[ -d /Applications/SnapMark.app ]]; then OLD_REQ="$(requirement /Applications/SnapMark.app)"; fi
NEW_REQ="$(requirement build/SnapMark.app)"

pkill -x SnapMark >/dev/null 2>&1 || true  # 關掉正在執行的舊版
rm -rf /Applications/SnapMark.app
ditto build/SnapMark.app /Applications/SnapMark.app
open /Applications/SnapMark.app
echo "已安裝到 /Applications/SnapMark.app，選單列會出現剪刀圖示。"

if [[ -n "${OLD_REQ}" && "${OLD_REQ}" != "${NEW_REQ}" ]]; then
  # 簽章身分換了，舊的權限紀錄對新版無效，清掉才不會出現「開關開著卻沒權限」
  tccutil reset ScreenCapture tw.local.SnapMark >/dev/null 2>&1 || true
  echo
  echo "這次的簽章跟之前安裝的版本不同，需要重新允許一次「螢幕錄製」權限："
  echo "  1. 按 ⇧⌘2，系統會詢問權限"
  echo "  2. 到「系統設定 → 隱私權與安全性 → 螢幕與系統錄音」打開 SnapMark"
  echo "  3. SnapMark 會自己重新啟動，之後就可以截圖"
fi
