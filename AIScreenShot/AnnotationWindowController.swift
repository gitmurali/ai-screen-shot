import AppKit
import Foundation

class AnnotationWindowController: NSWindowController {

    private let originalImage: NSImage
    private var captureItem: CaptureItem
    private weak var historyStore: CaptureHistoryStore?

    private var imageView: NSImageView!
    private var canvas: AnnotationCanvasView!
    private var toolbarView: AnnotationToolbarView!
    private var currentTool: AnnotationToolType = .arrow
    private var currentColor: AnnotationColor = .red
    private var currentLineWidth: CGFloat = 3.0

    // Strong reference so the controller isn't deallocated immediately after show()
    private static var current: AnnotationWindowController?

    static func show(image: NSImage, captureItem: CaptureItem, historyStore: CaptureHistoryStore?) {
        let wc = AnnotationWindowController(image: image, captureItem: captureItem, historyStore: historyStore)
        current = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    init(image: NSImage, captureItem: CaptureItem, historyStore: CaptureHistoryStore?) {
        self.originalImage = image
        self.captureItem = captureItem
        self.historyStore = historyStore

        // Compute ideal window size
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let maxW = screen.width * 0.85
        let maxH = screen.height * 0.85
        let scale = min(maxW / image.size.width, maxH / image.size.height, 1.0)
        let winW = image.size.width * scale
        let winH = image.size.height * scale + 56 + 44  // canvas + toolbar + action bar

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: winW, height: winH),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false
        )
        win.title = "Annotate"
        win.minSize = NSSize(width: 400, height: 300)
        win.center()

        super.init(window: win)
        setupContent()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupContent() {
        guard let win = window else { return }
        let contentView = NSView(frame: win.contentView!.bounds)
        contentView.autoresizingMask = [.width, .height]
        win.contentView = contentView

        let bounds = contentView.bounds
        let toolbarH: CGFloat = 52
        let actionH: CGFloat = 44

        // Action bar (bottom)
        let actionBar = makeActionBar(frame: NSRect(x: 0, y: 0, width: bounds.width, height: actionH))
        actionBar.autoresizingMask = [.width]
        contentView.addSubview(actionBar)

        // Toolbar
        toolbarView = AnnotationToolbarView(
            frame: NSRect(x: 0, y: actionH, width: bounds.width, height: toolbarH)
        )
        toolbarView.autoresizingMask = [.width]
        toolbarView.onToolSelected = { [weak self] tool in
            self?.canvas.currentTool = tool
        }
        toolbarView.onColorSelected = { [weak self] color in
            self?.canvas.currentColor = color
        }
        toolbarView.onLineWidthChanged = { [weak self] w in
            self?.canvas.currentLineWidth = w
        }
        toolbarView.onUndo = { [weak self] in self?.canvas.undo() }
        toolbarView.onRedo  = { [weak self] in self?.canvas.redo() }
        contentView.addSubview(toolbarView)

        // Image + Canvas area
        let canvasY = actionH + toolbarH
        let canvasH = bounds.height - canvasY

        imageView = NSImageView(frame: NSRect(x: 0, y: canvasY, width: bounds.width, height: canvasH))
        imageView.image = originalImage
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.autoresizingMask = [.width, .height]
        contentView.addSubview(imageView)

        canvas = AnnotationCanvasView(frame: imageView.frame)
        canvas.currentTool = .select
        canvas.currentColor = .red
        canvas.currentLineWidth = 3.0
        canvas.autoresizingMask = [.width, .height]
        contentView.addSubview(canvas)
    }

    // MARK: - Action bar

