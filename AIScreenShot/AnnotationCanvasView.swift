import AppKit
import Foundation

// MARK: - Tool types
enum AnnotationToolType: Equatable {
    case select
    case arrow
    case rectangle
    case ellipse
    case line
    case text
    case highlight
    case blur
    case pencil
    case stepCounter
    case spotlight
}

struct AnnotationColor {
    var r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat
    var nsColor: NSColor { NSColor(red: r, green: g, blue: b, alpha: a) }
    static let red     = AnnotationColor(r: 0.96, g: 0.26, b: 0.21, a: 1)
    static let blue    = AnnotationColor(r: 0.13, g: 0.59, b: 0.95, a: 1)
    static let green   = AnnotationColor(r: 0.30, g: 0.69, b: 0.31, a: 1)
    static let yellow  = AnnotationColor(r: 1.00, g: 0.92, b: 0.23, a: 1)
    static let white   = AnnotationColor(r: 1, g: 1, b: 1, a: 1)
    static let black   = AnnotationColor(r: 0, g: 0, b: 0, a: 1)
}

// MARK: - Shape model
class AnnotationShape {
    var type: AnnotationToolType
    var startPoint: NSPoint
    var endPoint: NSPoint
    var color: AnnotationColor
    var lineWidth: CGFloat
    var text: String
    var font: NSFont
    var stepNumber: Int
    var points: [NSPoint]
    var isSelected: Bool = false

    init(type: AnnotationToolType, start: NSPoint, color: AnnotationColor, lineWidth: CGFloat) {
        self.type = type
        self.startPoint = start
        self.endPoint = start
        self.color = color
        self.lineWidth = lineWidth
        self.text = ""
        self.font = NSFont.boldSystemFont(ofSize: 16)
        self.stepNumber = 1
        self.points = [start]
    }

    var bounds: NSRect {
        if type == .pencil {
            guard !points.isEmpty else { return .zero }
            var minX = points[0].x, maxX = points[0].x
            var minY = points[0].y, maxY = points[0].y
            for p in points {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minY = min(minY, p.y); maxY = max(maxY, p.y)
            }
            return NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).insetBy(dx: -lineWidth, dy: -lineWidth)
        }
        let rect = NSRect(x: min(startPoint.x, endPoint.x), y: min(startPoint.y, endPoint.y),
                          width: abs(startPoint.x - endPoint.x), height: abs(startPoint.y - endPoint.y))
        return rect.insetBy(dx: -lineWidth, dy: -lineWidth)
    }

    func contains(_ point: NSPoint) -> Bool {
        return bounds.contains(point)
    }

    func move(by delta: NSSize) {
        startPoint.x += delta.width
        startPoint.y += delta.height
        endPoint.x += delta.width
        endPoint.y += delta.height
        if type == .pencil {
            points = points.map { NSPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
        }
    }
}

// MARK: - Annotation Canvas
class AnnotationCanvasView: NSView {
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var currentTool: AnnotationToolType = .arrow
    var currentColor: AnnotationColor = .red
    var currentLineWidth: CGFloat = 3.0
    var onShapeAdded: (() -> Void)?

