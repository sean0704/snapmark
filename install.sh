#!/bin/bash
# 編譯並安裝到「應用程式」資料夾，然後開啟
set -euo pipefail
cd "$(dirname "$0")"
bash ./build.sh "$@"
pkill -x SnapMark >/dev/null 2>&1 || true  # 關掉正在執行的舊版
rm -rf /Applications/SnapMark.app
ditto build/SnapMark.app /Applications/SnapMark.app
open /Applications/SnapMark.app
echo "已安裝到 /Applications/SnapMark.app，選單列會出現剪刀圖示。"
