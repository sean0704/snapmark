import Carbon
import Foundation

/// SnapMark 啟動時把輸入法切成英文（選單裡可以開關，預設關閉）
@MainActor
enum InputSource {
    private static let enabledKey = "SwitchToEnglishOnLaunch"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// 切到使用者的英文鍵盤配置（ABC、美國…），回傳是否成功
    @discardableResult
    static func switchToEnglish() -> Bool {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() else {
            return false
        }
        return TISSelectInputSource(source) == noErr
    }

    static func switchToEnglishOnLaunchIfEnabled() {
        guard isEnabled else { return }
        switchToEnglish()
        // 登入時 SnapMark 可能比系統還原上次的輸入法還早啟動，晚一點再切一次
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            switchToEnglish()
        }
    }
}
