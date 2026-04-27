import AppKit
import Foundation

class PinWindowController: NSObject {

    private var window: NSPanel?
    private var imageView: NSImageView!
    private var image: NSImage
    private static var pinnedWindows: [PinWindowController] = []

    static func pin(image: NSImage, at position: NSPoint? = nil) {
        let controller = PinWindowController(image: image)
        pinnedWindows.append(controller)
        controller.show(at: position)
    }

    static func unpinAll() {
        pinnedWindows.forEach { $0.dismiss() }
        pinnedWindows.removeAll()
    }

    init(image: NSImage) {
        self.image = image
        super.init()
    }

    private func show(at position: NSPoint?) {
        let maxSize: CGFloat = 400
        let scale = min(maxSize / image.size.width, maxSize / image.size.height, 1.0)
        let w = image.size.width * scale
        let h = image.size.height * scale + 28 // title bar area

        let screen = NSScreen.main!
        let x = position?.x ?? (screen.frame.midX - w / 2)
        let y = position?.y ?? (screen.frame.midY - h / 2)

        let panel = NSPanel(
            contentRect: NSRect(x: x, y: y, width: w, height: h),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.title = "Pinned"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.delegate = self
        panel.minSize = NSSize(width: 100, height: 100)

        let contentView = NSView(frame: panel.contentView!.bounds)
        panel.contentView = contentView

        imageView = NSImageView(frame: contentView.bounds)
        imageView.image = image
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.autoresizingMask = [.width, .height]
        contentView.addSubview(imageView)

        // Opacity slider in title bar area (via toolbar-like approach)
        setupOpacityControl(in: panel)

        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        self.window = panel
    }

    private func setupOpacityControl(in panel: NSPanel) {
        // Add a tiny opacity slider via a custom toolbar button
        let toolbar = NSToolbar(identifier: "PinToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        panel.toolbar = toolbar
    }

    func dismiss() {
        window?.orderOut(nil)
        window = nil
    }

    func setOpacity(_ value: CGFloat) {
        window?.alphaValue = value
    }
}

extension PinWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        PinWindowController.pinnedWindows.removeAll { $0 === self }
    }
}

extension PinWindowController: NSToolbarDelegate {
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [NSToolbarItem.Identifier("opacity"), .flexibleSpace, NSToolbarItem.Identifier("clickThrough")]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch itemIdentifier.rawValue {
        case "opacity":
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Opacity"
            let slider = NSSlider(frame: NSRect(x: 0, y: 0, width: 80, height: 20))
            slider.minValue = 0.1; slider.maxValue = 1.0; slider.doubleValue = 1.0
            slider.target = self; slider.action = #selector(opacityChanged(_:))
            item.view = slider
            return item
        case "clickThrough":
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Click-through"
            let btn = NSButton(checkboxWithTitle: "Click-through", target: self, action: #selector(toggleClickThrough(_:)))
            item.view = btn
            return item
        default:
            return nil
        }
    }

    @objc private func opacityChanged(_ sender: NSSlider) {
        window?.alphaValue = CGFloat(sender.doubleValue)
    }

    @objc private func toggleClickThrough(_ sender: NSButton) {
        window?.ignoresMouseEvents = sender.state == .on
    }
}
