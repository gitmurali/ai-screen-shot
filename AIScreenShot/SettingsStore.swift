import Foundation
import SwiftUI

class SettingsStore: ObservableObject {
    @AppStorage("saveLocation") var saveLocationRaw: String = ""
    @AppStorage("imageFormat") var imageFormatRaw: String = "PNG"
    @AppStorage("showAnnotationAfterCapture") var showAnnotationAfterCapture: Bool = true
    @AppStorage("showFloatingThumbnail") var showFloatingThumbnail: Bool = true
    @AppStorage("floatingThumbnailDuration") var floatingThumbnailDuration: Double = 4.0
    @AppStorage("captureMouseCursor") var captureMouseCursor: Bool = false
    @AppStorage("captureDropShadow") var captureDropShadow: Bool = true
    @AppStorage("recordingFPS") var recordingFPS: Int = 30
    @AppStorage("recordingQualityRaw") var recordingQualityRaw: String = "High"
    @AppStorage("recordingFormatRaw") var recordingFormatRaw: String = "MP4"
    @AppStorage("includeAudio") var includeAudio: Bool = false
    @AppStorage("includeMicrophone") var includeMicrophone: Bool = false
    @AppStorage("showRecordingCursor") var showRecordingCursor: Bool = true
    @AppStorage("selfTimerDuration") var selfTimerDuration: Int = 3
    @AppStorage("historyMaxDays") var historyMaxDays: Int = 30
    @AppStorage("copyToClipboardAfterCapture") var copyToClipboardAfterCapture: Bool = true

    var imageFormat: ImageFormat {
        get { ImageFormat(rawValue: imageFormatRaw) ?? .png }
        set { imageFormatRaw = newValue.rawValue }
    }

    var recordingQuality: RecordingQuality {
        get { RecordingQuality(rawValue: recordingQualityRaw) ?? .high }
        set { recordingQualityRaw = newValue.rawValue }
    }

    var recordingFormat: RecordingFormat {
        get { RecordingFormat(rawValue: recordingFormatRaw) ?? .mp4 }
        set { recordingFormatRaw = newValue.rawValue }
    }

    var saveLocationURL: URL {
        if saveLocationRaw.isEmpty {
            return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        }
        return URL(fileURLWithPath: saveLocationRaw)
    }
}

enum ImageFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case jpg = "JPG"
    case tiff = "TIFF"
    var id: String { rawValue }
    var fileExtension: String { rawValue.lowercased() }
}

enum RecordingFormat: String, CaseIterable, Identifiable {
    case mp4 = "MP4"
    case mov = "MOV"
    case gif = "GIF"
    var id: String { rawValue }
}

enum RecordingQuality: String, CaseIterable, Identifiable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"
    var id: String { rawValue }
    var bitRateMultiplier: Double {
        switch self {
        case .low: return 1.0
        case .medium: return 2.0
        case .high: return 4.0
        }
    }
}
