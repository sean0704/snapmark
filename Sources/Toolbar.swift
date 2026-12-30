import AppKit

/// 白色小方框，裡面放一排按鈕（樣式參考 LINE 截圖）
class WhiteBar: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        layer?.cornerRadius = 4
        layer?.borderColor = NSColor(calibratedWhite: 0, alpha: 0.15).cgColor
        layer?.borderWidth = 0.5
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.25
        layer?.shadowRadius = 4
        layer?.shadowOffset = CGSize(width: 0, height: -1)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // 吃掉點在空白處的滑鼠事件，不要傳到底下的截圖畫面
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    static func makeButton(image: NSImage?, tip: String, target: AnyObject, action: Selector) -> NSButton {
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: 36, height: 32))
        button.title = ""
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.toolTip = tip
        button.target = target
        button.action = action
        button.image = image
        button.contentTintColor = ShapeStyle.iconGray
        return button
    }

    static func symbol(_ name: String, _ tip: String) -> NSImage? {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: tip) else { return nil }
        return image.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)) ?? image
    }

    /// 依序橫向排好按鈕；nil 代表分隔線
    func layout(_ items: [NSView?]) -> NSSize {
        let padding: CGFloat = 4
        var x = padding
        var height: CGFloat = 0
        for item in items {
            if let v = item {
                v.frame.origin = NSPoint(x: x, y: padding)
                addSubview(v)
                x += v.frame.width
                height = max(height, v.frame.height)
            } else {
                let line = NSView(frame: NSRect(x: x + 3, y: padding + 7, width: 1, height: 18))
                line.wantsLayer = true
                line.layer?.backgroundColor = NSColor(calibratedWhite: 0, alpha: 0.15).cgColor
                addSubview(line)
                x += 7
            }
        }
        let size = NSSize(width: x + padding, height: height + padding * 2)
        frame.size = size
        return size
    }
}

/// 選取框下方的主工具列：復原、重做 | 標框線、辨識文字 | 關閉、複製、存檔
final class MainToolbar: WhiteBar {
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var onShapeTool: (() -> Void)?
    var onText: (() -> Void)?
    var onClose: (() -> Void)?
    var onCopy: (() -> Void)?
    var onSave: (() -> Void)?

    private var undoButton: NSButton!
    private var redoButton: NSButton!
    private(set) var shapeButton: NSButton!

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        undoButton = WhiteBar.makeButton(image: WhiteBar.symbol("arrow.uturn.backward", "復原"),
                                         tip: "復原 (⌘Z)", target: self, action: #selector(undoPressed))
        redoButton = WhiteBar.makeButton(image: WhiteBar.symbol("arrow.uturn.forward", "重做"),
                                         tip: "重做 (⇧⌘Z)", target: self, action: #selector(redoPressed))
        shapeButton = WhiteBar.makeButton(image: nil, tip: "標框線", target: self, action: #selector(shapePressed))
        let text = WhiteBar.makeButton(image: WhiteBar.symbol("text.viewfinder", "辨識文字"),
                                       tip: "辨識文字 (⌘T)", target: self, action: #selector(textPressed))
        let close = WhiteBar.makeButton(image: WhiteBar.symbol("xmark", "關閉"),
                                        tip: "關閉 (Esc)", target: self, action: #selector(closePressed))
        let copy = WhiteBar.makeButton(image: WhiteBar.symbol("doc.on.doc", "複製"),
                                       tip: "複製到剪貼簿 (Enter 或 ⌘C)", target: self, action: #selector(copyPressed))
        let save = WhiteBar.makeButton(image: WhiteBar.symbol("square.and.arrow.down", "存檔"),
                                       tip: "存檔 (⌘S)", target: self, action: #selector(savePressed))
        _ = layout([undoButton, redoButton, nil, shapeButton, text, nil, close, copy, save])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(canUndo: Bool, canRedo: Bool, shape: ShapeKind, color: NSColor, active: Bool) {
        undoButton.isEnabled = canUndo
        redoButton.isEnabled = canRedo
        undoButton.contentTintColor = canUndo ? ShapeStyle.iconGray : NSColor(calibratedWhite: 0.75, alpha: 1)
        redoButton.contentTintColor = canRedo ? ShapeStyle.iconGray : NSColor(calibratedWhite: 0.75, alpha: 1)
        shapeButton.image = ShapeIcons.shape(shape, color: active ? ShapeStyle.blue : ShapeStyle.iconGray, dot: color)
    }

    @objc private func undoPressed() { onUndo?() }
    @objc private func redoPressed() { onRedo?() }
    @objc private func shapePressed() { onShapeTool?() }
    @objc private func textPressed() { onText?() }
    @objc private func closePressed() { onClose?() }
    @objc private func copyPressed() { onCopy?() }
    @objc private func savePressed() { onSave?() }
}

/// 標框線的設定面板：上排形狀，下排粗細與顏色
final class ShapeOptionsPanel: WhiteBar {
    var onShape: ((ShapeKind) -> Void)?
    var onWidth: ((Int) -> Void)?
    var onColor: ((Int) -> Void)?

    private var shapeButtons: [NSButton] = []
    private var sizeButtons: [NSButton] = []
    private var colorButtons: [NSButton] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        for kind in ShapeKind.allCases {
            let b = WhiteBar.makeButton(image: nil, tip: kind.title, target: self, action: #selector(shapePressed(_:)))
            b.tag = kind.rawValue
            shapeButtons.append(b)
        }
        for i in 0..<3 {
            let b = WhiteBar.makeButton(image: nil, tip: ["細", "中", "粗"][i], target: self, action: #selector(sizePressed(_:)))
            b.frame.size.width = 28
            b.tag = i
            sizeButtons.append(b)
        }
        for i in 0..<ShapeStyle.palette.count {
            let b = WhiteBar.makeButton(image: nil, tip: "顏色", target: self, action: #selector(colorPressed(_:)))
            b.frame.size.width = 26
            b.tag = i
            colorButtons.append(b)
        }

        // 兩排：上排形狀（置左），下排粗細＋顏色
        let padding: CGFloat = 4
        let rowHeight: CGFloat = 32
        var x = padding
        for b in sizeButtons + colorButtons {
            if b === colorButtons.first { x += 6 }
            b.frame.origin = NSPoint(x: x, y: padding)
            addSubview(b)
            x += b.frame.width
        }
        let width = x + padding
        var sx = padding
        for b in shapeButtons {
            b.frame.origin = NSPoint(x: sx, y: padding + rowHeight)
            addSubview(b)
            sx += b.frame.width
        }
        frame.size = NSSize(width: width, height: padding * 2 + rowHeight * 2)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(shape: ShapeKind, widthIndex: Int, colorIndex: Int) {
        for b in shapeButtons {
            let kind = ShapeKind(rawValue: b.tag) ?? .rect
            b.image = ShapeIcons.shape(kind, color: kind == shape ? ShapeStyle.blue : ShapeStyle.iconGray)
        }
        for b in sizeButtons {
            b.image = ShapeIcons.sizeDot(b.tag, selected: b.tag == widthIndex)
        }
        for b in colorButtons {
            b.image = ShapeIcons.swatch(ShapeStyle.palette[b.tag], selected: b.tag == colorIndex)
        }
    }

    @objc private func shapePressed(_ sender: NSButton) {
        if let kind = ShapeKind(rawValue: sender.tag) { onShape?(kind) }
    }
    @objc private func sizePressed(_ sender: NSButton) { onWidth?(sender.tag) }
    @objc private func colorPressed(_ sender: NSButton) { onColor?(sender.tag) }
}
