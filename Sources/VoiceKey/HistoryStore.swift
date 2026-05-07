import AppKit
import Foundation

struct HistoryEntry: Codable {
    let id: UUID
    let date: Date
    let appName: String
    let trigger: String
    let model: String?
    let durationSeconds: Double?
    let audioBytes: Int?
    let estimatedCostUSD: Double?
    let transcript: String
    let status: String
    let errorMessage: String?
}

struct UsageSummary {
    let entries: Int
    let successfulEntries: Int
    let durationSeconds: Double
    let audioBytes: Int
    let estimatedCostUSD: Double
}

enum UsagePeriod {
    case today
    case week
    case total
}

struct HistoryStore {
    init() {
        ensureSecureStorage()
    }

    private var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceKey", isDirectory: true)
    }

    private var historyURL: URL {
        ensureSecureStorage()
        return supportDirectory.appendingPathComponent("history.jsonl")
    }

    func append(_ entry: HistoryEntry) {
        ensureSecureStorage()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entry) else { return }

        var line = data
        line.append(0x0A)

        if FileManager.default.fileExists(atPath: historyURL.path) {
            if let handle = try? FileHandle(forWritingTo: historyURL) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
                try? handle.close()
            }
        } else {
            try? line.write(to: historyURL)
        }
        secureHistoryFile()
    }

    func entries(limit: Int = 100) -> [HistoryEntry] {
        ensureSecureStorage()
        guard let content = try? String(contentsOf: historyURL, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        return content
            .split(separator: "\n")
            .suffix(limit)
            .compactMap { line in
                try? decoder.decode(HistoryEntry.self, from: Data(line.utf8))
            }
            .reversed()
    }

    func clear() {
        ensureSecureStorage()
        try? Data().write(to: historyURL, options: .atomic)
        secureHistoryFile()
    }

    func summary(period: UsagePeriod = .total) -> UsageSummary {
        let allEntries = entries(limit: .max)
        let billable = allEntries.filter { entry in
            (entry.status == "inserted" || entry.status == "copied") && isIncluded(entry.date, in: period)
        }
        return UsageSummary(
            entries: allEntries.count,
            successfulEntries: billable.count,
            durationSeconds: billable.compactMap(\.durationSeconds).reduce(0, +),
            audioBytes: billable.compactMap(\.audioBytes).reduce(0, +),
            estimatedCostUSD: billable.compactMap(\.estimatedCostUSD).reduce(0, +)
        )
    }

    private func isIncluded(_ date: Date, in period: UsagePeriod) -> Bool {
        let calendar = Calendar.current
        switch period {
        case .today:
            return calendar.isDateInToday(date)
        case .week:
            guard let interval = calendar.dateInterval(of: .weekOfYear, for: Date()) else { return true }
            return interval.contains(date)
        case .total:
            return true
        }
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
        secureHistoryFile()
    }

    private func secureHistoryFile() {
        let path = supportDirectory.appendingPathComponent("history.jsonl").path
        guard FileManager.default.fileExists(atPath: path) else { return }
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: path
        )
    }
}

enum CostEstimator {
    static func estimatedCostUSD(model: String, durationSeconds: Double) -> Double? {
        guard let dollarsPerMinute = estimatedDollarsPerMinute(model: model) else { return nil }
        return max(0, durationSeconds / 60) * dollarsPerMinute
    }

    static func estimatedDollarsPerMinute(model: String) -> Double? {
        switch model.lowercased() {
        case "gpt-4o-mini-transcribe":
            return 0.003
        case "gpt-4o-transcribe", "whisper-1":
            return 0.006
        default:
            return nil
        }
    }
}

enum FrontmostApp {
    static func currentName() -> String {
        NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown"
    }
}
