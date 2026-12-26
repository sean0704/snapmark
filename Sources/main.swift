// SnapMark：框選螢幕範圍、標框線、複製或存檔
import AppKit
import ServiceManagement

// uninstall.sh 會用這個參數把 SnapMark 從登入項目移除，然後直接結束
if CommandLine.arguments.contains("--remove-login-item") {
    try? SMAppService.mainApp.unregister()
    exit(0)
}

// SnapMark 在等權限時會用這個參數開一個新的行程，問現在有沒有「螢幕錄製」權限
if CommandLine.arguments.contains("--check-screen-capture") {
    exit(CGPreflightScreenCaptureAccess() ? 0 : 1)
}

// 程式從主執行緒開始，明確告訴編譯器這段在 MainActor 上執行
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let appDelegate = AppDelegate()
    app.delegate = appDelegate
    app.setActivationPolicy(.accessory)
    app.run()
    _ = appDelegate // 讓 delegate 活到 App 結束
}
