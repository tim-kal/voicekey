import Foundation

struct CachedRecording {
    let url: URL
    let durationSeconds: Double
    let createdAt: Date

    var recordingFile: RecordingFile {
        RecordingFile(url: url, durationSeconds: durationSeconds)
    }
}

struct LastRecordingStore {
    private struct Metadata: Codable {
        let durationSeconds: Double
        let createdAt: Date
    }

    private var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceKey", isDirectory: true)
    }

    private var audioURL: URL {
        supportDirectory.appendingPathComponent("last-recording.m4a")
    }

    private var metadataURL: URL {
        supportDirectory.appendingPathComponent("last-recording.json")
    }

    var cachedRecording: CachedRecording? {
        ensureSecureStorage()
        guard FileManager.default.fileExists(atPath: audioURL.path),
              let data = try? Data(contentsOf: metadataURL),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data) else {
            return nil
        }

        return CachedRecording(
            url: audioURL,
            durationSeconds: metadata.durationSeconds,
            createdAt: metadata.createdAt
        )
    }

    func save(_ recording: RecordingFile) throws -> CachedRecording {
        ensureSecureStorage()

        let tempAudioURL = supportDirectory.appendingPathComponent("last-recording-\(UUID().uuidString).m4a")
        try FileManager.default.copyItem(at: recording.url, to: tempAudioURL)
        try replaceItem(at: audioURL, with: tempAudioURL)

        let metadata = Metadata(durationSeconds: recording.durationSeconds, createdAt: Date())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let metadataData = try encoder.encode(metadata)
        try metadataData.write(to: metadataURL, options: .atomic)

        secureCachedFiles()
        return CachedRecording(
            url: audioURL,
            durationSeconds: recording.durationSeconds,
            createdAt: metadata.createdAt
        )
    }

    func clear() {
        try? FileManager.default.removeItem(at: audioURL)
        try? FileManager.default.removeItem(at: metadataURL)
    }

    private func replaceItem(at destination: URL, with source: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: source, to: destination)
    }

    private func ensureSecureStorage() {
        try? FileManager.default.createDirectory(
            at: supportDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: supportDirectory.path
        )
        secureCachedFiles()
    }

    private func secureCachedFiles() {
        for url in [audioURL, metadataURL] where FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
        }
    }
}
