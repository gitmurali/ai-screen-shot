import AVFoundation
import ScreenCaptureKit
import AppKit

protocol ScreenRecorderDelegate: AnyObject {
    func recorderDidStart()
    func recorderDidStop()
    func recorderDidFail(_ error: Error)
}

class ScreenRecorder: NSObject {
    weak var delegate: ScreenRecorderDelegate?
    private(set) var isRecording = false

    private var stream: SCStream?
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var firstSampleTime: CMTime?
    private var outputURL: URL?
    private var continuation: CheckedContinuation<URL?, Never>?

    // MARK: - Start

    func start(displayID: CGDirectDisplayID, cropRect: CGRect?, settings: SettingsStore) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw NSError(domain: "ScreenRecorder", code: 1, userInfo: [NSLocalizedDescriptionKey: "Display not found"])
        }

        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])

        let config = SCStreamConfiguration()
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        if let crop = cropRect {
            config.sourceRect = crop
            config.width = Int(crop.width * scale)
            config.height = Int(crop.height * scale)
        } else {
            config.width = display.width
            config.height = display.height
        }
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(settings.recordingFPS))
        config.showsCursor = settings.showRecordingCursor
        config.capturesAudio = settings.includeAudio

        // Set up output file
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd at HH.mm.ss"
        let ext = settings.recordingFormat == .mp4 ? "mp4" : (settings.recordingFormat == .mov ? "mov" : "mp4")
        let filename = "Recording \(formatter.string(from: Date())).\(ext)"
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        outputURL = desktop.appendingPathComponent(filename)

        setupAssetWriter(width: config.width, height: config.height, settings: settings)

        stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream?.addStreamOutput(self, type: .screen, sampleHandlerQueue: .global(qos: .userInitiated))
        if settings.includeAudio {
            try? stream?.addStreamOutput(self, type: .audio, sampleHandlerQueue: .global(qos: .userInitiated))
        }
        try await stream?.startCapture()

        isRecording = true
        await MainActor.run { delegate?.recorderDidStart() }
    }

    // MARK: - Stop

    func stop() async -> URL? {
        guard isRecording else { return nil }
        isRecording = false

        try? await stream?.stopCapture()
        stream = nil

        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            finishWriting()
        }
    }

    // MARK: - Asset Writer Setup

    private func setupAssetWriter(width: Int, height: Int, settings: SettingsStore) {
        guard let url = outputURL else { return }
        try? FileManager.default.removeItem(at: url)
        assetWriter = try? AVAssetWriter(url: url, fileType: .mp4)

        let bitsPerSecond = Int(Double(width * height) * 2.0 * settings.recordingQuality.bitRateMultiplier)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitsPerSecond,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput?.expectsMediaDataInRealTime = true

        if let vi = videoInput { assetWriter?.add(vi) }

        if settings.includeAudio {
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 128000
            ]
            audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audioInput?.expectsMediaDataInRealTime = true
            if let ai = audioInput { assetWriter?.add(ai) }
        }
    }

    private func finishWriting() {
        guard let writer = assetWriter else {
            continuation?.resume(returning: nil)
            continuation = nil
            return
        }
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        writer.finishWriting { [weak self] in
            guard let self = self else { return }
            let url = writer.status == .completed ? self.outputURL : nil
            self.continuation?.resume(returning: url)
            self.continuation = nil
        }
    }
}

// MARK: - SCStreamOutput
extension ScreenRecorder: SCStreamOutput {
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard isRecording,
              let writer = assetWriter,
              sampleBuffer.isValid else { return }

        if firstSampleTime == nil {
            firstSampleTime = sampleBuffer.presentationTimeStamp
            writer.startWriting()
            writer.startSession(atSourceTime: sampleBuffer.presentationTimeStamp)
        }

        switch outputType {
        case .screen:
            if let vi = videoInput, vi.isReadyForMoreMediaData {
                vi.append(sampleBuffer)
            }
        case .audio:
            if let ai = audioInput, ai.isReadyForMoreMediaData {
                ai.append(sampleBuffer)
            }
        case .microphone:
            if let ai = audioInput, ai.isReadyForMoreMediaData {
                ai.append(sampleBuffer)
            }
        @unknown default:
            break
        }
    }
}

// MARK: - SCStreamDelegate
extension ScreenRecorder: SCStreamDelegate {
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            delegate?.recorderDidFail(error)
        }
    }
}

// MARK: - Recording Overlay (red dot in menu bar is handled by StatusBarController)
