import AppKit
import ScreenCaptureKit

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(number.uint32Value)
    }
}

struct CaptureRequest {
    let displayID: CGDirectDisplayID
    let width: Int   // 像素
    let height: Int  // 像素
}

enum CaptureError: LocalizedError {
    case noDisplay
    var errorDescription: String? { "找不到可以截取的螢幕。" }
}

/// 用 ScreenCaptureKit 把每個螢幕拍成一張圖（凍結畫面，之後在上面框選）
func captureDisplays(_ requests: [CaptureRequest]) async throws -> [CGDirectDisplayID: CGImage] {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    var result: [CGDirectDisplayID: CGImage] = [:]
    for request in requests {
        guard let display = content.displays.first(where: { $0.displayID == request.displayID }) else {
            continue
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.width = request.width
        config.height = request.height
        config.showsCursor = false
        config.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        result[request.displayID] = image
    }
    if result.isEmpty { throw CaptureError.noDisplay }
    return result
}
