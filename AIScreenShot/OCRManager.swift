import Vision
import AppKit
import Foundation

class OCRManager {
    static let shared = OCRManager()
    private init() {}

    func recognizeText(in image: NSImage, completion: @escaping (String?) -> Void) {
        guard let cgImage = image.asCGImage else {
            completion(nil)
            return
        }

        let request = VNRecognizeTextRequest { request, error in
            if let error = error {
                print("OCR error:", error)
                completion(nil)
                return
            }

            let observations = request.results as? [VNRecognizedTextObservation] ?? []
            let text = observations
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")

            completion(text.isEmpty ? nil : text)
        }

        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US", "fr-FR", "de-DE", "es-ES", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR"]
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                print("VNImageRequestHandler error:", error)
                completion(nil)
            }
        }
    }

    func recognizeTextSynchronously(in image: NSImage) -> String? {
        var result: String?
        let semaphore = DispatchSemaphore(value: 0)
        recognizeText(in: image) { text in
            result = text
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }
}

// MARK: - OCR Result Window
class OCRResultWindowController: NSObject {
    private static var sharedController: OCRResultWindowController?
    private var window: NSPanel?

    static func show(text: String) {
        let controller = OCRResultWindowController()
        sharedController = controller
        controller.present(text: text)
    }

    private func present(text: String) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.title = "Captured Text (OCR)"
        panel.level = .floating
        panel.center()

        let vc = OCRResultViewController(text: text)
        panel.contentViewController = vc
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = panel
    }
}

class OCRResultViewController: NSViewController {
    private let recognizedText: String
    private var textView: NSTextView!

    init(text: String) {
        self.recognizedText = text
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 400))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    private func setupUI() {
        // Scroll + Text View
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        textView = NSTextView()
        textView.string = recognizedText
        textView.isEditable = true
        textView.isSelectable = true
        textView.font = NSFont.systemFont(ofSize: 14)
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.isRichText = false
        scrollView.documentView = textView

        // Button bar
        let copyBtn = NSButton(title: "Copy to Clipboard", target: self, action: #selector(copyText))
        copyBtn.bezelStyle = .rounded
        copyBtn.keyEquivalent = "c"
        copyBtn.keyEquivalentModifierMask = .command

        let closeBtn = NSButton(title: "Close", target: self, action: #selector(close))
        closeBtn.bezelStyle = .rounded
        closeBtn.keyEquivalent = "\u{1b}"

        let btnStack = NSStackView(views: [closeBtn, copyBtn])
        btnStack.spacing = 8
        btnStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(btnStack)

        NSLayoutConstraint.activate([
            btnStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            btnStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: btnStack.topAnchor, constant: -12)
        ])
    }

    @objc private func copyText() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(textView.string, forType: .string)
    }

    @objc private func close() {
        view.window?.close()
    }
}
