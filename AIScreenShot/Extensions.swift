import AppKit
import Foundation

extension NSScreen {
    var displayID: CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return deviceDescription[key] as? CGDirectDisplayID ?? CGMainDisplayID()
    }
}

extension NSImage {
    var asCGImage: CGImage? {
        var rect = CGRect(origin: .zero, size: size)
        return cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    func resized(to targetSize: NSSize) -> NSImage {
        let newImage = NSImage(size: targetSize)
        newImage.lockFocus()
        draw(in: NSRect(origin: .zero, size: targetSize),
             from: NSRect(origin: .zero, size: size),
             operation: .copy, fraction: 1.0)
        newImage.unlockFocus()
        return newImage
    }

    func pngData() -> Data? {
        guard let tiff = tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    func jpegData(compressionFactor: CGFloat = 0.9) -> Data? {
        guard let tiff = tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: compressionFactor])
    }
}

extension CGRect {
    // Convert NSView/NSScreen rect (bottom-left origin) to CGDisplay rect (top-left origin)
    func toDisplayCoordinates(screenHeight: CGFloat) -> CGRect {
        CGRect(x: origin.x, y: screenHeight - origin.y - height, width: width, height: height)
    }
}

extension NSColor {
    static let captureOverlay = NSColor.black.withAlphaComponent(0.3)
    static let selectionBorder = NSColor.systemBlue
}

extension NSSound {
    static func playCapture() {
        NSSound(named: "Screenshot")?.play()
    }
}
