// SnapMark：框選螢幕範圍、標框線、複製或存檔
import AppKit
import ServiceManagement

// uninstall.sh 會用這個參數把 SnapMark 從登入項目移除，然後直接結束
if CommandLine.arguments.contains("--remove-login-item") {
    try? SMAppService.mainApp.unregister()
    exit(0)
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
