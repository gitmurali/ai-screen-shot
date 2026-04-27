import AppKit
import ScreenCaptureKit
import Foundation

typealias AreaSelectorCompletion = (CGRect?, CGDirectDisplayID) -> Void

class AreaSelectorView: NSView {

    private var startPoint: NSPoint = .zero
    private var currentPoint: NSPoint = .zero
    private var isDragging = false
    private var completion: AreaSelectorCompletion?
    var fullScreenCapture: CGImage?   // set asynchronously by controller after SCK capture
    private var magnifierView: MagnifierView?

    static func show(mode: AreaSelectorWindowController.Mode = .capture, completion: @escaping AreaSelectorCompletion) {
        AreaSelectorWindowController.shared.show(mode: mode, completion: completion)
    }

    init(frame: NSRect, completion: @escaping AreaSelectorCompletion) {
        self.completion = completion
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        if let bg = fullScreenCapture {
            NSGraphicsContext.current?.cgContext.draw(bg, in: bounds)
        }
        
        NSColor.black.withAlphaComponent(isDragging ? 0.2 : 0.35).setFill()
        dirtyRect.fill()

        if isDragging {
            let sel = normalizedSelectionRect()
            NSGraphicsContext.current?.cgContext.clear(sel)

            let bp = NSBezierPath(rect: sel)
            NSColor.systemBlue.withAlphaComponent(0.9).setStroke()
            bp.lineWidth = 2.0
            bp.stroke()

            drawHandles(in: sel)
            drawDimensionsLabel(for: sel)
        }
    }

    private func drawHandles(in rect: NSRect) {
        let s: CGFloat = 8
        NSColor.white.setFill()
        NSColor.systemBlue.setStroke()
        let pts: [NSPoint] = [
            rect.origin,
            NSPoint(x: rect.maxX, y: rect.minY),
            NSPoint(x: rect.minX, y: rect.maxY),
            NSPoint(x: rect.maxX, y: rect.maxY),
            NSPoint(x: rect.midX, y: rect.minY),
            NSPoint(x: rect.midX, y: rect.maxY),
            NSPoint(x: rect.minX, y: rect.midY),
            NSPoint(x: rect.maxX, y: rect.midY)
        ]
        for p in pts {
            let r = NSRect(x: p.x - s/2, y: p.y - s/2, width: s, height: s)
            let oval = NSBezierPath(ovalIn: r)
            oval.fill(); oval.lineWidth = 1; oval.stroke()
        }
    }

    private func drawDimensionsLabel(for rect: NSRect) {
        let text = " \(Int(rect.width)) × \(Int(rect.height)) "
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor.black.withAlphaComponent(0.7)
        ]
        let sz = text.size(withAttributes: attrs)
        var lx = rect.midX - sz.width / 2
        var ly = rect.minY - sz.height - 6
        if ly < 4 { ly = rect.maxY + 6 }
        lx = max(4, min(bounds.width - sz.width - 4, lx))
        text.draw(at: NSPoint(x: lx, y: ly), withAttributes: attrs)
    }

    private func normalizedSelectionRect() -> NSRect {
        NSRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        )
    }

    // MARK: - Mouse Events

    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        currentPoint = startPoint
        isDragging = true
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        isDragging = true
        needsDisplay = true
        updateMagnifier(at: currentPoint)
    }

    override func mouseUp(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        isDragging = false
        removeMagnifier()

        let sel = normalizedSelectionRect()
        guard sel.width > 5, sel.height > 5 else {
            completion?(nil, CGMainDisplayID())
            AreaSelectorWindowController.shared.dismiss()
            return
        }

        AreaSelectorWindowController.shared.dismiss()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            guard let self = self else { return }
            let screen = NSScreen.main!
            let screenH = screen.frame.height
            // Convert from NSView bottom-left origin to display top-left origin for CGImage/SCK
            let cgRect = CGRect(
                x: sel.origin.x,
                y: screenH - sel.origin.y - sel.height,
                width: sel.width,
                height: sel.height
            )
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            let displayID = screen.deviceDescription[key] as? CGDirectDisplayID ?? CGMainDisplayID()
            self.completion?(cgRect, displayID)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // ESC
            removeMagnifier()
            AreaSelectorWindowController.shared.dismiss()
            completion?(nil, CGMainDisplayID())
        }
    }

    private func removeMagnifier() {
        magnifierView?.removeFromSuperview()
        magnifierView = nil
    }

    private func updateMagnifier(at point: NSPoint) {
        if magnifierView == nil {
            let mv = MagnifierView(frame: NSRect(x: 0, y: 0, width: 160, height: 120))
            addSubview(mv)
            magnifierView = mv
        }
        var mx = point.x + 20
        var my = point.y + 20
        if mx + 160 > bounds.width { mx = point.x - 180 }
        if my + 120 > bounds.height { my = point.y - 140 }
        magnifierView?.frame = NSRect(x: mx, y: my, width: 160, height: 120)
        magnifierView?.update(screenCapture: fullScreenCapture, at: point, screenHeight: bounds.height)
        magnifierView?.needsDisplay = true
    }
}

