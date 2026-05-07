import Foundation

enum ShortcutMode: String, CaseIterable {
    case optionSpace
    case fn
    case both

    var title: String {
        switch self {
        case .optionSpace:
            return "Option + Space"
        case .fn:
            return "Fn key"
        case .both:
            return "Both"
        }
    }

    var allowsOptionSpace: Bool {
        self == .optionSpace || self == .both
    }

    var allowsFn: Bool {
        self == .fn || self == .both
    }
}

enum TranscriptionProvider: String, CaseIterable {
    case openAI
    case localParakeet

    var title: String {
        switch self {
        case .openAI:
            return "OpenAI"
        case .localParakeet:
            return "Local Parakeet v3 (test)"
        }
    }

    var requiresAPIKey: Bool {
        self == .openAI
    }

    func historyModelName(openAIModel: String) -> String {
        switch self {
        case .openAI:
            return openAIModel
        case .localParakeet:
            return "parakeet-tdt-0.6b-v3-local"
        }
    }

    func overlayTitle(openAIModel: String) -> String {
        switch self {
        case .openAI:
            return openAIModel
                .replacingOccurrences(of: "gpt-4o-mini-transcribe", with: "OpenAI mini")
                .replacingOccurrences(of: "gpt-4o-transcribe", with: "OpenAI 4o")
        case .localParakeet:
            return "Parakeet v3"
        }
    }
}

final class SettingsStore {
    private let defaults = UserDefaults.standard

    var transcriptionProvider: TranscriptionProvider {
        get {
            guard let raw = defaults.string(forKey: "transcriptionProvider"),
                  let provider = TranscriptionProvider(rawValue: raw) else {
                return .openAI
            }
            return provider
        }
        set { defaults.set(newValue.rawValue, forKey: "transcriptionProvider") }
    }

    var transcriptionModel: String {
        get { defaults.string(forKey: "transcriptionModel") ?? "gpt-4o-mini-transcribe" }
        set { defaults.set(newValue, forKey: "transcriptionModel") }
    }

    var overlayModelTitle: String {
        transcriptionProvider.overlayTitle(openAIModel: transcriptionModel)
    }

    var transcriptionPrompt: String {
        get {
            defaults.string(forKey: "transcriptionPrompt") ??
                "Transcribe as polished dictation text. Add punctuation, remove filler words, preserve meaning, preserve names, and keep code or technical terms literal."
        }
        set { defaults.set(newValue, forKey: "transcriptionPrompt") }
    }

    var storeTranscriptTextInHistory: Bool {
        get { defaults.bool(forKey: "storeTranscriptTextInHistory") }
        set { defaults.set(newValue, forKey: "storeTranscriptTextInHistory") }
    }

    var shortcutMode: ShortcutMode {
        get {
            guard let raw = defaults.string(forKey: "shortcutMode"),
                  let mode = ShortcutMode(rawValue: raw) else {
                return .both
            }
            return mode
        }
        set { defaults.set(newValue.rawValue, forKey: "shortcutMode") }
    }
}
