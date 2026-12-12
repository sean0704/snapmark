import AppKit

enum ShapeKind: Int, CaseIterable {
    case rect = 0
    case ellipse
    case line

    var title: String {
        switch self {
        case .rect: return "矩形"
        case .ellipse: return "圓形"
        case .line: return "直線"
        }
    }
}

/// 標註樣式設定（目前選的形狀、粗細、顏色）
enum ShapeStyle {
    static let widths: [CGFloat] = [2, 4, 7]
    static let palette: [NSColor] = [
        NSColor(srgbRed: 1.0, green: 0.0, blue: 0.0, alpha: 1), // 紅（預設，跟 LINE 一樣）
        .systemOrange, .systemYellow, .systemGreen, .systemBlue, .white, .black,
    ]
    static let blue = NSColor(srgbRed: 0.25, green: 0.52, blue: 0.96, alpha: 1)
    static let iconGray = NSColor(calibratedWhite: 0.25, alpha: 1)
}

struct Shape {
    var kind: ShapeKind
    var start: NSPoint
    var end: NSPoint
    var color: NSColor
    var width: CGFloat

    var isMeaningful: Bool { hypot(end.x - start.x, end.y - start.y) > 3 }

    /// 畫到目前的 NSGraphicsContext
    func draw() {
        let path: NSBezierPath
        switch kind {
        case .rect:
            path = NSBezierPath(rect: rectBetween(start, end))
            path.lineJoinStyle = .miter
        case .ellipse:
            path = NSBezierPath(ovalIn: rectBetween(start, end))
        case .line:
            path = NSBezierPath()
            path.move(to: start)
            path.line(to: end)
            path.lineCapStyle = .round
        }
        path.lineWidth = width
        color.setStroke()
        path.stroke()
    }
}

func rectBetween(_ a: NSPoint, _ b: NSPoint) -> NSRect {
    NSRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
}

/// 按住 Shift：矩形／圓形變正方形／正圓，直線鎖 45 度
func constrained(_ kind: ShapeKind, from start: NSPoint, to end: NSPoint) -> NSPoint {
    let dx = end.x - start.x, dy = end.y - start.y
    switch kind {
    case .rect, .ellipse:
        let side = max(abs(dx), abs(dy))
        return NSPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
    case .line:
        let angle = atan2(dy, dx)
        let snapped = (angle / (.pi / 4)).rounded() * (.pi / 4)
        let length = hypot(dx, dy)
        return NSPoint(x: start.x + cos(snapped) * length, y: start.y + sin(snapped) * length)
    }
}

/// 自己畫的小圖示（形狀、粗細、顏色），不依賴 SF Symbols
enum ShapeIcons {
    static func shape(_ kind: ShapeKind, color: NSColor, dot: NSColor? = nil) -> NSImage {
        NSImage(size: NSSize(width: 22, height: 22), flipped: false) { _ in
            let r = NSRect(x: 4, y: 5, width: 13, height: 13)
            let path: NSBezierPath
            switch kind {
            case .rect: path = NSBezierPath(rect: r)
            case .ellipse: path = NSBezierPath(ovalIn: r)
            case .line:
                path = NSBezierPath()
                path.move(to: NSPoint(x: 3, y: 11.5))
                path.line(to: NSPoint(x: 18, y: 11.5))
            }
            path.lineWidth = 2
            color.setStroke()
            path.stroke()
            if let dot = dot {
                dot.setFill()
                NSBezierPath(rect: NSRect(x: 17, y: 2, width: 4, height: 4)).fill()
            }
            return true
        }
    }

    static func sizeDot(_ index: Int, selected: Bool) -> NSImage {
        let diameter: CGFloat = [4, 7, 10][index]
        return NSImage(size: NSSize(width: 22, height: 22), flipped: false) { rect in
            (selected ? ShapeStyle.blue : NSColor(calibratedWhite: 0.45, alpha: 1)).setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2,
                                        width: diameter, height: diameter)).fill()
            return true
        }
    }

    static func swatch(_ color: NSColor, selected: Bool) -> NSImage {
        NSImage(size: NSSize(width: 22, height: 22), flipped: false) { rect in
            let box = rect.insetBy(dx: 4, dy: 4)
            color.setFill()
            NSBezierPath(rect: box).fill()
            NSColor(calibratedWhite: 0, alpha: 0.25).setStroke()
            let outline = NSBezierPath(rect: box.insetBy(dx: 0.5, dy: 0.5))
            outline.lineWidth = 1
            outline.stroke()
            if selected {
                let ring = NSBezierPath(rect: rect.insetBy(dx: 1.5, dy: 1.5))
                ring.lineWidth = 1.5
                ShapeStyle.blue.setStroke()
                ring.stroke()
            }
            return true
        }
    }
}
