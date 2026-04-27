import AppKit
import Carbon.HIToolbox

class HotKeyManager {
    static let shared = HotKeyManager()
    private init() {}

    private var monitors: [Any] = []
    var captureAreaHandler: (() -> Void)?
    var captureFullscreenHandler: (() -> Void)?
    var captureWindowHandler: (() -> Void)?
    var captureOCRHandler: (() -> Void)?
    var recordScreenHandler: (() -> Void)?

    func registerDefaultHotKeys() {
        removeAllMonitors()

        // Global key monitor for all hotkeys (when app is inactive)
        let globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event)
        }
        if let m = globalMonitor { monitors.append(m) }

        // Local key monitor for all hotkeys (when app is active)
        let localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let handled = self?.handleKeyEvent(event) ?? false
            return handled ? nil : event // Return nil if handled to stop propagation
        }
        if let m = localMonitor { monitors.append(m) }
    }

    @discardableResult
    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Cmd+Shift+3 = Fullscreen
        if mods == [.command, .shift] && event.keyCode == kVK_ANSI_3 {
            captureFullscreenHandler?()
            return true
        }
        // Cmd+Shift+4 = Area
        if mods == [.command, .shift] && event.keyCode == kVK_ANSI_4 {
            captureAreaHandler?()
            return true
        }
        // Cmd+Shift+5 = Window
        if mods == [.command, .shift] && event.keyCode == kVK_ANSI_5 {
            captureWindowHandler?()
            return true
        }
        // Cmd+Shift+6 = OCR
        if mods == [.command, .shift] && event.keyCode == kVK_ANSI_6 {
            captureOCRHandler?()
            return true
        }
        // Cmd+Shift+R = Record
        if mods == [.command, .shift] && event.keyCode == kVK_ANSI_R {
            recordScreenHandler?()
            return true
        }

        return false
    }

    func removeAllMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }
}
