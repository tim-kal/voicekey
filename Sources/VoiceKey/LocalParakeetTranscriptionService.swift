import Foundation
@preconcurrency import AudioCommon
@preconcurrency import ParakeetASR

actor LocalParakeetTranscriptionService {
    nonisolated static let modelID = "aufklarer/Parakeet-TDT-v3-CoreML-INT8"

    private var model: ParakeetASRModel?

    func transcribe(fileURL: URL) async throws -> String {
        let model = try await loadedModel()
        let samples = try AudioFileLoader.load(url: fileURL, targetSampleRate: model.config.sampleRate)
        let text = try model.transcribeAudio(samples, sampleRate: model.config.sampleRate)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else {
            throw VoiceKeyError.transcriptionFailed("Local Parakeet returned an empty transcript.")
        }
        return text
    }

    func preload() async throws {
        _ = try await loadedModel()
    }

    func unload() {
        model = nil
    }

    private func loadedModel() async throws -> ParakeetASRModel {
        if let model {
            return model
        }

        let loaded = try await ParakeetASRModel.fromPretrained(modelId: Self.modelID)
        model = loaded
        return loaded
    }
}

struct LocalParakeetModelInfo {
    let modelID: String
    let installedBytes: Int
    let cacheDirectories: [URL]

    var isInstalled: Bool {
        installedBytes > 0
    }

    var formattedSize: String {
        Self.formatBytes(installedBytes)
    }

    var statusText: String {
        if isInstalled {
            return "Installed · \(formattedSize)"
        }
        return "Not downloaded"
    }

    static func current() -> LocalParakeetModelInfo {
        let directories = cacheDirectories()
        let installedBytes = directories.reduce(0) { total, url in
            total + directorySize(url)
        }
        return LocalParakeetModelInfo(
            modelID: LocalParakeetTranscriptionService.modelID,
            installedBytes: installedBytes,
            cacheDirectories: directories
        )
    }

    private static func cacheDirectories() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home
                .appendingPathComponent(".cache/huggingface/hub/models--aufklarer--Parakeet-TDT-v3-CoreML-INT8", isDirectory: true),
            home
                .appendingPathComponent("Library/Caches/qwen3-speech/models/aufklarer/Parakeet-TDT-v3-CoreML-INT8", isDirectory: true)
        ]
    }

    private static func directorySize(_ url: URL) -> Int {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        var total = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            total += values.fileSize ?? 0
        }
        return total
    }

    private static func formatBytes(_ bytes: Int) -> String {
        let gib = Double(bytes) / 1_073_741_824
        if gib >= 1 {
            return String(format: "%.2f GiB", gib)
        }
        let mib = Double(bytes) / 1_048_576
        return String(format: "%.0f MiB", mib)
    }
}
