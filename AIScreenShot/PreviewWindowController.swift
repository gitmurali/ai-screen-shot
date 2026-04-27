import AppKit
import Foundation

class PreviewWindowController: NSObject {

    private var window: NSPanel?
    private var dismissTimer: Timer?
    private static var shared: PreviewWindowController?

    static func show(image: NSImage, item: CaptureItem?, duration: Double, onAnnotate: (() -> Void)? = nil) {
        let controller = PreviewWindowController()
        shared = controller
        controller.present(image: image, item: item, duration: duration, onAnnotate: onAnnotate)
    }

    private func present(image: NSImage, item: CaptureItem?, duration: Double, onAnnotate: (() -> Void)?) {
        guard let screen = NSScreen.main else { return }

        let thumbSize: CGFloat = 240
        let panelW: CGFloat = thumbSize + 16
        let panelH: CGFloat = thumbSize + 60

        let px = screen.visibleFrame.maxX - panelW - 16
        let py = screen.visibleFrame.minY + 16

        let panel = NSPanel(
            contentRect: NSRect(x: px, y: py, width: panelW, height: panelH),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let vc = PreviewViewController(image: image, item: item, duration: duration, onAnnotate: onAnnotate) { [weak self] in
            self?.dismiss()
        }
        panel.contentViewController = vc
        panel.orderFront(nil)
        self.window = panel

        // Animate in
        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            panel.animator().alphaValue = 1.0
        }

        if duration > 0 {
            dismissTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                self?.dismiss()
            }
        }
    }

    private func dismiss() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            window?.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.window?.orderOut(nil)
            self?.window = nil
            PreviewWindowController.shared = nil
        })
    }
}

class PreviewViewController: NSViewController {
    private let image: NSImage
    private let item: CaptureItem?
    private let duration: Double
    private let onAnnotate: (() -> Void)?
    private let onDismiss: () -> Void
    private var progressView: NSProgressIndicator?

    init(image: NSImage, item: CaptureItem?, duration: Double, onAnnotate: (() -> Void)?, onDismiss: @escaping () -> Void) {
        self.image = image
        self.item = item
        self.duration = duration
        self.onAnnotate = onAnnotate
        self.onDismiss = onDismiss
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 256, height: 280))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    private func setupUI() {
        // Container with rounded corners and shadow
        let container = NSView(frame: view.bounds)
        container.wantsLayer = true
        container.layer?.cornerRadius = 12
        container.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        container.layer?.masksToBounds = true
        view.addSubview(container)

        // Image thumbnail
        let imgView = NSImageView(frame: NSRect(x: 8, y: 52, width: 240, height: 220))
        imgView.image = image
        imgView.imageScaling = .scaleProportionallyUpOrDown
        imgView.imageAlignment = .alignCenter
        imgView.wantsLayer = true
        imgView.layer?.cornerRadius = 6
        imgView.layer?.masksToBounds = true
        container.addSubview(imgView)

        // Button row
        let annotateBtn = smallButton("Annotate", icon: "pencil", action: #selector(annotate))
        let copyBtn     = smallButton("Copy",     icon: "doc.on.doc", action: #selector(copyImage))
        let revealBtn   = smallButton("Reveal",   icon: "folder", action: #selector(reveal))
        let closeBtn    = smallButton("✕",         icon: nil, action: #selector(closeTapped))

        let stack = NSStackView(views: [annotateBtn, copyBtn, revealBtn, NSView(), closeBtn])
        stack.spacing = 4
        stack.frame = NSRect(x: 8, y: 12, width: 240, height: 32)
        container.addSubview(stack)

        // Progress bar for auto-dismiss
        if duration > 0 {
            let prog = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 256, height: 3))
            prog.style = .bar
            prog.isIndeterminate = false
            prog.minValue = 0; prog.maxValue = 1; prog.doubleValue = 1
prog.autoresizingMask = [.width]
            container.addSubview(prog)
            progressView = prog
            animateProgress()
        }
    }

    private func smallButton(_ title: String, icon: String?, action: Selector) -> NSButton {
        let btn: NSButton
        if let icon = icon, let img = NSImage(systemSymbolName: icon, accessibilityDescription: title) {
            btn = NSButton(image: img, target: self, action: action)
            btn.toolTip = title
        } else {
            btn = NSButton(title: title, target: self, action: action)
        }
        btn.bezelStyle = .rounded
        btn.isBordered = false
        return btn
    }

    private func animateProgress() {
        guard let prog = progressView, duration > 0 else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(name: .linear)
            prog.animator().doubleValue = 0
        })
    }

    @objc private func annotate() {
        onDismiss()
        onAnnotate?()
    }

    @objc private func copyImage() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        onDismiss()
    }

    @objc private func reveal() {
        if let url = item?.filePath {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        onDismiss()
    }

    @objc private func closeTapped() {
        onDismiss()
    }
}
