import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let hotKey = HotKeyManager()
    private var session: CaptureSession?
    private var isCapturing = false
    private var loginMenuItem: NSMenuItem?
    private var inputSourceMenuItem: NSMenuItem?
    private let permissionWatcher = PermissionWatcher()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        LoginItem.enableOnFirstLaunch()
        InputSource.switchToEnglishOnLaunchIfEnabled()
        hotKey.onPress = { [weak self] in self?.startCapture(delay: 0) }
        _ = hotKey.register()
        let justGranted = CommandLine.arguments.contains(PermissionWatcher.grantedArgument)
        if !CGPreflightScreenCaptureAccess() {
            // 第一次開啟時，請系統詢問「螢幕錄製」權限；使用者允許後會自動重新啟動
            CGRequestScreenCaptureAccess()
            if !justGranted { permissionWatcher.start() }
        } else if justGranted {
            Toast.show("已取得「螢幕錄製」權限，按 ⇧⌘2 開始截圖")
        }
    }

    // MARK: - 選單列

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "scissors", accessibilityDescription: "SnapMark 截圖")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "SnapMark 截圖（⇧⌘2）"
        }

        let menu = NSMenu()
        let capture = NSMenuItem(title: "截取畫面（⇧⌘2）", action: #selector(captureFromMenu), keyEquivalent: "")
        capture.target = self
        menu.addItem(capture)
        menu.addItem(.separator())
        let login = NSMenuItem(title: "登入時啟動", action: #selector(toggleLoginItem), keyEquivalent: "")
        login.target = self
        menu.addItem(login)
        loginMenuItem = login
        let inputSource = NSMenuItem(title: "啟動時切換成英文輸入法", action: #selector(toggleInputSource), keyEquivalent: "")
        inputSource.target = self
        menu.addItem(inputSource)
        inputSourceMenuItem = inputSource
        let quit = NSMenuItem(title: "結束 SnapMark", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        loginMenuItem?.state = LoginItem.isEnabled ? .on : .off
        inputSourceMenuItem?.state = InputSource.isEnabled ? .on : .off
    }

    @objc private func toggleInputSource() {
        InputSource.isEnabled.toggle()
        // 打開時馬上切一次，讓使用者看到效果
        if InputSource.isEnabled { InputSource.switchToEnglish() }
    }

    @objc private func toggleLoginItem() {
        let turnOn = !LoginItem.isEnabled
        if !LoginItem.setEnabled(turnOn) {
            showAlert(title: turnOn ? "無法加入登入項目" : "無法移除登入項目",
                      message: "請到「系統設定 → 一般 → 登入項目與延伸功能」手動設定 SnapMark。")
        }
    }

    @objc private func captureFromMenu() {
        startCapture(delay: 0.25) // 等選單收起來
    }

    private func openPermissionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - 截圖流程

    func startCapture(delay: Double) {
        guard session == nil, !isCapturing else { return }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            showPermissionAlert()
            return
        }
        isCapturing = true
        Task { @MainActor in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            self.performCapture()
        }
    }

    private func performCapture() {
        let screens = NSScreen.screens
        let requests: [CaptureRequest] = screens.compactMap { screen in
            guard let id = screen.displayID else { return nil }
            return CaptureRequest(displayID: id,
                                  width: Int(screen.frame.width * screen.backingScaleFactor),
                                  height: Int(screen.frame.height * screen.backingScaleFactor))
        }

        Task { @MainActor in
            do {
                let images = try await captureDisplays(requests)
                let shots: [ScreenShot] = screens.compactMap { screen in
                    guard let id = screen.displayID, let image = images[id] else { return nil }
                    return ScreenShot(screen: screen, image: image)
                }
                self.presentOverlay(shots: shots)
            } catch {
                self.isCapturing = false
                self.showAlert(title: "截圖失敗",
                               message: "請確認已在「系統設定 → 隱私權與安全性 → 螢幕與系統錄音」允許 SnapMark，然後結束並重新開啟 SnapMark。\n\n\(error.localizedDescription)")
            }
        }
    }

    private func presentOverlay(shots: [ScreenShot]) {
        isCapturing = false
        guard !shots.isEmpty else { return }
        let newSession = CaptureSession(shots: shots)
        newSession.onFinish = { [weak self] image, size, action in
            self?.finishCapture(image: image, size: size, action: action)
        }
        session = newSession
        newSession.show()
    }

    private func finishCapture(image: CGImage?, size: NSSize, action: OutputAction) {
        session = nil
        if let image = image {
            switch action {
            case .copy:
                Clipboard.copy(image, pointSize: size)
                NSSound(named: NSSound.Name("Tink"))?.play()
                Toast.show("已複製到剪貼簿")
            case .save:
                if let url = ImageSaver.save(image, pointSize: size) {
                    NSSound(named: NSSound.Name("Tink"))?.play()
                    Toast.show("已存到「\(url.deletingLastPathComponent().lastPathComponent)」")
                }
            case .recognizeText:
                recognizeText(in: image)
                return // 結果視窗關掉時才把前景還回去
            }
        }
        // 把前景還給原本的 App，⌘V 才能直接貼上
        if NSApp.isActive { NSApp.hide(nil) }
    }

    private func recognizeText(in image: CGImage) {
        Task { @MainActor in
            let text = try? await TextRecognizer.recognize(image)
            if let text = text, !text.isEmpty {
                TextPreviewController.show(text: text)
            } else {
                Toast.show(text == nil ? "文字辨識失敗" : "沒有辨識到文字")
                if NSApp.isActive { NSApp.hide(nil) }
            }
        }
    }

    // MARK: - 提示視窗

    private func showPermissionAlert() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "需要「螢幕錄製」權限"
        alert.informativeText = "請到「系統設定 → 隱私權與安全性 → 螢幕與系統錄音」打開 SnapMark。打開後 SnapMark 會自己重新啟動，就可以開始截圖。"
        alert.addButton(withTitle: "打開系統設定")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            openPermissionSettings()
        }
    }

    private func showAlert(title: String, message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
