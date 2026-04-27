import AppKit
import SwiftUI

@MainActor
class StatusBarController: NSObject {
    private var statusItem: NSStatusItem!
    private let captureManager: CaptureManager
    private let historyStore: CaptureHistoryStore
    private let settingsStore: SettingsStore
    private var recordingMenuItem: NSMenuItem?
    private var desktopIconsHidden = false

    init(captureManager: CaptureManager, historyStore: CaptureHistoryStore, settingsStore: SettingsStore) {
        self.captureManager = captureManager
        self.historyStore = historyStore
        self.settingsStore = settingsStore
        super.init()
        setupStatusItem()
        observeRecordingNotifications()
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            // Try to load custom app icon, fallback to SF Symbol
            if let appIcon = NSImage(named: "AppIcon") {
                button.image = appIcon
                button.image?.size = NSSize(width: 18, height: 18)
                button.image?.isTemplate = true
            } else {
                button.image = NSImage(systemSymbolName: "camera.fill", accessibilityDescription: "ScreenSnap")
                button.image?.isTemplate = true
            }
        }
        buildMenu()
    }

    private func buildMenu() {
        let menu = NSMenu()

        // All-In-One
        addItem(to: menu, title: "All-In-One", icon: "square.grid.2x2", action: #selector(captureAllInOne))
        menu.addItem(.separator())

        // Capture modes
        addItem(to: menu, title: "Capture Area",       icon: "selection.pin.in.out", action: #selector(captureArea), key: "4", mods: [.command, .shift])
        addItem(to: menu, title: "Capture Fullscreen", icon: "display",              action: #selector(captureFullscreen), key: "3", mods: [.command, .shift])
        addItem(to: menu, title: "Capture Window",     icon: "macwindow",            action: #selector(captureWindow), key: "5", mods: [.command, .shift])
        addItem(to: menu, title: "Scrolling Capture",  icon: "arrow.down.doc",       action: #selector(captureScrolling))

        // Self-timer submenu
        let timerMenu = NSMenu()
        for secs in [3, 5, 10] {
            let item = NSMenuItem(title: "\(secs) seconds", action: #selector(captureSelfTimer(_:)), keyEquivalent: "")
            item.representedObject = secs
            item.target = self
            timerMenu.addItem(item)
        }
        let timerItem = NSMenuItem(title: "Self-Timer", action: nil, keyEquivalent: "")
        timerItem.image = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
        timerItem.submenu = timerMenu
        menu.addItem(timerItem)

        addItem(to: menu, title: "Capture Text (OCR)", icon: "text.viewfinder", action: #selector(captureOCR), key: "6", mods: [.command, .shift])

        // Recording
        let recordItem = addItem(to: menu, title: "Record Screen", icon: "record.circle", action: #selector(recordScreen), key: "r", mods: [.command, .shift])
        recordingMenuItem = recordItem

        menu.addItem(.separator())

        // Utilities
        addItem(to: menu, title: "Hide Desktop Icons",   icon: "eye.slash",             action: #selector(toggleDesktopIcons))
        addItem(to: menu, title: "Open…",                icon: "folder",                action: #selector(openImage))
        addItem(to: menu, title: "Pin to the Screen…",   icon: "pin",                   action: #selector(pinToScreen))
        addItem(to: menu, title: "Capture History…",     icon: "clock.arrow.circlepath", action: #selector(showHistory))

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(title: "About AIScreenShot…", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    @discardableResult
    private func addItem(to menu: NSMenu, title: String, icon: String, action: Selector,
                         key: String = "", mods: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = mods
        item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        item.target = self
        menu.addItem(item)
        return item
    }

    // MARK: - Recording state

    private func observeRecordingNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(handleRecordingStart),
                                               name: .recordingDidStart, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleRecordingStop),
                                               name: .recordingDidStop, object: nil)
    }

    @objc private func handleRecordingStart() {
        recordingMenuItem?.title = "Stop Recording"
        recordingMenuItem?.image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: nil)
        statusItem.button?.image = NSImage(systemSymbolName: "record.circle.fill", accessibilityDescription: nil)
    }

    @objc private func handleRecordingStop() {
        recordingMenuItem?.title = "Record Screen"
        recordingMenuItem?.image = NSImage(systemSymbolName: "record.circle", accessibilityDescription: nil)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.fill", accessibilityDescription: nil)
        statusItem.button?.image?.isTemplate = true
    }

    // MARK: - Menu Actions

    @objc private func captureAllInOne() {
        dismissMenu { self.captureManager.captureAllInOne() }
    }

    @objc private func captureArea() {
        dismissMenu { self.captureManager.captureArea() }
    }

    @objc private func captureFullscreen() {
        dismissMenu { self.captureManager.captureFullscreen() }
    }

    @objc private func captureWindow() {
        dismissMenu { self.captureManager.captureWindow() }
    }

    @objc private func captureScrolling() {
        dismissMenu { self.captureManager.captureScrolling() }
    }

    @objc private func captureSelfTimer(_ sender: NSMenuItem) {
        let secs = sender.representedObject as? Int ?? 3
        captureManager.captureWithSelfTimer(seconds: secs)
    }

    @objc private func captureOCR() {
        dismissMenu { self.captureManager.captureOCR() }
    }

    @objc private func recordScreen() {
        dismissMenu { self.captureManager.startScreenRecording() }
    }

    @objc private func toggleDesktopIcons() {
        desktopIconsHidden.toggle()
        DesktopIconsManager.shared.toggle()
        let item = statusItem.menu?.item(withTitle: "Hide Desktop Icons")
            ?? statusItem.menu?.item(withTitle: "Show Desktop Icons")
        item?.title = desktopIconsHidden ? "Show Desktop Icons" : "Hide Desktop Icons"
    }

    @objc private func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .gif]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            let item = CaptureItem(id: UUID(), timestamp: Date(), type: .area, filePath: url)
            AnnotationWindowController.show(image: image, captureItem: item, historyStore: nil)
        }
    }

    @objc private func pinToScreen() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .gif]
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            PinWindowController.pin(image: image)
        }
    }

    @objc private func showHistory() {
        CaptureHistoryWindowController.show(store: historyStore)
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    private func dismissMenu(after delay: Double = 0.1, _ action: @escaping @MainActor () -> Void) {
        statusItem.menu?.cancelTracking()
        Task { @MainActor in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            action()
        }
    }
}