    private(set) var shapes: [AnnotationShape] = []
    private var activeShape: AnnotationShape?
    private var selectedShape: AnnotationShape?
    private var lastMousePoint: NSPoint = .zero
    private var undoneShapes: [AnnotationShape] = []
    private var textEditor: NSTextField?
    private var stepCounter: Int = 1

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = CGColor.clear
    }
    required init?(coder: NSCoder) { fatalError() }

    private var isRendering = false

    private func redrawLayer() {
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !isRendering else { return }
        isRendering = true
        defer { isRendering = false }
        for shape in shapes {
            drawShape(shape)
            if shape.isSelected {
                drawSelectionHighlight(for: shape)
            }
        }
        if let active = activeShape { drawShape(active) }
    }

    private func drawSelectionHighlight(for shape: AnnotationShape) {
        let path = NSBezierPath(rect: shape.bounds.insetBy(dx: -2, dy: -2))
        NSColor.systemBlue.withAlphaComponent(0.5).setStroke()
        path.lineWidth = 1.0
        let dash: [CGFloat] = [4, 4]
        path.setLineDash(dash, count: 2, phase: 0)
        path.stroke()
        
        // Draw handles
        let handleSize: CGFloat = 6
        let bounds = shape.bounds
        let handles = [
            NSPoint(x: bounds.minX, y: bounds.minY),
            NSPoint(x: bounds.maxX, y: bounds.minY),
            NSPoint(x: bounds.minX, y: bounds.maxY),
            NSPoint(x: bounds.maxX, y: bounds.maxY)
        ]
        NSColor.systemBlue.setFill()
        for p in handles {
            NSRect(x: p.x - handleSize/2, y: p.y - handleSize/2, width: handleSize, height: handleSize).fill()
        }
    }

    // MARK: - Shape drawing

    private func drawShape(_ shape: AnnotationShape) {
        let color = shape.color.nsColor
        let rect = normalizedRect(from: shape.startPoint, to: shape.endPoint)

        switch shape.type {

        case .arrow:
            drawArrow(from: shape.startPoint, to: shape.endPoint, color: color, width: shape.lineWidth)

        case .rectangle:
            let path = NSBezierPath(rect: rect)
            color.setStroke()
            path.lineWidth = shape.lineWidth
            path.stroke()

        case .ellipse:
            let path = NSBezierPath(ovalIn: rect)
            color.setStroke()
            path.lineWidth = shape.lineWidth
            path.stroke()

        case .line:
            let path = NSBezierPath()
            path.move(to: shape.startPoint)
            path.line(to: shape.endPoint)
            color.setStroke()
            path.lineWidth = shape.lineWidth
            path.stroke()

        case .highlight:
            NSColor(red: shape.color.r, green: shape.color.g, blue: shape.color.b, alpha: 0.4).setFill()
            NSBezierPath(rect: rect).fill()

        case .blur:
            drawBlur(in: rect)

        case .pencil:
            if shape.points.count > 1 {
                let path = NSBezierPath()
                path.move(to: shape.points[0])
                for pt in shape.points.dropFirst() { path.line(to: pt) }
                color.setStroke()
                path.lineWidth = shape.lineWidth
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.stroke()
            }

        case .text:
            let attrs: [NSAttributedString.Key: Any] = [
                .font: shape.font,
                .foregroundColor: color
            ]
            shape.text.draw(at: shape.startPoint, withAttributes: attrs)

        case .stepCounter:
            let circleSize: CGFloat = 28
            let circleRect = NSRect(x: shape.startPoint.x - circleSize/2,
                                    y: shape.startPoint.y - circleSize/2,
                                    width: circleSize, height: circleSize)
            color.setFill()
            NSBezierPath(ovalIn: circleRect).fill()
            let num = "\(shape.stepNumber)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 14),
                .foregroundColor: NSColor.white
            ]
            let sz = num.size(withAttributes: attrs)
            num.draw(at: NSPoint(x: shape.startPoint.x - sz.width/2,
                                  y: shape.startPoint.y - sz.height/2), withAttributes: attrs)

        case .spotlight:
            let fullRect = bounds
            NSColor.black.withAlphaComponent(0.55).setFill()
            let fullPath = NSBezierPath(rect: fullRect)
            let spotPath = NSBezierPath(ovalIn: rect)
            fullPath.append(spotPath)
            fullPath.windingRule = .evenOdd
            fullPath.fill()

        case .select:
            break
        }
    }

    private func drawArrow(from start: NSPoint, to end: NSPoint, color: NSColor, width: CGFloat) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        color.setStroke()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.stroke()

        let angle = atan2(end.y - start.y, end.x - start.x)
        let arrowLength: CGFloat = max(14, width * 3.5)
        let arrowAngle: CGFloat = .pi / 6
        let tip1 = NSPoint(x: end.x - arrowLength * cos(angle - arrowAngle),
                           y: end.y - arrowLength * sin(angle - arrowAngle))
        let tip2 = NSPoint(x: end.x - arrowLength * cos(angle + arrowAngle),
                           y: end.y - arrowLength * sin(angle + arrowAngle))
        let head = NSBezierPath()
        head.move(to: end); head.line(to: tip1)
        head.move(to: end); head.line(to: tip2)
        color.setStroke()
        head.lineWidth = width
        head.lineCapStyle = .round
        head.stroke()
    }

    private func drawBlur(in rect: NSRect) {
        guard let bmp = bitmapImageRepForCachingDisplay(in: bounds) else { return }
        cacheDisplay(in: bounds, to: bmp)
        guard let fullImg = bmp.cgImage,
              let croppedCG = fullImg.cropping(to: rect),
              let filter = CIFilter(name: "CIGaussianBlur") else { return }
        let ciImg = CIImage(cgImage: croppedCG)
        filter.setValue(ciImg, forKey: kCIInputImageKey)
        filter.setValue(12.0, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage else { return }
        let rep = NSCIImageRep(ciImage: output)
        let result = NSImage(size: rect.size)
        result.addRepresentation(rep)
        result.draw(in: rect)
    }

    private func normalizedRect(from a: NSPoint, to b: NSPoint) -> NSRect {
        NSRect(x: min(a.x, b.x), y: min(a.y, b.y),
               width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    // MARK: - Mouse Events

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        lastMousePoint = pt
        
        if currentTool == .select {
            // Deselect previous
            selectedShape?.isSelected = false
            selectedShape = nil
            
            // Hit test from top to bottom
            for shape in shapes.reversed() {
                if shape.contains(pt) {
                    shape.isSelected = true
                    selectedShape = shape
                    break
                }
            }
            redrawLayer()
            return
        }
        
        if currentTool == .text {
            presentTextEditor(at: pt)
            return
        }
        
        let shape = AnnotationShape(type: currentTool, start: pt, color: currentColor, lineWidth: currentLineWidth)
        if currentTool == .stepCounter {
            shape.stepNumber = stepCounter
            stepCounter += 1
        }
        activeShape = shape
        undoneShapes.removeAll()
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let delta = NSSize(width: pt.x - lastMousePoint.x, height: pt.y - lastMousePoint.y)
        
        if currentTool == .select, let selected = selectedShape {
            selected.move(by: delta)
            lastMousePoint = pt
            redrawLayer()
            return
        }
        
        guard let shape = activeShape else { return }
        shape.endPoint = pt
        if shape.type == .pencil { shape.points.append(pt) }
        redrawLayer()
        lastMousePoint = pt
    }

    override func mouseUp(with event: NSEvent) {
        guard let shape = activeShape else { return }
        let pt = convert(event.locationInWindow, from: nil)
        shape.endPoint = pt
        if shape.type == .pencil { shape.points.append(pt) }
        if shape.type != .text {
            shapes.append(shape)
            onShapeAdded?()
        }
        activeShape = nil
        redrawLayer()
    }

    // MARK: - Text editing

    private func presentTextEditor(at point: NSPoint) {
        let field = NSTextField(frame: NSRect(x: point.x, y: point.y, width: 200, height: 30))
        field.isEditable = true
        field.isBordered = true
        field.backgroundColor = NSColor.white.withAlphaComponent(0.8)
        field.textColor = currentColor.nsColor
        field.font = NSFont.boldSystemFont(ofSize: 16)
        field.placeholderString = "Type text…"
        field.target = self
        field.action = #selector(commitText(_:))
        addSubview(field)
        window?.makeFirstResponder(field)
        textEditor = field
    }

    @objc private func commitText(_ sender: NSTextField) {
        guard !sender.stringValue.isEmpty,
              let pt = textEditor.map({ NSPoint(x: $0.frame.origin.x, y: $0.frame.origin.y) }) else {
            textEditor?.removeFromSuperview()
            textEditor = nil
            return
        }
        let shape = AnnotationShape(type: .text, start: pt, color: currentColor, lineWidth: 0)
        shape.text = sender.stringValue
        shape.font = sender.font ?? NSFont.boldSystemFont(ofSize: 16)
        shapes.append(shape)
        onShapeAdded?()
        textEditor?.removeFromSuperview()
        textEditor = nil
        redrawLayer()
    }

    // MARK: - Undo / Redo

    func undo() {
        guard let last = shapes.popLast() else { return }
        undoneShapes.append(last)
        if last.type == .stepCounter { stepCounter = max(1, stepCounter - 1) }
        redrawLayer()
    }

    func redo() {
        guard let shape = undoneShapes.popLast() else { return }
        shapes.append(shape)
        if shape.type == .stepCounter { stepCounter += 1 }
        redrawLayer()
    }

    func clearAll() {
        shapes.removeAll()
        undoneShapes.removeAll()
        stepCounter = 1
        redrawLayer()
    }

    // MARK: - Keyboard Events
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 51 || event.keyCode == 117 { // Backspace or Delete
            if let selected = selectedShape {
                if let idx = shapes.firstIndex(where: { $0 === selected }) {
                    shapes.remove(at: idx)
                    selectedShape = nil
                    redrawLayer()
                }
            }
        } else {
            super.keyDown(with: event)
        }
    }

    // MARK: - Export

    func renderIntoImage(background: NSImage) -> NSImage {
        guard bounds.width > 0, bounds.height > 0 else { return background }
        let result = NSImage(size: background.size)
        result.lockFocus()
        background.draw(in: NSRect(origin: .zero, size: background.size))
        let scaleX = background.size.width / bounds.width
        let scaleY = background.size.height / bounds.height
        let transform = NSAffineTransform()
        transform.scaleX(by: scaleX, yBy: scaleY)
        transform.concat()
        for shape in shapes { drawShape(shape) }
        result.unlockFocus()
        return result
    }
}
