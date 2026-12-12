import Foundation
import ServiceManagement

/// 開機（登入）時自動啟動 SnapMark
@MainActor
enum LoginItem {
    private static let initializedKey = "LoginItemInitialized"

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// 第一次從「應用程式」資料夾開啟時，預設加入登入項目；之後照使用者在選單裡的選擇
    static func enableOnFirstLaunch() {
        guard Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: initializedKey) else { return }
        defaults.set(true, forKey: initializedKey)
        try? SMAppService.mainApp.register()
    }

    /// 打開或關閉「登入時啟動」，回傳是否成功
    @discardableResult
    static func setEnabled(_ on: Bool) -> Bool {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }
}
