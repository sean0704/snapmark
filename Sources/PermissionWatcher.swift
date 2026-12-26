import AppKit

/// 還沒有「螢幕錄製」權限時，在背景等使用者到系統設定允許；一允許就自動重新啟動 SnapMark。
/// 已經在執行的程式看不到新給的權限，所以每次都另外開一個新的行程來問，問到了再重開。
@MainActor
final class PermissionWatcher {
    static let checkArgument = "--check-screen-capture"
    static let grantedArgument = "--permission-granted"

    private var timer: Timer?
    private var checking = false

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
    }

    private func check() {
        guard !checking, let executable = Bundle.main.executableURL else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = [Self.checkArgument]
        process.terminationHandler = { [weak self] finished in
            let granted = finished.terminationStatus == 0
            Task { @MainActor in
                self?.checking = false
                if granted { self?.relaunch() }
            }
        }
        checking = true
        do { try process.run() } catch { checking = false }
    }

    private func relaunch() {
        timer?.invalidate()
        timer = nil
        // 等這個行程結束後再開新的，快捷鍵才不會撞在一起
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 0.5; /usr/bin/open \"$0\" --args \(Self.grantedArgument)", Bundle.main.bundlePath]
        do { try process.run() } catch { return }
        NSApp.terminate(nil)
    }
}
