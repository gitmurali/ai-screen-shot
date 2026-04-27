import AppKit
import ScreenCaptureKit
import Foundation

typealias WindowSelectionCompletion = (SCWindow?) -> Void

class WindowSelectorController {

    static func show(scWindows: [SCWindow], completion: @escaping WindowSelectionCompletion) {
        DispatchQueue.main.async {
            let vc = WindowPickerViewController(windows: scWindows, completion: completion)
            let panel = NSPanel(contentViewController: vc)
            panel.title = "Capture Window"
            panel.styleMask = [.titled, .closable, .resizable]
            panel.setContentSize(NSSize(width: 720, height: 520))
            panel.center()
            panel.level = .floating
            let wc = NSWindowController(window: panel)
            wc.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

class WindowPickerViewController: NSViewController {
    private let windows: [SCWindow]
    private let completion: WindowSelectionCompletion
    private var collectionView: NSCollectionView!
    private var selectedIndex: Int?
    private var thumbnails: [Int: NSImage] = [:]

    init(windows: [SCWindow], completion: @escaping WindowSelectionCompletion) {
        self.windows = windows
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 520))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        loadThumbnails()
    }

    private func setupUI() {
        // Button bar
        let captureBtn = NSButton(title: "Capture Selected", target: self, action: #selector(captureSelected))
        captureBtn.keyEquivalent = "\r"
        captureBtn.bezelStyle = .rounded

        let cancelBtn = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelBtn.bezelStyle = .rounded

        let btnStack = NSStackView(views: [cancelBtn, captureBtn])
        btnStack.spacing = 8
        btnStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(btnStack)
        NSLayoutConstraint.activate([
            btnStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            btnStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16)
        ])

        // Collection view
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 210, height: 170)
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 12
        layout.sectionInset = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

        collectionView = NSCollectionView()
        collectionView.collectionViewLayout = layout
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = false
        collectionView.register(WindowCell.self, forItemWithIdentifier: NSUserInterfaceItemIdentifier("WCell"))
        collectionView.backgroundColors = [NSColor.windowBackgroundColor]
        scrollView.documentView = collectionView

        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: btnStack.topAnchor, constant: -12)
        ])
    }

    private func loadThumbnails() {
        // Use app icons as thumbnails; load window thumbnails async via SCK
        for (index, window) in windows.enumerated() {
            Task {
                do {
                    let filter = SCContentFilter(desktopIndependentWindow: window)
                    let config = SCStreamConfiguration()
                    config.width = 210
                    config.height = 160
                    config.scalesToFit = true
                    let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    let img = NSImage(cgImage: cgImage, size: NSSize(width: 210, height: 160))
                    await MainActor.run { [weak self] in
                        self?.thumbnails[index] = img
                        self?.collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
                    }
                } catch {
                    // Use app icon fallback
                    if let pid = window.owningApplication?.processID,
                       let app = NSRunningApplication(processIdentifier: pid) {
                        let icon = app.icon ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)!
                        await MainActor.run { [weak self] in
                            self?.thumbnails[index] = icon
                            self?.collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
                        }
                    }
                }
            }
        }
    }

    @objc private func captureSelected() {
        guard let idx = selectedIndex else { return }
        let window = windows[idx]
        view.window?.close()
        completion(window)
    }

    @objc private func cancel() {
        view.window?.close()
        completion(nil)
    }
}

extension WindowPickerViewController: NSCollectionViewDataSource, NSCollectionViewDelegate {
    func collectionView(_ cv: NSCollectionView, numberOfItemsInSection section: Int) -> Int { windows.count }

    func collectionView(_ cv: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = cv.makeItem(withIdentifier: NSUserInterfaceItemIdentifier("WCell"), for: indexPath) as! WindowCell
        let window = windows[indexPath.item]
        let appName = window.owningApplication?.applicationName ?? "Unknown"
        let title = window.title ?? "Untitled"
        item.configure(appName: appName, title: title, thumbnail: thumbnails[indexPath.item])
        return item
    }

    func collectionView(_ cv: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        selectedIndex = indexPaths.first?.item
    }
}

class WindowCell: NSCollectionViewItem {
    private var thumbView: NSImageView!
    private var titleLabel: NSTextField!
    private var subtitleLabel: NSTextField!

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 210, height: 170))
        view.wantsLayer = true
        view.layer?.cornerRadius = 8
        view.layer?.borderWidth = 2
        view.layer?.borderColor = NSColor.clear.cgColor

        thumbView = NSImageView(frame: NSRect(x: 4, y: 38, width: 202, height: 128))
        thumbView.imageScaling = .scaleProportionallyUpOrDown
        thumbView.imageAlignment = .alignCenter
        thumbView.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        view.addSubview(thumbView)

        titleLabel = NSTextField(labelWithString: "")
        titleLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        titleLabel.frame = NSRect(x: 4, y: 20, width: 202, height: 16)
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        view.addSubview(titleLabel)

        subtitleLabel = NSTextField(labelWithString: "")
        subtitleLabel.font = NSFont.systemFont(ofSize: 10)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.frame = NSRect(x: 4, y: 4, width: 202, height: 14)
        subtitleLabel.alignment = .center
        subtitleLabel.lineBreakMode = .byTruncatingTail
        view.addSubview(subtitleLabel)
    }

    func configure(appName: String, title: String, thumbnail: NSImage?) {
        thumbView.image = thumbnail ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        titleLabel.stringValue = appName
        subtitleLabel.stringValue = title
    }

    override var isSelected: Bool {
        didSet {
            view.layer?.borderColor = isSelected ? NSColor.systemBlue.cgColor : NSColor.clear.cgColor
            view.layer?.backgroundColor = isSelected ? NSColor.systemBlue.withAlphaComponent(0.1).cgColor : NSColor.clear.cgColor
        }
    }
}
