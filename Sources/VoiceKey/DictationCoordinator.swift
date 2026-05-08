import AppKit
import Foundation

@MainActor
final class DictationCoordinator {
    let settings: SettingsStore
    let keychain: KeychainStore
    let history: HistoryStore
    let lastRecordingStore: LastRecordingStore

    private let recorder: AudioRecorder
    private let transcription: OpenAITranscriptionService
    private let localParakeet: LocalParakeetTranscriptionService
    private let inserter: TextInserter
    private let onStatusChange: (String) -> Void
    private var activeTrigger: String?
    private var limitTimer: Timer?

    var normalizedLevel: Double {
        recorder.normalizedLevel
    }

    var recordingStatus: RecordingStatus? {
        recorder.recordingStatus(maxDurationSeconds: activeRecordingLimitSeconds)
    }

    private var activeRecordingLimitSeconds: Double? {
        switch settings.transcriptionProvider {
        case .openAI:
            return RecordingLimits.estimatedMaxDurationSeconds
        case .localParakeet:
            return RecordingLimits.maxLocalParakeetDurationSeconds
        }
    }

    init(
        settings: SettingsStore,
        keychain: KeychainStore,
        recorder: AudioRecorder,
        transcription: OpenAITranscriptionService,
        localParakeet: LocalParakeetTranscriptionService,
        inserter: TextInserter,
        history: HistoryStore,
        lastRecordingStore: LastRecordingStore,
        onStatusChange: @escaping (String) -> Void
    ) {
        self.settings = settings
        self.keychain = keychain
        self.recorder = recorder
        self.transcription = transcription
        self.localParakeet = localParakeet
        self.inserter = inserter
        self.history = history
        self.lastRecordingStore = lastRecordingStore
        self.onStatusChange = onStatusChange
    }

    func startDictation(trigger: String) {
        guard !recorder.isRecording else { return }
        activeTrigger = trigger
        onStatusChange("Recording")

        Task {
            do {
                try await recorder.start()
                startLimitTimer()
            } catch {
                onStatusChange("Recording failed")
                showError("Could not start recording", error)
                activeTrigger = nil
            }
        }
    }

    func stopDictation() {
        guard recorder.isRecording else { return }
        stopLimitTimer()
        let recording = recorder.stop()
        onStatusChange("Transcribing")

        Task {
            do {
                let cached = try lastRecordingStore.save(recording)
                try? FileManager.default.removeItem(at: recording.url)
                await transcribeAndInsert(cached.recordingFile, trigger: activeTrigger ?? "unknown")
            } catch {
                try? FileManager.default.removeItem(at: recording.url)
                activeTrigger = nil
                onStatusChange("Failed")
                showError("Could not cache recording", error)
            }
        }
    }

    func retryLastRecording() {
        guard let cached = lastRecordingStore.cachedRecording else {
            showError("No recording to retry", VoiceKeyError.noCachedRecording)
            return
        }

        guard !recorder.isRecording else { return }
        activeTrigger = "retry"
        onStatusChange("Transcribing")

        Task {
            await transcribeAndInsert(cached.recordingFile, trigger: "retry")
        }
    }

    var canRetryLastRecording: Bool {
        lastRecordingStore.cachedRecording != nil
    }

    private func transcribeAndInsert(_ recording: RecordingFile, trigger: String) async {
        let provider = settings.transcriptionProvider
        let openAIModel = settings.transcriptionModel
        let model = provider.historyModelName(openAIModel: openAIModel)
        let audioBytes = fileSize(recording.url)
        let estimatedCost = provider == .openAI
            ? CostEstimator.estimatedCostUSD(model: model, durationSeconds: recording.durationSeconds)
            : 0
        var transcribedText: String?
        var transcriptionSucceeded = false

        do {
            let raw = try await transcribe(recording: recording, provider: provider, openAIModel: openAIModel, audioBytes: audioBytes)
            transcriptionSucceeded = true

            let command = TextCommandParser.parse(raw)
            transcribedText = command.text
            let historyTranscript = settings.storeTranscriptTextInHistory ? command.text : ""

            onStatusChange("Inserting")
            let insertOutcome = try await inserter.insert(command.text, pressEnter: command.pressEnter)
            let status: String
            let errorMessage: String?
            switch insertOutcome {
            case .inserted:
                status = "inserted"
                errorMessage = nil
            case .copiedFallback(let message):
                status = "copied"
                errorMessage = message
            }

            history.append(HistoryEntry(
                id: UUID(),
                date: Date(),
                appName: FrontmostApp.currentName(),
                trigger: trigger,
                model: model,
                durationSeconds: recording.durationSeconds,
                audioBytes: audioBytes,
                estimatedCostUSD: estimatedCost,
                transcript: historyTranscript,
                status: status,
                errorMessage: errorMessage
            ))

            onStatusChange("Ready")
        } catch {
            history.append(HistoryEntry(
                id: UUID(),
                date: Date(),
                appName: FrontmostApp.currentName(),
                trigger: trigger,
                model: model,
                durationSeconds: recording.durationSeconds,
                audioBytes: audioBytes,
                estimatedCostUSD: transcriptionSucceeded ? estimatedCost : nil,
                transcript: settings.storeTranscriptTextInHistory ? (transcribedText ?? "") : "",
                status: "failed",
                errorMessage: sanitizedError(error)
            ))
            onStatusChange("Failed")
            activeTrigger = nil
            showError("Dictation failed", error, offerRetry: true)
        }

        activeTrigger = nil
    }

