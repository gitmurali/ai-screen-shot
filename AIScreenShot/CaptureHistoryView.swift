import SwiftUI
import AppKit

// MARK: - History window entry point
class CaptureHistoryWindowController: NSObject {
    private static var controller: NSWindowController?

    static func show(store: CaptureHistoryStore) {
        let view = CaptureHistoryView(store: store)
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "Capture History"
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 860, height: 600))
        win.minSize = NSSize(width: 500, height: 400)
        win.center()
        let wc = NSWindowController(window: win)
        controller = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - SwiftUI History View
struct CaptureHistoryView: View {
    @ObservedObject var store: CaptureHistoryStore
    @State private var searchText = ""
    @State private var selectedItem: CaptureItem?
    @State private var hoveredItem: CaptureItem?
    @State private var showDeleteConfirm = false

    private let columns = [
        GridItem(.adaptive(minimum: 160, maximum: 220), spacing: 12)
    ]

    var filteredItems: [CaptureItem] {
        if searchText.isEmpty { return store.items }
        return store.items.filter {
            $0.type.displayName.localizedCaseInsensitiveContains(searchText) ||
            dateString($0.timestamp).localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search + action bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search history…", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("\(filteredItems.count) item\(filteredItems.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if store.items.count > 0 {
                    Button("Clear All") { showDeleteConfirm = true }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            if filteredItems.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text(store.items.isEmpty ? "No captures yet" : "No results for \"\(searchText)\"")
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filteredItems) { item in
                            HistoryItemView(item: item, isSelected: selectedItem?.id == item.id)
                                .onTapGesture { selectedItem = item }
                                .onTapGesture(count: 2) { openItem(item) }
                                .contextMenu { itemContextMenu(item) }
                        }
                    }
                    .padding(16)
                }
            }

            // Detail bar when item selected
            if let item = selectedItem {
                Divider()
                HStack {
                    Image(systemName: iconName(for: item.type))
                    Text(item.type.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("•")
                        .foregroundColor(.secondary)
                    Text(dateString(item.timestamp))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if FileManager.default.fileExists(atPath: item.filePath.path) {
                        Text("•")
                            .foregroundColor(.secondary)
                        Text(fileSizeString(item.filePath))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Open") { openItem(item) }
                        .controlSize(.small)
                    Button("Annotate") { annotateItem(item) }
                        .controlSize(.small)
                    Button("Copy") { copyItem(item) }
                        .controlSize(.small)
                    Button("Reveal in Finder") { revealItem(item) }
                        .controlSize(.small)
                    Button(role: .destructive) { deleteItem(item) } label: {
                        Text("Delete")
                    }
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(NSColor.windowBackgroundColor))
            }
        }
        .alert("Clear all history?", isPresented: $showDeleteConfirm) {
            Button("Clear All", role: .destructive) { store.removeAll(); selectedItem = nil }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently delete all \(store.items.count) captures.")
        }
    }

    @ViewBuilder
    private func itemContextMenu(_ item: CaptureItem) -> some View {
        Button("Open") { openItem(item) }
        Button("Annotate") { annotateItem(item) }
        Button("Copy to Clipboard") { copyItem(item) }
        Button("Reveal in Finder") { revealItem(item) }
        Button("Pin to Screen") { pinItem(item) }
        Divider()
        Button("Delete", role: .destructive) { deleteItem(item) }
    }

    private func openItem(_ item: CaptureItem) {
        guard let image = item.thumbnailImage else { return }
        AnnotationWindowController.show(image: image, captureItem: item, historyStore: store)
    }

    private func annotateItem(_ item: CaptureItem) {
        guard let image = item.thumbnailImage else { return }
        AnnotationWindowController.show(image: image, captureItem: item, historyStore: store)
    }

    private func copyItem(_ item: CaptureItem) {
        guard let image = item.thumbnailImage else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }

    private func revealItem(_ item: CaptureItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.filePath])
    }

    private func pinItem(_ item: CaptureItem) {
        guard let image = item.thumbnailImage else { return }
        PinWindowController.pin(image: image)
    }

    private func deleteItem(_ item: CaptureItem) {
        if selectedItem?.id == item.id { selectedItem = nil }
        store.remove(item)
    }

    private func dateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    private func fileSizeString(_ url: URL) -> String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int else { return "" }
        let kb = Double(size) / 1024
        if kb < 1024 { return String(format: "%.0f KB", kb) }
        return String(format: "%.1f MB", kb / 1024)
    }

    private func iconName(for type: CaptureType) -> String {
        switch type {
        case .area: return "selection.pin.in.out"
        case .fullscreen: return "display"
        case .window: return "macwindow"
        case .scrolling: return "arrow.down.doc"
        case .ocr: return "text.viewfinder"
        case .recording: return "record.circle"
        }
    }
}

// MARK: - Individual history item cell
struct HistoryItemView: View {
    let item: CaptureItem
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let image = item.thumbnailImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: "photo")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .background(Color(NSColor.controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))

            HStack(spacing: 4) {
                Image(systemName: typeIcon)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(timeString)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 2)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
    }

    private var typeIcon: String {
        switch item.type {
        case .area: return "selection.pin.in.out"
        case .fullscreen: return "display"
        case .window: return "macwindow"
        case .scrolling: return "arrow.down.doc"
        case .ocr: return "text.viewfinder"
        case .recording: return "record.circle"
        }
    }

    private var timeString: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: item.timestamp, relativeTo: Date())
    }
}
