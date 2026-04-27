import Foundation
import AppKit

enum CaptureType: String, Codable {
    case area, fullscreen, window, scrolling, ocr, recording
    var displayName: String {
        switch self {
        case .area: return "Area"
        case .fullscreen: return "Fullscreen"
        case .window: return "Window"
        case .scrolling: return "Scrolling"
        case .ocr: return "OCR"
        case .recording: return "Recording"
        }
    }
}

struct CaptureItem: Codable, Identifiable {
    let id: UUID
    let timestamp: Date
    let type: CaptureType
    let filePath: URL

    var thumbnailImage: NSImage? {
        guard FileManager.default.fileExists(atPath: filePath.path) else { return nil }
        return NSImage(contentsOf: filePath)
    }
}

class CaptureHistoryStore: ObservableObject {
    @Published var items: [CaptureItem] = []

    private let historyDir: URL
    private let metaFile: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        historyDir = support.appendingPathComponent("AIScreenShot/History", isDirectory: true)
        metaFile = support.appendingPathComponent("AIScreenShot/history.json")
        try? FileManager.default.createDirectory(at: historyDir, withIntermediateDirectories: true)
        load()
    }

    func add(_ item: CaptureItem) {
        DispatchQueue.main.async {
            self.items.insert(item, at: 0)
            self.save()
        }
    }

    func remove(_ item: CaptureItem) {
        items.removeAll { $0.id == item.id }
        try? FileManager.default.removeItem(at: item.filePath)
        save()
    }

    func removeAll() {
        for item in items {
            try? FileManager.default.removeItem(at: item.filePath)
        }
        items.removeAll()
        save()
    }

    func pruneOldItems(maxDays: Int) {
        let cutoff = Calendar.current.date(byAdding: .day, value: -maxDays, to: Date()) ?? Date.distantPast
        let stale = items.filter { $0.timestamp < cutoff }
        stale.forEach { remove($0) }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: metaFile)
    }

    private func load() {
        guard let data = try? Data(contentsOf: metaFile),
              let decoded = try? JSONDecoder().decode([CaptureItem].self, from: data) else { return }
        items = decoded.filter { FileManager.default.fileExists(atPath: $0.filePath.path) }
    }

    // Save a new image to the history directory and return a CaptureItem
    func save(image: NSImage, type: CaptureType, format: ImageFormat) -> CaptureItem? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd at HH.mm.ss"
        let name = "Screenshot \(formatter.string(from: Date())).\(format.fileExtension)"
        let url = historyDir.appendingPathComponent(name)

        let data: Data?
        switch format {
        case .png: data = image.pngData()
        case .jpg: data = image.jpegData()
        case .tiff: data = image.tiffRepresentation
        }

        guard let d = data, (try? d.write(to: url)) != nil else { return nil }
        let item = CaptureItem(id: UUID(), timestamp: Date(), type: type, filePath: url)
        add(item)
        return item
    }
}