    func preloadLocalParakeet() {
        onStatusChange("Loading Parakeet")
        Task {
            do {
                try await preloadLocalParakeetForSettings()
                onStatusChange("Ready")
            } catch {
                onStatusChange("Failed")
                showError("Could not load local Parakeet", error)
            }
        }
    }

    func preloadLocalParakeetForSettings() async throws {
        onStatusChange("Loading Parakeet")
        do {
            try await localParakeet.preload()
            onStatusChange("Ready")
        } catch {
            onStatusChange("Failed")
            throw error
        }
    }

    func unloadLocalParakeet() {
        Task {
            await localParakeet.unload()
            onStatusChange("Ready")
        }
    }

    private func transcribe(
        recording: RecordingFile,
        provider: TranscriptionProvider,
        openAIModel: String,
        audioBytes: Int?
    ) async throws -> String {
        switch provider {
        case .openAI:
            guard let apiKey = keychain.read(account: "openai-api-key"), !apiKey.isEmpty else {
                throw VoiceKeyError.missingAPIKey
            }
            if let audioBytes, audioBytes > RecordingLimits.maxTranscriptionUploadBytes {
                throw VoiceKeyError.audioFileTooLarge(audioBytes)
            }

            return try await transcription.transcribe(
                fileURL: recording.url,
                apiKey: apiKey,
                model: openAIModel,
                prompt: settings.transcriptionPrompt
            )

        case .localParakeet:
            guard recording.durationSeconds <= RecordingLimits.maxLocalParakeetDurationSeconds + 1 else {
                throw VoiceKeyError.localRecordingTooLong(recording.durationSeconds)
            }
            onStatusChange("Loading Parakeet")
            return try await localParakeet.transcribe(fileURL: recording.url)
        }
    }

    private func startLimitTimer() {
        stopLimitTimer()
        limitTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if self.settings.transcriptionProvider == .localParakeet,
                   let status = self.recorder.recordingStatus(maxDurationSeconds: RecordingLimits.maxLocalParakeetDurationSeconds),
                   status.durationSeconds >= RecordingLimits.maxLocalParakeetDurationSeconds {
                    self.stopDictation()
                    return
                }

                if self.settings.transcriptionProvider == .openAI,
                   let status = self.recorder.recordingStatus(),
                   status.estimatedBytes >= RecordingLimits.maxTranscriptionUploadBytes {
                    self.stopDictation()
                }
            }
        }
    }

    private func stopLimitTimer() {
        limitTimer?.invalidate()
        limitTimer = nil
    }

    private func fileSize(_ url: URL) -> Int? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            return nil
        }
        return size.intValue
    }

    private func showError(_ title: String, _ error: Error, offerRetry: Bool = false) {
        let alert = NSAlert()
        alert.messageText = title
        let retryHint = offerRetry && canRetryLastRecording
            ? "\n\nThe latest recording is cached. You can retry it from the VoiceKey menu, or choose Retry now."
            : ""
        alert.informativeText = sanitizedError(error) + retryHint
        alert.alertStyle = .warning
        if offerRetry && canRetryLastRecording {
            alert.addButton(withTitle: "Retry")
            alert.addButton(withTitle: "OK")
            if alert.runModal() == .alertFirstButtonReturn {
                retryLastRecording()
            }
        } else {
            alert.runModal()
        }
    }

    private func sanitizedError(_ error: Error) -> String {
        if let localized = error as? LocalizedError,
           let description = localized.errorDescription,
           !description.isEmpty {
            return description
        }
        return "Dictation failed."
    }
}

enum VoiceKeyError: LocalizedError {
    case missingAPIKey
    case microphoneDenied
    case accessibilityDenied
    case audioFileTooLarge(Int)
    case localRecordingTooLong(Double)
    case recordingDidNotStart
    case noCachedRecording
    case transcriptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "OpenAI API key is missing. Open VoiceKey Settings and save a key to Keychain."
        case .microphoneDenied:
            return "Microphone permission is denied. Enable it in System Settings -> Privacy & Security -> Microphone."
        case .accessibilityDenied:
            return "Accessibility permission is missing. Enable VoiceKey in System Settings -> Privacy & Security -> Accessibility."
        case .audioFileTooLarge(let bytes):
            let mib = Double(bytes) / 1_048_576
            return String(format: "Recording is too large to upload (%.1f MiB). Keep dictations under about 50 minutes, or stop and start a new segment.", mib)
        case .localRecordingTooLong(let seconds):
            return String(format: "Local Parakeet currently supports short test dictations up to %.0f seconds. This recording was %.0f seconds.", RecordingLimits.maxLocalParakeetDurationSeconds, seconds)
        case .recordingDidNotStart:
            return "Recording did not start."
        case .noCachedRecording:
            return "There is no cached recording to retry yet."
        case .transcriptionFailed(let message):
            return message
        }
    }
}
