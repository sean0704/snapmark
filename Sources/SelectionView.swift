import AppKit

/// 單一螢幕上的截圖畫面：框選 → 標框線 → 複製（樣式參考 LINE）
final class SelectionView: NSView {
    weak var session: CaptureSession?

    private let baseCG: CGImage
    private let scale: CGFloat

    private var selection: NSRect = .zero
    private var dragStart: NSPoint = .zero
    private var isSelecting = false

    // 標框線
    private var shapeToolActive = false
    private var shapeKind: ShapeKind = .rect
    private var widthIndex = 1
    private var colorIndex = 0
    private var shapes: [Shape] = []
    private var redoStack: [Shape] = []
    private var drawing: Shape?

    private let toolbar = MainToolbar(frame: .zero)
    private let optionsPanel = ShapeOptionsPanel(frame: .zero)

    init(frame: NSRect, image: CGImage) {
        self.baseCG = image
        self.scale = frame.width > 0 ? CGFloat(image.width) / frame.width : 1
        super.init(frame: frame)

        toolbar.onUndo = { [weak self] in self?.undo() }
        toolbar.onRedo = { [weak self] in self?.redo() }
        toolbar.onShapeTool = { [weak self] in self?.toggleShapeTool() }
        toolbar.onClose = { [weak self] in self?.cancel() }
        toolbar.onCopy = { [weak self] in self?.copySelection() }
        toolbar.onSave = { [weak self] in self?.saveSelection() }
        optionsPanel.onShape = { [weak self] kind in
            self?.shapeKind = kind
            self?.refreshToolbars()
        }
        optionsPanel.onWidth = { [weak self] i in
            self?.widthIndex = i
            self?.refreshToolbars()
        }
        optionsPanel.onColor = { [weak self] i in
            self?.colorIndex = i
            self?.refreshToolbars()
        }

        toolbar.isHidden = true
        optionsPanel.isHidden = true
        addSubview(toolbar)
        addSubview(optionsPanel)
        refreshToolbars()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// 另一個螢幕開始框選時，清掉這個螢幕的狀態
    func reset() {
        selection = .zero
        isSelecting = false
        drawing = nil
        shapes.removeAll()
        redoStack.removeAll()
        shapeToolActive = false
        toolbar.isHidden = true
        optionsPanel.isHidden = true
        refreshToolbars()
        needsDisplay = true
    }

    private var hasSelection: Bool { selection.width > 0 && selection.height > 0 }

    // MARK: - 繪圖

    override func draw(_ dirtyRect: NSRect) {
        // 底圖由 BackdropView 顯示；這裡畫半透明遮罩、框線標註、選取框
        let dim = NSBezierPath(rect: bounds)
        if hasSelection {
            dim.append(NSBezierPath(rect: selection))
            dim.windingRule = .evenOdd
        }
        NSColor(calibratedWhite: 0, alpha: 0.35).setFill()
        dim.fill()

        guard hasSelection else {
            drawHint()
            return
        }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: selection).addClip()
        for shape in shapes { shape.draw() }
        drawing?.draw()
        NSGraphicsContext.restoreGraphicsState()

        let border = NSBezierPath(rect: selection.insetBy(dx: -0.5, dy: -0.5))
        border.lineWidth = 1
        ShapeStyle.blue.setStroke()
        border.stroke()
        ShapeStyle.blue.setFill()
        for corner in [NSPoint(x: selection.minX, y: selection.minY), NSPoint(x: selection.maxX, y: selection.minY),
                       NSPoint(x: selection.minX, y: selection.maxY), NSPoint(x: selection.maxX, y: selection.maxY)] {
            NSBezierPath(rect: NSRect(x: corner.x - 3, y: corner.y - 3, width: 6, height: 6)).fill()
        }
        if isSelecting { drawSizeLabel() }
    }

    private func drawHint() {
        let text = "拖曳滑鼠框選範圍　·　Esc 取消"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let box = NSRect(x: bounds.midX - size.width / 2 - 14, y: bounds.midY - size.height / 2 - 8,
                         width: size.width + 28, height: size.height + 16)
        NSColor(calibratedWhite: 0, alpha: 0.6).setFill()
        NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        (text as NSString).draw(at: NSPoint(x: box.minX + 14, y: box.minY + 8), withAttributes: attrs)
    }

