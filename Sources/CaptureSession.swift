import AppKit

struct ScreenShot {
    let screen: NSScreen
    let image: CGImage
}

/// 凍結的螢幕畫面（用 layer 顯示）
final class BackdropView: NSView {
    private let image: CGImage

    init(frame: NSRect, image: CGImage) {
        self.image = image
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.contents = image
        layer?.contentsGravity = .resize
    }
}

/// 覆蓋在螢幕最上層的全螢幕視窗。用不會啟用 App 的 NSPanel，鍵盤（Esc、Enter）一定能用。
final class OverlayWindow: NSPanel {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isFloatingPanel = true
        setFrame(screen.frame, display: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// 截圖完成後要做的事
enum OutputAction {
    case copy
    case save
    case recognizeText
}

/// 一次截圖：每個螢幕一個覆蓋視窗
@MainActor
final class CaptureSession {
    /// 結束時回傳圖片（取消則為 nil）與它的大小（點）
    var onFinish: ((CGImage?, NSSize, OutputAction) -> Void)?
    private var windows: [OverlayWindow] = []
    private var views: [SelectionView] = []
    private var finished = false

    init(shots: [ScreenShot]) {
        for shot in shots {
            let screen = shot.screen
            let window = OverlayWindow(screen: screen)
            let frame = NSRect(origin: .zero, size: screen.frame.size)
            let container = BackdropView(frame: frame, image: shot.image)
            let view = SelectionView(frame: frame, image: shot.image)
            view.autoresizingMask = [.width, .height]
            view.session = self
            container.addSubview(view)
            window.contentView = container
            windows.append(window)
            views.append(view)
        }
    }

    func show() {
        NSApp.activate()
        let mouse = NSEvent.mouseLocation
        var keyIndex = 0
        for (i, window) in windows.enumerated() {
            window.orderFrontRegardless()
            if window.frame.contains(mouse) { keyIndex = i }
        }
        guard windows.indices.contains(keyIndex) else { return }
        windows[keyIndex].makeKeyAndOrderFront(nil)
        windows[keyIndex].makeFirstResponder(views[keyIndex])
        NSCursor.crosshair.set()
    }

    /// 某個螢幕開始框選：其他螢幕的框選清掉
    func viewBeganSelecting(_ active: SelectionView) {
        for v in views where v !== active { v.reset() }
        if let i = views.firstIndex(where: { $0 === active }) {
            windows[i].makeKey()
            windows[i].makeFirstResponder(active)
        }
    }

    /// ⌘A：選取滑鼠所在的螢幕。鍵盤事件只會送到 key window，不一定是滑鼠現在所在的螢幕
    func selectWholeScreenUnderMouse(fallback: SelectionView) {
        let mouse = NSEvent.mouseLocation
        let index = windows.firstIndex(where: { $0.frame.contains(mouse) })
        (index.map { views[$0] } ?? fallback).selectWholeScreen()
    }

    func finish(image: CGImage?, size: NSSize, action: OutputAction) {
        guard !finished else { return }
        finished = true
        for w in windows { w.orderOut(nil) }
        NSCursor.arrow.set()
        // 等目前的事件處理完再收尾
        Task { @MainActor in
            self.onFinish?(image, size, action)
            self.onFinish = nil
            self.views.removeAll()
            self.windows.removeAll()
        }
    }
}
