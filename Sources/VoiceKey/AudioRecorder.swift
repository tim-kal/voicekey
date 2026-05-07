@preconcurrency import AVFoundation
import Foundation

struct RecordingFile {
    let url: URL
    let durationSeconds: Double
}

struct RecordingStatus {
    let durationSeconds: Double
    let estimatedBytes: Int
    let remainingSeconds: Double

    var isNearLimit: Bool {
        remainingSeconds <= 60
    }
}

enum RecordingLimits {
    static let audioBitRate = 64_000
    static let maxTranscriptionUploadBytes = 24 * 1_024 * 1_024
    static let maxLocalParakeetDurationSeconds = 29.0

    static var estimatedBytesPerSecond: Double {
        Double(audioBitRate) / 8
    }

    static var estimatedMaxDurationSeconds: Double {
        Double(maxTranscriptionUploadBytes) / estimatedBytesPerSecond
    }

    static func estimatedBytes(durationSeconds: Double) -> Int {
        Int((max(0, durationSeconds) * estimatedBytesPerSecond).rounded(.up))
    }
}

@MainActor
final class AudioRecorder: NSObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    private(set) var currentURL: URL?
    private var startDate: Date?

    var isRecording: Bool {
        recorder?.isRecording ?? false
    }

    var normalizedLevel: Double {
        guard let recorder, recorder.isRecording else { return 0 }
        recorder.updateMeters()
        let power = max(-60, min(0, recorder.averagePower(forChannel: 0)))
        return pow(10, Double(power) / 40)
    }

    func recordingStatus(maxDurationSeconds: Double? = nil) -> RecordingStatus? {
        guard isRecording else { return nil }
        let duration = elapsedSeconds
        let estimatedBytes = RecordingLimits.estimatedBytes(durationSeconds: duration)
        let remainingBytes = max(0, RecordingLimits.maxTranscriptionUploadBytes - estimatedBytes)
        let remainingByBytes = Double(remainingBytes) / RecordingLimits.estimatedBytesPerSecond
        let remainingSeconds: Double
        if let maxDurationSeconds {
            remainingSeconds = min(remainingByBytes, max(0, maxDurationSeconds - duration))
        } else {
            remainingSeconds = remainingByBytes
        }
        return RecordingStatus(
            durationSeconds: duration,
            estimatedBytes: estimatedBytes,
            remainingSeconds: remainingSeconds
        )
    }

    private var elapsedSeconds: Double {
        recorder?.currentTime ?? startDate.map { Date().timeIntervalSince($0) } ?? 0
    }

    func start() async throws {
        let allowed = await requestMicrophonePermission()
        guard allowed else { throw VoiceKeyError.microphoneDenied }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("voicekey-\(UUID().uuidString)")
            .appendingPathExtension("m4a")

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: RecordingLimits.audioBitRate,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        let audioRecorder = try AVAudioRecorder(url: url, settings: settings)
        audioRecorder.delegate = self
        audioRecorder.isMeteringEnabled = true
        audioRecorder.prepareToRecord()
        guard audioRecorder.record() else {
            throw VoiceKeyError.recordingDidNotStart
        }

        recorder = audioRecorder
        currentURL = url
        startDate = Date()
    }

    func stop() -> RecordingFile {
        let duration = elapsedSeconds
        let url = currentURL ?? FileManager.default.temporaryDirectory.appendingPathComponent("missing.m4a")
        recorder?.stop()
        recorder = nil
        currentURL = nil
        startDate = nil
        return RecordingFile(url: url, durationSeconds: max(0, duration))
    }

    private func requestMicrophonePermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }
}
