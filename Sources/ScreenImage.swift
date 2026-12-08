import AppKit
import ImageIO
import ScreenCaptureKit

enum ScreenError: LocalizedError {
    case permission, notAvailable, capture

    var errorDescription: String? {
        switch self {
        case .permission: return "In Privacy & Security → Screen & System Audio Recording, use + to add this copy of MCQ Corner. Turn it on, then quit and reopen the app."
        case .notAvailable: return "MCQ Corner couldn’t find the display under your pointer."
        case .capture: return "The screen capture failed. Check the app’s screen recording permission."
        }
    }
}

@MainActor
enum ScreenImage {
    static var screenUnderPointer: NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
    }

    static func capture(_ screen: NSScreen) async throws -> Data {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { throw ScreenError.notAvailable }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw ScreenError.capture
        }
        guard let display = content.displays.first(where: { $0.displayID == id.uint32Value })
        else { throw ScreenError.notAvailable }

        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        let settings = SCStreamConfiguration()
        let width = max(1, CGDisplayPixelsWide(display.displayID))
        let height = max(1, CGDisplayPixelsHigh(display.displayID))
        let scale = min(1, 2400 / Double(max(width, height)))
        settings.width = max(1, Int(Double(width) * scale))
        settings.height = max(1, Int(Double(height) * scale))
        settings.showsCursor = false

        let image: CGImage
        do {
            image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: settings)
        } catch {
            throw ScreenError.capture
        }
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw ScreenError.capture }
        return png
    }

    static func sampleQuestion() throws -> Data {
        let image = NSImage(size: NSSize(width: 640, height: 340), flipped: true) { rect in
            NSColor.white.setFill()
            rect.fill()
            let problem = "Practice question\n\nWhat is 7 × 8?\n\nA. 49\nB. 54\nC. 56\nD. 63"
            (problem as NSString).draw(at: NSPoint(x: 24, y: 22), withAttributes: [
                .font: NSFont.systemFont(ofSize: 27),
                .foregroundColor: NSColor.black
            ])
            return true
        }
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:])
        else { throw ScreenError.capture }
        return png
    }

    static func loadScreenshot(_ url: URL) throws -> Data {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2400
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return png
    }
}