    private func makeActionBar(frame: NSRect) -> NSView {
        let bar = NSView(frame: frame)
        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let separator = NSBox(frame: NSRect(x: 0, y: frame.height - 1, width: frame.width, height: 1))
        separator.boxType = .separator
        separator.autoresizingMask = [.width]
        bar.addSubview(separator)

        let saveBtn = NSButton(title: "Save", target: self, action: #selector(saveAnnotated))
        saveBtn.bezelStyle = .rounded
        saveBtn.keyEquivalent = "s"
        saveBtn.keyEquivalentModifierMask = .command

        let copyBtn = NSButton(title: "Copy", target: self, action: #selector(copyToClipboard))
        copyBtn.bezelStyle = .rounded

        let shareBtn = NSButton(title: "Share…", target: self, action: #selector(share))
        shareBtn.bezelStyle = .rounded

        let closeBtn = NSButton(title: "Close", target: self, action: #selector(closeWindow))
        closeBtn.bezelStyle = .rounded

        let stack = NSStackView(views: [closeBtn, NSView(), shareBtn, copyBtn, saveBtn])
        stack.spacing = 8
        stack.frame = NSRect(x: 8, y: 6, width: frame.width - 16, height: 30)
        stack.autoresizingMask = [.width]
        bar.addSubview(stack)

        return bar
    }

    // MARK: - Actions

    @objc private func saveAnnotated() {
        let annotated = renderAnnotated()
        guard let data = annotated.pngData() else { return }

        // Determine save directory from settings (defaults to Desktop)
        let saveDirRaw = UserDefaults.standard.string(forKey: "saveLocation") ?? ""
        let saveDir: URL
        if saveDirRaw.isEmpty {
            saveDir = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        } else {
            saveDir = URL(fileURLWithPath: saveDirRaw)
        }

        // Use current time so repeated saves never overwrite each other
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd at HH.mm.ss"
        let ts = formatter.string(from: Date())
        let destURL = saveDir.appendingPathComponent("Screenshot \(ts) (annotated).png")

        do {
            try data.write(to: destURL)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Save Failed"
            alert.informativeText = "Could not save to \(saveDir.path).\n\n\(error.localizedDescription)"
            alert.runModal()
            return
        }

        NSSound(named: "Glass")?.play()
        showSaveBadge(path: destURL.path)
    }

    @objc private func copyToClipboard() {
        let annotated = renderAnnotated()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([annotated])
    }

    @objc private func share() {
        let annotated = renderAnnotated()
        guard let data = annotated.pngData(),
              let tmpURL = saveTempFile(data: data, ext: "png") else { return }
        let picker = NSSharingServicePicker(items: [tmpURL])
        if let btn = window?.contentView?.subviews.last {
            picker.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
        }
    }

    @objc private func closeWindow() {
        window?.close()
        AnnotationWindowController.current = nil
    }

    // MARK: - Helpers

    private func renderAnnotated() -> NSImage {
        return canvas.renderIntoImage(background: originalImage)
    }

    private func showSaveBadge(path: String) {
        guard let titleBar = window?.standardWindowButton(.closeButton)?.superview else { return }
        let badge = NSTextField(labelWithString: " Saved ")
        badge.font = NSFont.systemFont(ofSize: 11)
        badge.textColor = .white
        badge.backgroundColor = NSColor.systemGreen
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 4
        badge.frame = NSRect(x: titleBar.bounds.width - 70, y: 4, width: 60, height: 18)
        titleBar.addSubview(badge)

        // Show in Finder after a short delay
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { badge.removeFromSuperview() }
    }

    private func saveTempFile(data: Data, ext: String) -> URL? {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("annotated.\(ext)")
        try? data.write(to: url)
        return url
    }
}

// MARK: - Toolbar

class AnnotationToolbarView: NSView {
    var onToolSelected: ((AnnotationToolType) -> Void)?
    var onColorSelected: ((AnnotationColor) -> Void)?
    var onLineWidthChanged: ((CGFloat) -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?

    private let tools: [(AnnotationToolType, String)] = [
        (.select,      "cursorarrow"),
        (.arrow,       "arrow.up.right"),
        (.rectangle,   "rectangle"),
        (.ellipse,     "circle"),
        (.line,        "line.diagonal"),
        (.pencil,      "pencil"),
        (.text,        "textformat"),
        (.highlight,   "highlighter"),
        (.blur,        "eye.slash"),
        (.stepCounter, "number.circle"),
        (.spotlight,   "spotlight")
    ]

    private let colors: [(AnnotationColor, NSColor)] = [
        (.red,    .systemRed),
        (.blue,   .systemBlue),
        (.green,  .systemGreen),
        (.yellow, .systemYellow),
        (.white,  .white),
        (.black,  .black)
    ]

    private var toolButtons: [NSButton] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        setupUI()
        updateSelectedTool(.select)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        let separator = NSBox(frame: NSRect(x: 0, y: 0, width: bounds.width, height: 1))
        separator.boxType = .separator
        separator.autoresizingMask = [.width]
        addSubview(separator)

        var x: CGFloat = 8
        toolButtons = []

        // Tool buttons
        for (tool, icon) in tools {
            let btn = NSButton(frame: NSRect(x: x, y: 10, width: 32, height: 32))
            btn.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            btn.title = ""
            btn.imageScaling = .scaleProportionallyUpOrDown
            btn.bezelStyle = .rounded
            btn.target = self
            btn.action = #selector(toolButtonTapped(_:))
            btn.tag = tools.firstIndex(where: { $0.0 == tool }) ?? 0
            toolButtons.append(btn)
            addSubview(btn)
            x += 36
        }

        x += 12
        // Color swatches
        for (_, nsColor) in colors {
            let btn = NSButton(frame: NSRect(x: x, y: 16, width: 20, height: 20))
            btn.title = ""
            btn.wantsLayer = true
            btn.layer?.backgroundColor = nsColor.cgColor
            btn.layer?.cornerRadius = 10
            btn.layer?.borderWidth = 1
            btn.layer?.borderColor = NSColor.separatorColor.cgColor
            btn.bezelStyle = .rounded
            btn.isBordered = false
            btn.target = self
            btn.action = #selector(colorTapped(_:))
            btn.tag = colors.firstIndex(where: { $0.1 == nsColor }) ?? 0
            addSubview(btn)
            x += 26
        }

        x += 12

        // Line width slider
        let widthLabel = NSTextField(labelWithString: "Width:")
        widthLabel.frame = NSRect(x: x, y: 16, width: 44, height: 20)
        widthLabel.font = NSFont.systemFont(ofSize: 11)
        addSubview(widthLabel)
        x += 48

        let slider = NSSlider(frame: NSRect(x: x, y: 16, width: 80, height: 20))
        slider.minValue = 1; slider.maxValue = 12; slider.doubleValue = 3
        slider.target = self; slider.action = #selector(widthChanged(_:))
        addSubview(slider)
        x += 88

        // Undo/Redo
        x += 8
        let undoBtn = NSButton(frame: NSRect(x: x, y: 10, width: 32, height: 32))
        undoBtn.image = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Undo")
        undoBtn.title = ""
        undoBtn.bezelStyle = .rounded
        undoBtn.target = self; undoBtn.action = #selector(undoTapped)
        addSubview(undoBtn)
        x += 36

        let redoBtn = NSButton(frame: NSRect(x: x, y: 10, width: 32, height: 32))
        redoBtn.image = NSImage(systemSymbolName: "arrow.uturn.forward", accessibilityDescription: "Redo")
        redoBtn.title = ""
        redoBtn.bezelStyle = .rounded
        redoBtn.target = self; redoBtn.action = #selector(redoTapped)
        addSubview(redoBtn)
    }

    func updateSelectedTool(_ tool: AnnotationToolType) {
        for btn in toolButtons {
            let (t, _) = tools[btn.tag]
            if t == tool {
                btn.wantsLayer = true
                btn.layer?.backgroundColor = NSColor.selectedContentBackgroundColor.cgColor
                btn.layer?.cornerRadius = 6
            } else {
                btn.layer?.backgroundColor = CGColor.clear
            }
        }
    }

    @objc private func toolButtonTapped(_ sender: NSButton) {
        let (tool, _) = tools[sender.tag]
        updateSelectedTool(tool)
        onToolSelected?(tool)
    }

    @objc private func colorTapped(_ sender: NSButton) {
        let (color, _) = colors[sender.tag]
        onColorSelected?(color)
    }

    @objc private func widthChanged(_ sender: NSSlider) {
        onLineWidthChanged?(CGFloat(sender.doubleValue))
    }

    @objc private func undoTapped() { onUndo?() }
    @objc private func redoTapped() { onRedo?() }
}