// MARK: - Magnifier
class MagnifierView: NSView {
    private var cropImage: CGImage?
    private var coordText: String = ""

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        NSColor.white.withAlphaComponent(0.25).setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8).stroke()

        if let img = cropImage {
            let ir = NSRect(x: 4, y: 22, width: bounds.width - 8, height: bounds.height - 26)
            NSGraphicsContext.current?.imageInterpolation = .none
            NSImage(cgImage: img, size: ir.size).draw(in: ir)

            NSColor.red.withAlphaComponent(0.8).setStroke()
            let h = NSBezierPath(); h.move(to: NSPoint(x: ir.minX, y: ir.midY)); h.line(to: NSPoint(x: ir.maxX, y: ir.midY)); h.lineWidth = 1; h.stroke()
            let v = NSBezierPath(); v.move(to: NSPoint(x: ir.midX, y: ir.minY)); v.line(to: NSPoint(x: ir.midX, y: ir.maxY)); v.lineWidth = 1; v.stroke()
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular),
            .foregroundColor: NSColor.white
        ]
        coordText.draw(at: NSPoint(x: 8, y: 5), withAttributes: attrs)
    }

    func update(screenCapture: CGImage?, at point: NSPoint, screenHeight: CGFloat) {
        coordText = "\(Int(point.x)), \(Int(point.y))"
        guard let full = screenCapture else { needsDisplay = true; return }
        let regionSize: CGFloat = 24
        let cx = point.x - regionSize / 2
        let cy = screenHeight - point.y - regionSize / 2
        let cropRect = CGRect(x: max(0, cx), y: max(0, cy), width: regionSize, height: regionSize)
        cropImage = full.cropping(to: cropRect)
    }
}

// MARK: - Window Controller
class AreaSelectorWindowController: NSObject {
    static let shared = AreaSelectorWindowController()
    private var window: NSPanel?
    private var selectorView: AreaSelectorView?

    enum Mode { case capture, ocr }

    func show(mode: Mode = .capture, completion: @escaping AreaSelectorCompletion) {
        guard let screen = NSScreen.main else { completion(nil, CGMainDisplayID()); return }

        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = AreaSelectorView(frame: screen.frame, completion: completion)
        panel.contentView = view
        panel.makeFirstResponder(view)
        panel.orderFrontRegardless()
        NSCursor.crosshair.set()

        self.window = panel
        self.selectorView = view

        // Asynchronously capture screen for magnifier
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let displayID = screen.deviceDescription[key] as? CGDirectDisplayID ?? CGMainDisplayID()
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                if let display = content.displays.first(where: { $0.displayID == displayID }) {
                    let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
                    let config = SCStreamConfiguration()
                    config.width = display.width
                    config.height = display.height
                    let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    await MainActor.run { [weak self] in
                        self?.selectorView?.fullScreenCapture = cgImage
                    }
                }
            } catch {
                // Magnifier will work without background image
            }
        }
    }

    func dismiss() {
        window?.orderOut(nil)
        window = nil
        selectorView = nil
        NSCursor.arrow.set()
    }
}
