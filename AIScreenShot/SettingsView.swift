import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var selectedTab = "Capture"

    var body: some View {
        TabView(selection: $selectedTab) {
            CaptureSettingsTab()
                .tabItem { Label("Capture", systemImage: "camera") }
                .tag("Capture")

            RecordingSettingsTab()
                .tabItem { Label("Recording", systemImage: "record.circle") }
                .tag("Recording")

            StorageSettingsTab()
                .tabItem { Label("Storage", systemImage: "internaldrive") }
                .tag("Storage")

            HotKeysTab()
                .tabItem { Label("Hot Keys", systemImage: "keyboard") }
                .tag("HotKeys")

            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag("About")
        }
        .environmentObject(settings)
        .frame(width: 500, height: 360)
        .fixedSize()
    }
}

// MARK: - Capture Tab
struct CaptureSettingsTab: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Screenshot") {
                Picker("Format", selection: Binding(
                    get: { settings.imageFormat },
                    set: { settings.imageFormat = $0 }
                )) {
                    ForEach(ImageFormat.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                Toggle("Show annotation editor after capture", isOn: $settings.showAnnotationAfterCapture)
                Toggle("Show floating thumbnail after capture", isOn: $settings.showFloatingThumbnail)
                Toggle("Copy to clipboard after capture", isOn: $settings.copyToClipboardAfterCapture)
                Toggle("Capture mouse cursor", isOn: $settings.captureMouseCursor)

                if settings.showFloatingThumbnail {
                    HStack {
                        Text("Thumbnail duration")
                        Slider(value: $settings.floatingThumbnailDuration, in: 1...10, step: 0.5)
                        Text("\(settings.floatingThumbnailDuration, specifier: "%.1f")s")
                            .frame(width: 40, alignment: .trailing)
                            .monospacedDigit()
                    }
                }

                HStack {
                    Text("Self-timer default")
                    Picker("", selection: $settings.selfTimerDuration) {
                        Text("3s").tag(3)
                        Text("5s").tag(5)
                        Text("10s").tag(10)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }
        }
        .padding()
    }
}

// MARK: - Recording Tab
struct RecordingSettingsTab: View {
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Video") {
                Picker("Format", selection: Binding(
                    get: { settings.recordingFormat },
                    set: { settings.recordingFormat = $0 }
                )) {
                    ForEach(RecordingFormat.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                Picker("Quality", selection: Binding(
                    get: { settings.recordingQuality },
                    set: { settings.recordingQuality = $0 }
                )) {
                    ForEach(RecordingQuality.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("Frame rate")
                    Picker("", selection: $settings.recordingFPS) {
                        Text("24 fps").tag(24)
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }
            }

            Section("Audio") {
                Toggle("Capture system audio", isOn: $settings.includeAudio)
                Toggle("Capture microphone", isOn: $settings.includeMicrophone)
            }

            Section("Display") {
                Toggle("Show cursor in recording", isOn: $settings.showRecordingCursor)
            }
        }
        .padding()
    }
}

// MARK: - Storage Tab
struct StorageSettingsTab: View {
    @EnvironmentObject var settings: SettingsStore
    @State private var showingPicker = false

    var saveLocationDisplay: String {
        settings.saveLocationRaw.isEmpty ? "Desktop (default)" : settings.saveLocationURL.path
    }

    var body: some View {
        Form {
            Section("Save Location") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "folder")
                            .foregroundColor(.accentColor)
                        Text(saveLocationDisplay)
                            .foregroundColor(settings.saveLocationRaw.isEmpty ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Choose…") {
                            let panel = NSOpenPanel()
                            panel.canChooseDirectories = true
                            panel.canChooseFiles = false
                            panel.allowsMultipleSelection = false
                            panel.prompt = "Select"
                            panel.message = "Choose where annotated screenshots are saved"
                            if panel.runModal() == .OK, let url = panel.url {
                                settings.saveLocationRaw = url.path
                            }
                        }
                        if !settings.saveLocationRaw.isEmpty {
                            Button("Reset") {
                                settings.saveLocationRaw = ""
                            }
                            .foregroundColor(.secondary)
                        }
                    }
                    Text("Annotated screenshots are saved here when you click Save in the editor.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack(spacing: 4) {
                        Button("Open Folder") {
                            NSWorkspace.shared.open(settings.saveLocationURL)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }
            }

            Section("History") {
                HStack {
                    Text("Keep history for")
                    Picker("", selection: $settings.historyMaxDays) {
                        Text("7 days").tag(7)
                        Text("14 days").tag(14)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 120)
                }

                Button("Open History Folder") {
                    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                    let historyDir = support.appendingPathComponent("ScreenSnap/History")
                    NSWorkspace.shared.open(historyDir)
                }
            }
        }
        .padding()
    }
}

// MARK: - Hot Keys Tab
struct HotKeysTab: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Default Hot Keys")
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow {
                    Text("Capture Area").foregroundColor(.secondary)
                    hotKeyBadge("⌘⇧4")
                }
                GridRow {
                    Text("Capture Fullscreen").foregroundColor(.secondary)
                    hotKeyBadge("⌘⇧3")
                }
                GridRow {
                    Text("Capture Window").foregroundColor(.secondary)
                    hotKeyBadge("⌘⇧5")
                }
                GridRow {
                    Text("Capture OCR").foregroundColor(.secondary)
                    hotKeyBadge("⌘⇧6")
                }
                GridRow {
                    Text("Record Screen").foregroundColor(.secondary)
                    hotKeyBadge("⌘⇧R")
                }
            }

            Text("Note: Grant accessibility permission in System Settings > Privacy & Security > Accessibility to enable global hot keys.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func hotKeyBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(.caption, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(NSColor.controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
    }
}

// MARK: - About Tab
struct AboutTab: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)

            Text("ScreenSnap")
                .font(.title.bold())

            Text("Version 1.0")
                .foregroundColor(.secondary)

            Text("A powerful screenshot and recording tool for macOS.\nBuilt with SwiftUI and ScreenCaptureKit.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .font(.caption)

            Divider()

            Button("Open Application Support Folder") {
                let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                NSWorkspace.shared.open(support.appendingPathComponent("ScreenSnap"))
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
