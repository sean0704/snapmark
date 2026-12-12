# SnapMark

一個很簡單的 macOS 截圖小工具，操作方式參考 LINE 電腦版的截圖：按快捷鍵後畫面變暗，拖曳框選範圍，在範圍上畫框線，然後複製到剪貼簿或存成 PNG。

- 只用 Swift 和 macOS 內建的框架寫成，沒有任何第三方套件
- 在你自己的 Mac 上從原始碼編譯，不需要 Apple 開發者帳號
- 常駐在選單列（右上角的剪刀圖示），不會出現在 Dock

## 需要

- macOS 14 Sonoma 以上
- Apple 晶片的 Mac（Intel Mac 請看下面「Intel Mac」）
- Xcode Command Line Tools（免費，只用來編譯）

## 安裝

1. 打開「終端機」，安裝 Command Line Tools。裝過可以跳過，跳出視窗時按「安裝」：

   ```bash
   xcode-select --install
   ```

2. 下載原始碼並安裝：

   ```bash
   git clone https://github.com/sean0704/snapmark.git
   cd snapmark
   bash install.sh
   ```

   `install.sh` 會編譯、把 SnapMark 放進「應用程式」資料夾並打開它，選單列會出現剪刀圖示。

3. 第一次截圖時系統會詢問「螢幕錄製」權限。到「系統設定 → 隱私權與安全性 → 螢幕與系統錄音」打開 **SnapMark**，再點剪刀圖示 →「結束 SnapMark」，從「應用程式」重新打開。

### Intel Mac

用下面這行代替 `bash install.sh`，會編譯同時支援 Apple 晶片與 Intel 的版本：

```bash
bash install.sh universal
```

## 使用

| 動作 | 操作 |
| --- | --- |
| 開始截圖 | 按 **⇧⌘2**，或點剪刀圖示 →「截取畫面」 |
| 框選範圍 | 拖曳滑鼠；不滿意就再拖一次重選 |
| 畫框線 | 按工具列中間的方框按鈕，上方會出現設定：上排選矩形、圓形或直線，下排選粗細和顏色（預設紅色）。然後在選取框裡拖曳就能畫 |
| 正方形、正圓、45 度線 | 畫的時候按住 Shift |
| 復原、重做 | 工具列的 ↶ ↷，或 ⌘Z、⇧⌘Z |
| 重新框選 | 先再按一次方框按鈕關掉畫框線，再拖曳（已畫的框線會清掉） |
| 複製到剪貼簿 | 工具列的複製按鈕，或按 Enter。框線會一起複製，到任何地方按 ⌘V 貼上 |
| 存成 PNG | 工具列最右邊的存檔按鈕，或按 ⌘S。檔名預設是「SnapMark 日期 時間.png」，第一次存到桌面，之後記住上次選的資料夾 |
| 取消 | 工具列的 ✕、按 Esc，或按滑鼠右鍵 |

## 開機自動啟動

第一次從「應用程式」開啟 SnapMark 時，它會把自己加入登入項目，之後開機就會自動啟動，macOS 會跳出一則「已加入背景項目」之類的通知。不想要的話，點剪刀圖示，把「登入時啟動」的勾勾取消；之後重新安裝也不會再自動加回去。

## 更新

```bash
cd snapmark
git pull
bash install.sh
```

每次重新編譯，macOS 都會把 SnapMark 當成新的 App，所以更新後要重新允許一次「螢幕錄製」權限。如果設定裡 SnapMark 明明是打開的，卻一直跳出權限提示，執行下面這行，再照「安裝」第 3 步重新允許：

```bash
pkill -x SnapMark; tccutil reset ScreenCapture tw.local.SnapMark; open /Applications/SnapMark.app
```

## 常見問題

**⇧⌘2 沒有反應**：可能被其他 App 佔用了，開啟 SnapMark 時會跳出提示。仍然可以從剪刀圖示 →「截取畫面」使用。

**按 ⇧⌘2 只出現權限提示**：照「安裝」第 3 步開啟權限並重新開啟 SnapMark。

**`install.sh` 說找不到 Swift 編譯器**：先執行 `xcode-select --install`。

## 解除安裝

在原始碼資料夾裡執行：

```bash
bash uninstall.sh
```

它會結束 SnapMark、把「應用程式」裡的 SnapMark 移到垃圾桶，從登入項目移除，並清掉「螢幕錄製」權限紀錄和 SnapMark 的設定。過程中 macOS 可能會詢問終端機能不能控制 Finder 或「系統事件」，按「好」即可。原始碼資料夾不會被刪除，不需要的話自己丟到垃圾桶。

## 檔案

| 檔案 | 內容 |
| --- | --- |
| `Sources/main.swift`、`AppDelegate.swift` | 啟動、選單列圖示、截圖流程 |
| `Sources/HotKey.swift` | ⇧⌘2 全域快捷鍵 |
| `Sources/Capture.swift` | 用 ScreenCaptureKit 截取每個螢幕 |
| `Sources/CaptureSession.swift` | 截圖時蓋在每個螢幕上的視窗 |
| `Sources/SelectionView.swift` | 框選、畫框線、復原重做、輸出圖片 |
| `Sources/Shapes.swift`、`Toolbar.swift` | 框線形狀與白色工具列 |
| `Sources/Utilities.swift` | 剪貼簿、存檔、提示訊息 |
| `Sources/LoginItem.swift` | 開機自動啟動 |
| `build.sh` | 編譯並臨時簽名成 `build/SnapMark.app` |
| `install.sh` | 編譯後安裝到「應用程式」並打開 |
| `uninstall.sh` | 解除安裝並清掉權限紀錄與設定 |