    private func drawSizeLabel() {
        let text = "\(Int((selection.width * scale).rounded())) × \(Int((selection.height * scale).rounded()))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var origin = NSPoint(x: selection.minX, y: selection.maxY + 4)
        if origin.y + size.height + 4 > bounds.maxY { origin.y = selection.maxY - size.height - 8 }
        origin.x = min(max(origin.x, bounds.minX + 2), bounds.maxX - size.width - 10)
        let box = NSRect(x: origin.x, y: origin.y, width: size.width + 8, height: size.height + 4)
        NSColor(calibratedWhite: 0, alpha: 0.75).setFill()
        NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3).fill()
        (text as NSString).draw(at: NSPoint(x: box.minX + 4, y: box.minY + 2), withAttributes: attrs)
    }

    // MARK: - 滑鼠

    private func point(_ event: NSEvent) -> NSPoint {
        let p = convert(event.locationInWindow, from: nil)
        return NSPoint(x: min(max(p.x, bounds.minX), bounds.maxX), y: min(max(p.y, bounds.minY), bounds.maxY))
    }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)

        if shapeToolActive && hasSelection {
            // 標框線模式：只在選取框內畫，框外點擊不做事
            guard selection.contains(p) else { return }
            drawing = Shape(kind: shapeKind, start: p, end: p,
                            color: ShapeStyle.palette[colorIndex], width: ShapeStyle.widths[widthIndex])
            optionsPanel.isHidden = true
            needsDisplay = true
            return
        }

        // 一般模式：重新框選（之前畫的框線會清掉）
        session?.viewBeganSelecting(self)
        shapes.removeAll()
        redoStack.removeAll()
        dragStart = p
        selection = .zero
        isSelecting = true
        toolbar.isHidden = true
        optionsPanel.isHidden = true
        NSCursor.crosshair.set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let p = point(event)
        if var shape = drawing {
            var end = NSPoint(x: min(max(p.x, selection.minX), selection.maxX),
                              y: min(max(p.y, selection.minY), selection.maxY))
            if event.modifierFlags.contains(.shift) {
                end = constrained(shape.kind, from: shape.start, to: end)
            }
            shape.end = end
            drawing = shape
        } else if isSelecting {
            selection = rectBetween(dragStart, p)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let shape = drawing {
            drawing = nil
            if shape.isMeaningful {
                shapes.append(shape)
                redoStack.removeAll()
            }
            refreshToolbars()
        } else if isSelecting {
            isSelecting = false
            if selection.width < 4 || selection.height < 4 {
                selection = .zero // 太小就當作沒選
            } else {
                selection = selection.integral.intersection(bounds)
                showToolbar()
            }
        }
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) {
        cancel()
    }

    // MARK: - 工具列

    private func showToolbar() {
        let size = toolbar.frame.size
        // 跟 LINE 一樣：工具列右邊對齊選取框右邊，放在選取框正下方
        var x = selection.maxX - size.width
        x = min(max(x, bounds.minX + 4), bounds.maxX - size.width - 4)
        var y = selection.minY - size.height - 10
        if y < bounds.minY + 4 {
            y = selection.maxY + 28
            if y + size.height > bounds.maxY - 4 { y = selection.minY + 8 }
        }
        toolbar.frame.origin = NSPoint(x: x, y: y)
        toolbar.isHidden = false
        refreshToolbars()
    }

    private func toggleShapeTool() {
        if shapeToolActive && optionsPanel.isHidden {
            optionsPanel.isHidden = false // 已在畫框線：再按一次只是叫出設定面板
        } else {
            shapeToolActive.toggle()
            optionsPanel.isHidden = !shapeToolActive
        }
        if !optionsPanel.isHidden { positionOptionsPanel() }
        refreshToolbars()
        needsDisplay = true
    }

    /// 設定面板放在「標框線」按鈕的正上方（上面沒空間就放下方）
    private func positionOptionsPanel() {
        let size = optionsPanel.frame.size
        let button = toolbar.shapeButton.frame
        var x = toolbar.frame.minX + button.midX - size.width / 2
        x = min(max(x, bounds.minX + 4), bounds.maxX - size.width - 4)
        var y = toolbar.frame.maxY + 8
        if y + size.height > bounds.maxY - 4 { y = toolbar.frame.minY - size.height - 8 }
        optionsPanel.frame.origin = NSPoint(x: x, y: y)
    }

    private func refreshToolbars() {
        toolbar.update(canUndo: !shapes.isEmpty, canRedo: !redoStack.isEmpty, shape: shapeKind,
                       color: ShapeStyle.palette[colorIndex], active: shapeToolActive)
        optionsPanel.update(shape: shapeKind, widthIndex: widthIndex, colorIndex: colorIndex)
    }

    private func undo() {
        guard let last = shapes.popLast() else { return }
        redoStack.append(last)
        refreshToolbars()
        needsDisplay = true
    }

    private func redo() {
        guard let shape = redoStack.popLast() else { return }
        shapes.append(shape)
        refreshToolbars()
        needsDisplay = true
    }

    // MARK: - 鍵盤

    override func keyDown(with event: NSEvent) {
        if !handleKey(event) { super.keyDown(with: event) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), handleKey(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: // Esc
            cancel()
            return true
        case 36, 76: // Return / Enter
            if !toolbar.isHidden { copySelection() }
            return true
        default:
            break
        }
        let flags = event.modifierFlags
        guard flags.contains(.command) else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() ?? "" {
        case "z":
            if flags.contains(.shift) { redo() } else { undo() }
            return true
        case "c":
            if !toolbar.isHidden { copySelection() }
            return true
        case "s":
            if !toolbar.isHidden { saveSelection() }
            return true
        default:
            return false
        }
    }

    // MARK: - 輸出

    private func cancel() {
        session?.finish(image: nil, size: .zero, action: .copy)
    }

    private func copySelection() {
        guard hasSelection else { return }
        session?.finish(image: renderSelection(), size: selection.size, action: .copy)
    }

    private func saveSelection() {
        guard hasSelection else { return }
        session?.finish(image: renderSelection(), size: selection.size, action: .save)
    }

    /// 以原始解析度（Retina 為 2 倍）輸出選取範圍，框線一起畫進去
    private func renderSelection() -> CGImage? {
        // CGImage 的像素座標原點在左上角；view 的原點在左下角
        let pixelRect = CGRect(x: selection.minX * scale,
                               y: (bounds.height - selection.maxY) * scale,
                               width: selection.width * scale,
                               height: selection.height * scale).integral
        guard let cropped = baseCG.cropping(to: pixelRect) else { return nil }
        if shapes.isEmpty { return cropped }

        let width = cropped.width, height = cropped.height
        func makeContext(_ space: CGColorSpace) -> CGContext? {
            CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = cropped.colorSpace.flatMap(makeContext) ?? makeContext(srgb) else { return cropped }

        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
        // 把 view 座標（點）對應到圖片像素
        ctx.scaleBy(x: CGFloat(width) / selection.width, y: CGFloat(height) / selection.height)
        ctx.translateBy(x: -selection.minX, y: -selection.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        for shape in shapes { shape.draw() }
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage() ?? cropped
    }
}
