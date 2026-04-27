import AppKit
import SwiftUI

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {

    let captureManager = CaptureManager()
    let historyStore = CaptureHistoryStore()
    let settingsStore = SettingsStore()
    private var statusBarController: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Run as menu bar app only (no dock icon)
        NSApp.setActivationPolicy(.accessory)

        // Wire capture manager to history store and settings
        captureManager.historyStore = historyStore
        captureManager.settingsStore = settingsStore

        // Propagate recording state changes to status bar
        captureManager.onRecordingStateChange = { [weak self] isRecording in
            let name: Notification.Name = isRecording ? .recordingDidStart : .recordingDidStop
            NotificationCenter.default.post(name: name, object: nil)
        }

        // Create status bar
        statusBarController = StatusBarController(
            captureManager: captureManager,
            historyStore: historyStore,
            settingsStore: settingsStore
        )

        // Check Permissions & Setup HotKeys
        checkPermissionsAndSetupHotKeys()

        // Prune old history on launch
        historyStore.pruneOldItems(maxDays: settingsStore.historyMaxDays)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false  // stay alive as menu bar app
    }

    // MARK: - Hot Keys

    private func setupHotKeys() {
        let hkm = HotKeyManager.shared
        hkm.captureAreaHandler     = { [weak self] in DispatchQueue.main.async { self?.captureManager.captureArea() } }
        hkm.captureFullscreenHandler = { [weak self] in DispatchQueue.main.async { self?.captureManager.captureFullscreen() } }
        hkm.captureWindowHandler   = { [weak self] in DispatchQueue.main.async { self?.captureManager.captureWindow() } }
        hkm.captureOCRHandler      = { [weak self] in DispatchQueue.main.async { self?.captureManager.captureOCR() } }
        hkm.recordScreenHandler    = { [weak self] in DispatchQueue.main.async { self?.captureManager.startScreenRecording() } }
        hkm.registerDefaultHotKeys()
    }

    private func checkPermissionsAndSetupHotKeys() {
        // Accessibility — needed for global hotkeys.
        // Only prompts the first time; silent on subsequent launches once granted.
        if AXIsProcessTrusted() {
            setupHotKeys()
        } else {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(options)
            Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
                if AXIsProcessTrusted() {
                    DispatchQueue.main.async { self?.setupHotKeys() }
                    timer.invalidate()
                }
            }
        }

        // Screen Recording is checked lazily by CaptureManager via ScreenCaptureKit
        // when the user first attempts a capture. We do NOT call CGPreflightScreenCaptureAccess
        // or CGRequestScreenCaptureAccess here because those check the legacy CoreGraphics TCC
        // gate, which is separate from the SCKit consent gate on macOS 14+, and always returns
        // false for apps that went through the SCKit consent flow — causing false permission errors.
    }

}

