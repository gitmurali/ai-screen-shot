import AppKit
import ScreenCaptureKit
import Foundation

@MainActor
class CaptureManager: NSObject {

    var onCapture: ((CaptureItem) -> Void)?
    var settingsStore: SettingsStore = SettingsStore()
    private(set) var screenRecorder: ScreenRecorder?
    var onRecordingStateChange: ((Bool) -> Void)?

    private var hasScreenRecordingPermission = false
    // Prevent concurrent ensurePermission() calls from racing each other.
    // Without this guard, two simultaneous capture triggers each make an SCK call,
    // both fail, and the failure counter hits 2 on what feels like the first click.
    private var permissionCheckInFlight = false

    // MARK: - Permission Check

    private func ensurePermission() async -> Bool {
        if hasScreenRecordingPermission { return true }
        // If a check is already running, skip silently — the in-flight check will
        // show the OS dialog and/or our alert if needed.
        guard !permissionCheckInFlight else { return false }
        permissionCheckInFlight = true
        defer { permissionCheckInFlight = false }

        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            hasScreenRecordingPermission = true
            return true
        } catch {
            hasScreenRecordingPermission = false
            // The OS TCC dialog is already on screen from the SCK call above.
            // Don't stack our own alert. On the NEXT app launch (after the user
            // grants access in System Settings) the SCK call will succeed.
            return false
        }
    }

    private func showPermissionAlert() {
        let alert = NSAlert()
        NSApp.activate(ignoringOtherApps: true)
        alert.messageText = "Restart Required"
        alert.informativeText = "Screen Recording permission was granted — ScreenSnap needs to restart to apply it.\n\nIf you haven't granted it yet:\n1. Click \"Open System Settings\"\n2. Enable ScreenSnap under Screen Recording\n3. Come back and click \"Restart Now\""
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Restart Now")
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            let url = Bundle.main.bundleURL
            NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, _ in }
            NSApp.terminate(nil)
        case .alertSecondButtonReturn:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        default:
            break
        }
    }

    // MARK: - All-In-One
    func captureAllInOne() {
        captureArea()
    }

    // MARK: - Area Capture
    func captureArea() {
        Task { @MainActor in
            guard await ensurePermission() else { return }

            AreaSelectorView.show { [weak self] rect, displayID in
                guard let self = self, let rect = rect else { return }
                Task { @MainActor in
                    do {
                        let image = try await self.scCaptureDisplay(displayID: displayID, cropRect: rect)
                        self.handleCapture(image, type: .area)
                    } catch {
                        self.showCaptureError(error)
                    }
                }
            }
        }
    }

    // MARK: - Fullscreen Capture
    func captureFullscreen() {
        Task { @MainActor in
            guard await ensurePermission() else { return }

            guard let screen = NSScreen.main else { return }
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            let displayID = screen.deviceDescription[key] as? CGDirectDisplayID ?? CGMainDisplayID()
            do {
                let image = try await self.scCaptureDisplay(displayID: displayID)
                self.handleCapture(image, type: .fullscreen)
            } catch {
                self.showCaptureError(error)
            }
        }
    }

    // MARK: - Window Capture
    func captureWindow() {
        Task { @MainActor in
            guard await ensurePermission() else { return }

            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let windows = content.windows.filter {
                    $0.frame.width > 50 && $0.frame.height > 50 && $0.isOnScreen && $0.windowLayer == 0
                }
                WindowSelectorController.show(scWindows: windows) { [weak self] selectedWindow in
                    guard let self = self, let window = selectedWindow else { return }
                    Task { @MainActor in
                        do {
                            let image = try await self.scCaptureWindow(window)
                            self.handleCapture(image, type: .window)
                        } catch {
                            self.showCaptureError(error)
                        }
                    }
                }
            } catch {
                self.showCaptureError(error)
            }
        }
    }

    // MARK: - Scrolling Capture
    func captureScrolling() {
        ScrollingCaptureManager.shared.start { [weak self] image in
            guard let image = image else { return }
            self?.handleCapture(image, type: .scrolling)
        }
    }

    // MARK: - Self-Timer
    func captureWithSelfTimer(seconds: Int) {
        SelfTimerController.shared.start(seconds: seconds) { [weak self] in
            self?.captureArea()
        }
    }

    // MARK: - OCR
    func captureOCR() {
        AreaSelectorView.show { [weak self] rect, displayID in
            guard let self = self, let rect = rect else { return }
            Task { @MainActor in
                do {
                    let image = try await self.scCaptureDisplay(displayID: displayID, cropRect: rect)
                    OCRManager.shared.recognizeText(in: image) { text in
                        DispatchQueue.main.async {
                            guard let text = text, !text.isEmpty else {
                                self.showAlert("No text found", detail: "Could not recognize any text in the selected area.")
                                return
                            }
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(text, forType: .string)
                            OCRResultWindowController.show(text: text)
                        }
                    }
                } catch {
                    self.showCaptureError(error)
                }
            }
        }
    }

    // MARK: - Screen Recording
    func startScreenRecording() {
        if screenRecorder?.isRecording == true {
            stopScreenRecording()
            return
        }

        let alert = NSAlert()
        alert.messageText = "Record Screen"
        alert.informativeText = "Choose what to record"
        alert.addButton(withTitle: "Select Area")
        alert.addButton(withTitle: "Full Screen")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            AreaSelectorView.show { [weak self] rect, displayID in
                guard let self = self, let rect = rect else { return }
                self.beginRecording(displayID: displayID, cropRect: rect)
            }
        case .alertSecondButtonReturn:
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            let displayID = NSScreen.main?.deviceDescription[key] as? CGDirectDisplayID ?? CGMainDisplayID()
            beginRecording(displayID: displayID, cropRect: nil)
        default:
            break
        }
    }

    private func beginRecording(displayID: CGDirectDisplayID, cropRect: CGRect?) {
        let recorder = ScreenRecorder()
        recorder.delegate = self
        screenRecorder = recorder
        Task {
            do {
                try await recorder.start(displayID: displayID, cropRect: cropRect, settings: settingsStore)
            } catch {
                await MainActor.run { self.showCaptureError(error) }
            }
        }
    }

    func stopScreenRecording() {
        Task {
            let url = await screenRecorder?.stop()
            await MainActor.run {
                self.screenRecorder = nil
                self.onRecordingStateChange?(false)
                if let url = url {
                    let item = CaptureItem(id: UUID(), timestamp: Date(), type: .recording, filePath: url)
                    self.onCapture?(item)
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    // MARK: - ScreenCaptureKit helpers

    func scCaptureDisplay(displayID: CGDirectDisplayID, cropRect: CGRect? = nil) async throws -> NSImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw NSError(domain: "AIScreenShot", code: 1, userInfo: [NSLocalizedDescriptionKey: "Display not found"])
        }

        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.width = display.width
        config.height = display.height
        config.scalesToFit = false

        let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)

        if let cropRect = cropRect {
            // cropRect is in logical coords (top-left origin). Scale to pixels.
            let scaleX = CGFloat(cgImage.width) / CGFloat(display.width)
            let scaleY = CGFloat(cgImage.height) / CGFloat(display.height)
            let pixelRect = CGRect(
                x: cropRect.origin.x * scaleX,
                y: cropRect.origin.y * scaleY,
                width: cropRect.width * scaleX,
                height: cropRect.height * scaleY
            )
            if let cropped = cgImage.cropping(to: pixelRect) {
                return NSImage(cgImage: cropped, size: cropRect.size)
            }
        }

        return NSImage(cgImage: cgImage, size: NSSize(width: display.width, height: display.height))
    }

    func scCaptureWindow(_ window: SCWindow) async throws -> NSImage {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width)
        config.height = Int(window.frame.height)
        let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return NSImage(cgImage: cgImage, size: window.frame.size)
    }

    // MARK: - Handle captured image

    func handleCapture(_ image: NSImage, type: CaptureType) {
        NSSound(named: "Screenshot")?.play()

        let item = historyStore?.save(image: image, type: type, format: settingsStore.imageFormat)

        // Also copy to the user's configured save location
        if let item = item {
            onCapture?(item)
        }

        if settingsStore.copyToClipboardAfterCapture {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }

        if settingsStore.showAnnotationAfterCapture {
            let captureItem = item ?? CaptureItem(
                id: UUID(), timestamp: Date(), type: type,
                filePath: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("temp.png")
            )
            AnnotationWindowController.show(image: image, captureItem: captureItem, historyStore: historyStore)
        } else if settingsStore.showFloatingThumbnail {
            let captureItem = item
            PreviewWindowController.show(image: image, item: captureItem, duration: settingsStore.floatingThumbnailDuration) {
                if let captureItem = captureItem {
                    AnnotationWindowController.show(image: image, captureItem: captureItem, historyStore: self.historyStore)
                }
            }
        }
    }

    var historyStore: CaptureHistoryStore?

    // MARK: - Helpers

    func showCaptureError(_ error: Error) {
        let nsError = error as NSError
        let desc = nsError.localizedDescription.lowercased()
        let isPermission = nsError.code == 7
            || nsError.domain.contains("ScreenCapture")
            || desc.contains("not authorized")
            || desc.contains("permission")
            || desc.contains("access")
            || desc.contains("denied")

        NSApp.activate(ignoringOtherApps: true)
        if isPermission {
            hasScreenRecordingPermission = false
            showPermissionAlert()
        } else {
            let alert = NSAlert()
            alert.messageText = "Capture Failed"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
    }

    private func showAlert(_ message: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

extension CaptureManager: ScreenRecorderDelegate {
    nonisolated func recorderDidStart() {
        Task { @MainActor in
            onRecordingStateChange?(true)
        }
    }
    nonisolated func recorderDidStop() {
        Task { @MainActor in
            onRecordingStateChange?(false)
        }
    }
    nonisolated func recorderDidFail(_ error: Error) {
        Task { @MainActor in
            showCaptureError(error)
            onRecordingStateChange?(false)
        }
    }
}

// MARK: - Self Timer Controller
class SelfTimerController {
    static let shared = SelfTimerController()
    private var timer: Timer?
    private var remainingSeconds = 0
    private var overlayWindow: NSPanel?
    private var countLabel: NSTextField?

    func start(seconds: Int, completion: @escaping () -> Void) {
        cancel()
        remainingSeconds = seconds
        showOverlay(seconds: seconds)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            self.remainingSeconds -= 1
            self.countLabel?.stringValue = self.remainingSeconds > 0 ? "\(self.remainingSeconds)" : ""
            if self.remainingSeconds <= 0 {
                t.invalidate()
                self.hideOverlay()
                completion()
            }
        }
    }

    private func showOverlay(seconds: Int) {
        guard let screen = NSScreen.main else { return }
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 200, height: 200),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces]

        let label = NSTextField(labelWithString: "\(seconds)")
        label.frame = CGRect(x: 0, y: 20, width: 200, height: 160)
        label.font = NSFont.boldSystemFont(ofSize: 130)
        label.textColor = .white
        label.alignment = .center
        label.shadow = {
            let s = NSShadow()
            s.shadowColor = .black.withAlphaComponent(0.6)
            s.shadowBlurRadius = 10
            return s
        }()
        panel.contentView?.addSubview(label)
        countLabel = label

        let cx = screen.frame.midX - 100
        let cy = screen.frame.midY - 100
        panel.setFrameOrigin(CGPoint(x: cx, y: cy))
        panel.orderFront(nil)
        overlayWindow = panel
    }

    private func hideOverlay() {
        overlayWindow?.orderOut(nil)
        overlayWindow = nil
        countLabel = nil
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        hideOverlay()
    }
}
