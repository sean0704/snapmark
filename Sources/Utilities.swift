import AppKit
import UniformTypeIdentifiers

@MainActor
enum Clipboard {
    static func copy(_ image: CGImage, pointSize: NSSize) {
        let rep = NSBitmapImageRep(cgImage: image)
        if pointSize.width > 0, pointSize.height > 0 { rep.size = pointSize } // Retina 圖片貼上時維持正確大小
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let png = rep.representation(using: .png, properties: [:]) {
            pasteboard.setData(png, forType: .png)
        }
        if let tiff = rep.tiffRepresentation {
            pasteboard.setData(tiff, forType: .tiff)
        }
    }

    static func copyText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}

/// 存成 PNG 檔：跳出存檔視窗，預設存到上次的資料夾（第一次是桌面），檔名帶日期時間
@MainActor
enum ImageSaver {
    private static let folderKey = "SaveFolder"

    static func save(_ image: CGImage, pointSize: NSSize) -> URL? {
        let rep = NSBitmapImageRep(cgImage: image)
        if pointSize.width > 0, pointSize.height > 0 { rep.size = pointSize } // Retina 圖片記錄正確的 DPI
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"

        let panel = NSSavePanel()
        panel.title = "儲存截圖"
        panel.nameFieldStringValue = "SnapMark \(formatter.string(from: Date())).png"
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let path = UserDefaults.standard.string(forKey: folderKey),
           FileManager.default.fileExists(atPath: path) {
            panel.directoryURL = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        }

        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try png.write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert()
            alert.messageText = "存檔失敗"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return nil
        }
        UserDefaults.standard.set(url.deletingLastPathComponent().path, forKey: folderKey)
        return url
    }
}

/// 畫面下方短暫出現的提示
@MainActor
enum Toast {
    static func show(_ text: String) {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        let textSize = label.fittingSize
        let size = NSSize(width: textSize.width + 32, height: textSize.height + 16)

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 80)

        let panel = NSPanel(contentRect: NSRect(origin: origin, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.canHide = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let background = NSView(frame: NSRect(origin: .zero, size: size))
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(calibratedWhite: 0.1, alpha: 0.88).cgColor
        background.layer?.cornerRadius = size.height / 2
        label.frame = NSRect(x: 16, y: 8, width: textSize.width, height: textSize.height)
        background.addSubview(label)
        panel.contentView = background
        panel.orderFrontRegardless()

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            panel.animator().alphaValue = 0
            try? await Task.sleep(nanoseconds: 400_000_000)
            panel.orderOut(nil)
        }
    }
}

extension NSEvent {
    /// ⌘ 組合鍵按的英文字母（小寫），其他按鍵回傳空字串。
    /// 注音這類鍵盤配置下 charactersIgnoringModifiers 是注音符號（⌘C 會拿到「ㄏ」），
    /// 按著 ⌘ 時的 characters 才是英文字母，所以先看 characters。
    var shortcutLetter: String {
        for text in [characters, charactersIgnoringModifiers] {
            // 只收英文字母：同時按著 ⌃ 時 characters 會是控制字元，要跳過
            if let letter = text?.lowercased(), letter.count == 1, let c = letter.first, c.isASCII, c.isLetter { return letter }
        }
        // 少數鍵盤配置（例如土庫曼文沒有 C、V、X）按著 ⌘ 也沒有這個字母，退回用美式鍵盤的按鍵位置判斷
        return NSEvent.usKeyLetters[keyCode] ?? ""
    }

    /// SnapMark 用到的快捷鍵字母在美式鍵盤上的位置
    private static let usKeyLetters: [UInt16: String] = [0: "a", 1: "s", 6: "z", 7: "x", 8: "c", 9: "v", 17: "t"]
}
