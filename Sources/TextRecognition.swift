import AppKit
import Vision

/// 用 macOS 內建的 Vision 辨識圖片裡的文字（全部在本機執行）
enum TextRecognizer {
    static func recognize(_ image: CGImage) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hant", "en-US"]
                do {
                    try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                    // 結果已照閱讀順序排好，一個區塊一行
                    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    continuation.resume(returning: lines.joined(separator: "\n"))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

/// 辨識結果視窗。SnapMark 沒有選單列，所以 ⌘C、⌘V 這些快捷鍵要自己轉給文字框。
final class TextPreviewPanel: NSPanel {
    var onCopyAll: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        let textView = firstResponder as? NSTextView

        if event.keyCode == 53 { // Esc
            // 輸入法還在選字時，Esc 留給輸入法
            if textView?.hasMarkedText() == true { return super.performKeyEquivalent(with: event) }
            close()
            return true
        }

        let flags = event.modifierFlags
        guard flags.contains(.command) else { return super.performKeyEquivalent(with: event) }
        if event.keyCode == 36 || event.keyCode == 76 { // ⌘Return
            onCopyAll?()
            return true
        }
        switch event.charactersIgnoringModifiers?.lowercased() ?? "" {
        case "c": return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: self)
        case "x": return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: self)
        case "v": return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self)
        case "a": return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self)
        case "z":
            guard let undoManager = textView?.undoManager else { return false }
            if flags.contains(.shift) {
                if undoManager.canRedo { undoManager.redo() }
            } else if undoManager.canUndo {
                undoManager.undo()
            }
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
    }
}

/// 顯示辨識出來的文字，可以先修改再複製
@MainActor
final class TextPreviewController: NSObject, NSWindowDelegate {
    private static var current: TextPreviewController?

    private let panel: TextPreviewPanel
    private let textView: NSTextView

    static func show(text: String) {
        if let old = current { // 一次只留一個結果視窗
            old.panel.delegate = nil
            old.panel.close()
        }
        let controller = TextPreviewController(text: text)
        current = controller
        controller.present()
    }

    private init(text: String) {
        panel = TextPreviewPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 320),
                                 styleMask: [.titled, .closable, .resizable],
                                 backing: .buffered, defer: false)
        let scroll = NSTextView.scrollableTextView()
        textView = scroll.documentView as! NSTextView
        super.init()

        panel.title = "辨識結果"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 320, height: 200)
        panel.delegate = self
        panel.onCopyAll = { [weak self] in self?.copyAll() }

        textView.string = text
        textView.font = NSFont.systemFont(ofSize: 14)
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 6, height: 8)
        scroll.borderType = .bezelBorder

        let hint = NSTextField(labelWithString: "可以先修改再複製　·　⌘Return 複製　·　Esc 關閉")
        hint.font = NSFont.systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingTail
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let closeButton = NSButton(title: "關閉", target: self, action: #selector(closePressed))
        let copyButton = NSButton(title: "複製", target: self, action: #selector(copyPressed))
        closeButton.bezelStyle = .rounded
        copyButton.bezelStyle = .rounded
        copyButton.hasDestructiveAction = false
        copyButton.bezelColor = .controlAccentColor

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 320))
        for view in [scroll, hint, closeButton, copyButton] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: copyButton.topAnchor, constant: -10),

            copyButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            copyButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            copyButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),
            closeButton.trailingAnchor.constraint(equalTo: copyButton.leadingAnchor, constant: -8),
            closeButton.centerYAnchor.constraint(equalTo: copyButton.centerYAnchor),
            closeButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),

            hint.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            hint.centerYAnchor.constraint(equalTo: copyButton.centerYAnchor),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -10),
        ])
        panel.contentView = content
    }

    private func present() {
        // 放在滑鼠所在螢幕的中間
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2))
        } else {
            panel.center()
        }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)
    }

    @objc private func copyPressed() { copyAll() }
    @objc private func closePressed() { panel.close() }

    private func copyAll() {
        Clipboard.copyText(textView.string)
        NSSound(named: NSSound.Name("Tink"))?.play()
        Toast.show("已複製文字")
        panel.close()
    }

    func windowWillClose(_ notification: Notification) {
        if Self.current === self { Self.current = nil }
        // 把前景還給原本的 App，⌘V 才能直接貼上
        DispatchQueue.main.async {
            if NSApp.isActive { NSApp.hide(nil) }
        }
    }
}
