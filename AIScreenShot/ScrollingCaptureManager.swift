import AppKit
import ScreenCaptureKit
import Foundation

class ScrollingCaptureManager: NSObject {
    static let shared = ScrollingCaptureManager()
    private override init() {}

    private var isCapturing = false
    private var capturedFrames: [NSImage] = []
    private var completion: ((NSImage?) -> Void)?
    private var captureRect: CGRect = .zero
    private var displayID: CGDirectDisplayID = 0
    private var overlayPanel: NSPanel?
    private var stopPanel: NSPanel?
    private var scrollMonitor: Any?
    private var keyMonitor: Any?
    private var captureWorkItem: DispatchWorkItem?

    func start(completion: @escaping (NSImage?) -> Void) {
        guard !isCapturing else { return }
        self.completion = completion

        // Step 1: Select the area to capture
        AreaSelectorView.show { [weak self] rect, displayID in
            guard let self = self, let rect = rect else { return }
            self.captureRect = rect
            self.displayID = displayID
            self.beginScrollCapture()
        }
    }

    private func beginScrollCapture() {
        isCapturing = true
        capturedFrames.removeAll()
        captureWorkItem?.cancel()
        captureWorkItem = nil

        // Don't show overlay - keep it silent to avoid artifacts in captures
        // Just show the stop panel

        // Capture initial frame
        captureFrame()

        // Monitor scroll events
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] _ in
            guard let self = self, self.isCapturing else { return }
            // Debounce: capture after scroll settles (300ms for more frequent captures)
            self.captureWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.captureFrame()
            }
            self.captureWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }

        // Monitor stop command (Cmd+Shift+S)
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.modifierFlags.contains([.command, .shift]) && event.charactersIgnoringModifiers == "s" {
                self?.stopCapture()
            }
        }

        // Show stop button panel with frame count
        stopPanel = makeStopPanel()
        stopPanel?.orderFrontRegardless()
    }

    @objc private func captureFrame() {
        guard isCapturing else { return }

        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == self.displayID }) else {
                    print("Display not found for displayID: \(self.displayID)")
                    return
                }

                let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
                let config = SCStreamConfiguration()
                config.width = display.width
                config.height = display.height
                config.scalesToFit = false

                let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)

                // Crop to selected area
                let scaleX = CGFloat(cgImage.width) / CGFloat(display.width)
                let scaleY = CGFloat(cgImage.height) / CGFloat(display.height)
                let pixelRect = CGRect(
                    x: self.captureRect.origin.x * scaleX,
                    y: self.captureRect.origin.y * scaleY,
                    width: self.captureRect.width * scaleX,
                    height: self.captureRect.height * scaleY
                )

                guard let cropped = cgImage.cropping(to: pixelRect) else {
                    print("Failed to crop image to rect: \(pixelRect)")
                    return
                }
                let frame = NSImage(cgImage: cropped, size: self.captureRect.size)

                await MainActor.run { [weak self] in
                    guard let self = self else { return }

                    // Skip if this frame is too similar to the last frame (prevents duplicates)
                    if let lastFrame = self.capturedFrames.last,
                       self.areFramesSimilar(lastFrame, frame) {
                        print("Skipping duplicate frame (total: \(self.capturedFrames.count))")
                        return
                    }

                    self.capturedFrames.append(frame)
                    print("Captured frame \(self.capturedFrames.count)")
                }
            } catch {
                print("Capture frame error: \(error)")
                // Check if it's a permission error
                if error.localizedDescription.contains("not authorized") ||
                   error.localizedDescription.contains("permission") {
                    await MainActor.run {
                        let alert = NSAlert()
                        alert.messageText = "Screen Recording Permission Required"
                        alert.informativeText = "Please grant Screen Recording permission in System Settings → Privacy & Security → Screen Recording"
                        alert.alertStyle = .warning
                        alert.addButton(withTitle: "OK")
                        alert.runModal()
                        self.stopCapture()
                    }
                }
            }
        }
    }

    private func stopCapture() {
        guard isCapturing else { return }

        // Cancel any pending debounced captures
        captureWorkItem?.cancel()
        captureWorkItem = nil

        // Remove event monitors first
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
            scrollMonitor = nil
        }
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }

        // Capture one final frame BEFORE stopping
        captureFrame()

        // Now stop capturing
        isCapturing = false

        // Hide UI
        hideOverlay()
        stopPanel?.orderOut(nil)
        stopPanel = nil

        // Stitch frames and return result after a delay (to let final frame finish capturing)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }

            if self.capturedFrames.isEmpty {
                self.completion?(nil)
                return
            }

            let result = self.stitchFrames()
            self.completion?(result)
            self.capturedFrames.removeAll()
        }
    }

    private func stitchFrames() -> NSImage? {
        guard !capturedFrames.isEmpty else { return nil }

        if capturedFrames.count == 1 {
            return capturedFrames[0]
        }

        // Stitch with overlap detection
        let width = Int(capturedFrames[0].size.width)
        var totalHeight = Int(capturedFrames[0].size.height)

        // Estimate overlap by comparing bottom of previous with top of current
        var offsets: [Int] = [0]
        for i in 1..<capturedFrames.count {
            let overlap = findOverlap(capturedFrames[i-1], capturedFrames[i])
            let offset = offsets[i-1] + Int(capturedFrames[i-1].size.height) - overlap
            offsets.append(offset)
            totalHeight = max(totalHeight, offset + Int(capturedFrames[i].size.height))
        }

        // Create stitched image
        let stitched = NSImage(size: NSSize(width: width, height: totalHeight))
        stitched.lockFocus()

        for (i, frame) in capturedFrames.enumerated() {
            let y = CGFloat(totalHeight) - CGFloat(offsets[i]) - frame.size.height
            frame.draw(in: NSRect(x: 0, y: y, width: frame.size.width, height: frame.size.height))
        }

        stitched.unlockFocus()
        return stitched
    }

    private func areFramesSimilar(_ a: NSImage, _ b: NSImage) -> Bool {
        // Quick check: if dimensions differ, not similar
        guard a.size == b.size else { return false }

        guard let bmpA = a.bitmapRep(), let bmpB = b.bitmapRep() else { return false }

        let width = bmpA.pixelsWide
        let height = bmpA.pixelsHigh
        let sampleSize = 80 // Compare 80 sample points (less than before for more lenient check)

        var differences = 0
        let step = max(1, width * height / sampleSize)

        // Sample pixels across the image
        for i in stride(from: 0, to: width * height, by: step) {
            let x = i % width
            let y = i / width

            if let colorA = bmpA.colorAt(x: x, y: y),
               let colorB = bmpB.colorAt(x: x, y: y) {
                let diffR = abs(colorA.redComponent - colorB.redComponent)
                let diffG = abs(colorA.greenComponent - colorB.greenComponent)
                let diffB = abs(colorA.blueComponent - colorB.blueComponent)
                let avgDiff = (diffR + diffG + diffB) / 3.0

                // If any pixel differs by more than 8%, count it (was 5%, now more lenient)
                if avgDiff > 0.08 {
                    differences += 1
                }
            }
        }

        // If more than 5% of sampled pixels differ, frames are different (was 10%, now captures more)
        let similarityThreshold = sampleSize / 20
        return differences < similarityThreshold
    }

    private func findOverlap(_ a: NSImage, _ b: NSImage) -> Int {
        // Compare bottom portion of 'a' with top portion of 'b' to find overlap
        let height = Int(a.size.height)
        let width = Int(a.size.width)

        guard let bmpA = a.bitmapRep(), let bmpB = b.bitmapRep() else {
            // Fallback: assume 40% overlap
            return Int(a.size.height * 0.4)
        }

        var bestMatch = 0
        var bestScore = Int.max

        // Try different overlap amounts (from 15% to 65% of frame height)
        let minOverlap = Int(Double(height) * 0.15)
        let maxOverlap = Int(Double(height) * 0.65)
        let step = max(1, (maxOverlap - minOverlap) / 30) // 30 samples across range

        for overlap in stride(from: minOverlap, through: maxOverlap, by: step) {
            var diff = 0
            let compareRows = min(100, overlap) // Compare up to 100 rows

            // Compare bottom rows of A with top rows of B
            for row in 0..<compareRows {
                let rowA = height - overlap + row
                let rowB = row

                if rowA >= 0 && rowA < height && rowB >= 0 && rowB < height {
                    // Sample every 5th pixel per row for better accuracy
                    for col in stride(from: 0, to: width, by: 5) {
                        if let pixelA = bmpA.colorAt(x: col, y: rowA),
                           let pixelB = bmpB.colorAt(x: col, y: rowB) {
                            diff += abs(Int(pixelA.redComponent * 255) - Int(pixelB.redComponent * 255))
                            diff += abs(Int(pixelA.greenComponent * 255) - Int(pixelB.greenComponent * 255))
                            diff += abs(Int(pixelA.blueComponent * 255) - Int(pixelB.blueComponent * 255))
                        }
                    }
                }
            }

            if diff < bestScore {
                bestScore = diff
                bestMatch = overlap
            }
        }

        // If no good match found, use 40% default
        if bestMatch == 0 || bestScore > 1000000 {
            return Int(a.size.height * 0.4)
        }

        return bestMatch
    }

    // MARK: - Overlay UI

    private func showOverlay() {
        // captureRect is already in global screen coordinates from AreaSelectorView
        // Create panel covering the capture area
        let panel = NSPanel(
            contentRect: captureRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.15)
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true

        // Add border
        let border = NSBox(frame: NSRect(x: 0, y: 0, width: captureRect.width, height: captureRect.height))
        border.boxType = .custom
        border.borderColor = .systemBlue
        border.borderWidth = 3
        border.fillColor = .clear
        border.title = ""
        panel.contentView?.addSubview(border)

        // Add label at top
        let label = NSTextField(labelWithString: "Capturing: 1 frame")
        label.font = NSFont.boldSystemFont(ofSize: 14)
        label.textColor = .white
        label.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.9)
        label.alignment = .center
        label.frame = NSRect(x: 10, y: captureRect.height - 34, width: captureRect.width - 20, height: 24)
        panel.contentView?.addSubview(label)

        panel.orderFrontRegardless()
        overlayPanel = panel
    }

    private func updateOverlayCount() {
        guard let panel = overlayPanel,
              let label = panel.contentView?.subviews.last as? NSTextField else { return }
        label.stringValue = "Capturing: \(capturedFrames.count) frames"
    }

    private func hideOverlay() {
        overlayPanel?.orderOut(nil)
        overlayPanel = nil
    }

    private func makeStopPanel() -> NSPanel {
        guard let screen = NSScreen.main else { return NSPanel() }

        let panel = NSPanel(
            contentRect: NSRect(x: screen.frame.midX - 100, y: 60, width: 200, height: 50),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.backgroundColor = NSColor.black.withAlphaComponent(0.85)
        panel.isOpaque = false
        panel.hasShadow = true
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.cornerRadius = 12

        let btn = NSButton(title: "⏹ Stop (⌘⇧S)", target: self, action: #selector(stopButtonClicked))
        btn.frame = NSRect(x: 10, y: 10, width: 180, height: 30)
        btn.bezelStyle = .rounded
        btn.wantsLayer = true
        btn.layer?.backgroundColor = NSColor.systemRed.cgColor
        btn.layer?.cornerRadius = 6
        btn.isBordered = false
        (btn.cell as? NSButtonCell)?.attributedTitle = NSAttributedString(
            string: "⏹ Stop Capture (⌘⇧S)",
            attributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 13, weight: .semibold)]
        )
        panel.contentView?.addSubview(btn)

        return panel
    }

    @objc private func stopButtonClicked() {
        stopCapture()
    }
}

extension Notification.Name {
    static let scrollCaptureStop = Notification.Name("scrollCaptureStop")
    static let recordingDidStart = Notification.Name("recordingDidStart")
    static let recordingDidStop  = Notification.Name("recordingDidStop")
}

extension NSImage {
    func bitmapRep() -> NSBitmapImageRep? {
        guard let tiff = self.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep
    }
}
