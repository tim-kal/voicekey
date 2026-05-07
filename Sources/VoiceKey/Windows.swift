import AppKit

@MainActor
final class SettingsWindowController: NSWindowController {
    private let settings: SettingsStore
    private let keychain: KeychainStore
    private let downloadParakeet: () async throws -> Void
    private let unloadParakeet: () -> Void
    private let keyField = NSSecureTextField()
    private let providerPopup = NSPopUpButton()
    private let modelField = NSTextField()
    private let promptField = NSTextField()
    private let shortcutPopup = NSPopUpButton()
    private let storeTranscriptsCheckbox = NSButton(checkboxWithTitle: "Store transcript text in local history", target: nil, action: nil)
    private let parakeetStatusLabel = NSTextField(labelWithString: "")
    private let parakeetModelLabel = NSTextField(labelWithString: "")
    private let downloadParakeetButton = NSButton(title: "Download / Update Parakeet", target: nil, action: nil)
    private let unloadParakeetButton = NSButton(title: "Unload", target: nil, action: nil)
    private let revealParakeetButton = NSButton(title: "Reveal Cache", target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")

    init(
        settings: SettingsStore,
        keychain: KeychainStore,
        downloadParakeet: @escaping () async throws -> Void,
        unloadParakeet: @escaping () -> Void
    ) {
        self.settings = settings
        self.keychain = keychain
        self.downloadParakeet = downloadParakeet
        self.unloadParakeet = unloadParakeet

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 600),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "VoiceKey Settings"
        window.center()
        super.init(window: window)
        buildUI()
    }

    required init?(coder: NSCoder) {
        nil
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20)
        ])

        keyField.placeholderString = keychain.read(account: "openai-api-key") == nil ? "OpenAI API key" : "Stored in Keychain; enter a new key to replace"
        modelField.stringValue = settings.transcriptionModel
        promptField.stringValue = settings.transcriptionPrompt
        promptField.lineBreakMode = .byWordWrapping
        storeTranscriptsCheckbox.state = settings.storeTranscriptTextInHistory ? .on : .off
        configureParakeetSection()
        configureProviderPopup()
        configureShortcutPopup()

        stack.addArrangedSubview(label("Transcription provider"))
        stack.addArrangedSubview(providerPopup)
        stack.addArrangedSubview(label("OpenAI API key"))
        let keyRow = NSStackView()
        keyRow.orientation = .horizontal
        keyRow.spacing = 8
        keyRow.alignment = .centerY
        keyRow.addArrangedSubview(keyField)
        keyRow.addArrangedSubview(NSButton(title: "Paste", target: self, action: #selector(pasteKeyFromClipboard)))
        stack.addArrangedSubview(keyRow)
        stack.addArrangedSubview(label("Dictation shortcut"))
        stack.addArrangedSubview(shortcutPopup)
        stack.addArrangedSubview(label("Transcription model"))
        stack.addArrangedSubview(modelField)
        stack.addArrangedSubview(label("Prompt"))
        stack.addArrangedSubview(promptField)
        stack.addArrangedSubview(storeTranscriptsCheckbox)
        stack.addArrangedSubview(label("Local Parakeet model"))
        stack.addArrangedSubview(parakeetModelLabel)
        stack.addArrangedSubview(parakeetStatusLabel)
        let parakeetButtons = NSStackView()
        parakeetButtons.orientation = .horizontal
        parakeetButtons.spacing = 8
        parakeetButtons.alignment = .centerY
        parakeetButtons.addArrangedSubview(downloadParakeetButton)
        parakeetButtons.addArrangedSubview(unloadParakeetButton)
        parakeetButtons.addArrangedSubview(revealParakeetButton)
        stack.addArrangedSubview(parakeetButtons)
        stack.addArrangedSubview(statusLabel)

        keyField.widthAnchor.constraint(equalToConstant: 438).isActive = true
        providerPopup.widthAnchor.constraint(equalToConstant: 220).isActive = true
        shortcutPopup.widthAnchor.constraint(equalToConstant: 220).isActive = true
        modelField.widthAnchor.constraint(equalToConstant: 520).isActive = true
        promptField.widthAnchor.constraint(equalToConstant: 520).isActive = true
        parakeetModelLabel.widthAnchor.constraint(equalToConstant: 520).isActive = true
        parakeetStatusLabel.widthAnchor.constraint(equalToConstant: 520).isActive = true

        let buttons = NSStackView()
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.alignment = .centerY

        let save = NSButton(title: "Save", target: self, action: #selector(saveSettings))
        let inputMonitoring = NSButton(title: "Input Monitoring", target: self, action: #selector(openInputMonitoringSettings))
        let close = NSButton(title: "Close", target: self, action: #selector(closeWindow))
        buttons.addArrangedSubview(save)
        buttons.addArrangedSubview(inputMonitoring)
        buttons.addArrangedSubview(close)
        stack.addArrangedSubview(buttons)
    }

    private func configureParakeetSection() {
        parakeetModelLabel.stringValue = LocalParakeetModelInfo.current().modelID
        parakeetModelLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        parakeetModelLabel.textColor = .secondaryLabelColor
        parakeetStatusLabel.textColor = .secondaryLabelColor
        refreshParakeetStatus()

        downloadParakeetButton.target = self
        downloadParakeetButton.action = #selector(downloadOrUpdateParakeet)
        unloadParakeetButton.target = self
        unloadParakeetButton.action = #selector(unloadParakeetModel)
        revealParakeetButton.target = self
        revealParakeetButton.action = #selector(revealParakeetCache)
    }

    private func configureShortcutPopup() {
        shortcutPopup.removeAllItems()
        for mode in ShortcutMode.allCases {
            shortcutPopup.addItem(withTitle: mode.title)
            shortcutPopup.lastItem?.representedObject = mode.rawValue
        }
        let index = ShortcutMode.allCases.firstIndex(of: settings.shortcutMode) ?? 0
        shortcutPopup.selectItem(at: index)
    }

    private func configureProviderPopup() {
        providerPopup.removeAllItems()
        for provider in TranscriptionProvider.allCases {
            providerPopup.addItem(withTitle: provider.title)
            providerPopup.lastItem?.representedObject = provider.rawValue
        }
        let index = TranscriptionProvider.allCases.firstIndex(of: settings.transcriptionProvider) ?? 0
        providerPopup.selectItem(at: index)
    }

    private func label(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .boldSystemFont(ofSize: 12)
        return label
    }

    @objc private func saveSettings() {
        do {
            let key = keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                try keychain.save(key, account: "openai-api-key")
                keyField.stringValue = ""
                keyField.placeholderString = "Stored in Keychain; enter a new key to replace"
            }
            if let raw = shortcutPopup.selectedItem?.representedObject as? String,
               let mode = ShortcutMode(rawValue: raw) {
                settings.shortcutMode = mode
            }
            if let raw = providerPopup.selectedItem?.representedObject as? String,
               let provider = TranscriptionProvider(rawValue: raw) {
                settings.transcriptionProvider = provider
            }
            settings.transcriptionModel = modelField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            settings.transcriptionPrompt = promptField.stringValue
            settings.storeTranscriptTextInHistory = storeTranscriptsCheckbox.state == .on
            statusLabel.stringValue = "Saved."
        } catch {
            statusLabel.stringValue = String(describing: error)
        }
    }

    @objc private func pasteKeyFromClipboard() {
        guard let clipboard = NSPasteboard.general.string(forType: .string) else {
            statusLabel.stringValue = "Clipboard does not contain text."
            return
        }
        keyField.stringValue = clipboard.trimmingCharacters(in: .whitespacesAndNewlines)
        window?.makeFirstResponder(keyField)
        statusLabel.stringValue = "Pasted from clipboard."
    }

    @objc private func downloadOrUpdateParakeet() {
        downloadParakeetButton.isEnabled = false
        parakeetStatusLabel.stringValue = "Downloading/loading Parakeet v3..."
        statusLabel.stringValue = "Downloading Parakeet. First run can take a while."

        Task { @MainActor in
            do {
                try await downloadParakeet()
                refreshParakeetStatus()
                statusLabel.stringValue = "Parakeet is ready."
            } catch {
                refreshParakeetStatus()
                statusLabel.stringValue = String(describing: error)
            }
            downloadParakeetButton.isEnabled = true
        }
    }

    @objc private func unloadParakeetModel() {
        unloadParakeet()
        statusLabel.stringValue = "Parakeet unloaded from memory."
    }

    @objc private func revealParakeetCache() {
        let info = LocalParakeetModelInfo.current()
        guard let directory = info.cacheDirectories.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            statusLabel.stringValue = "Parakeet cache is not downloaded yet."
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([directory])
    }

    private func refreshParakeetStatus() {
        let info = LocalParakeetModelInfo.current()
        parakeetStatusLabel.stringValue = "\(info.statusText) · approx. 29s local dictation limit"
    }

    @objc private func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func closeWindow() {
        close()
    }
}

@MainActor
final class HistoryWindowController: NSWindowController {
    private let history: HistoryStore
    private let textView = NSTextView()

    init(history: HistoryStore) {
        self.history = history
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "VoiceKey History"
        window.center()
        super.init(window: window)
        buildUI()
    }

    required init?(coder: NSCoder) {
        nil
    }

    func refresh() {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .medium
        let summary = history.summary()

        let header = [
            "VoiceKey usage",
            "Successful dictations: \(summary.successfulEntries) / \(summary.entries)",
            "Audio transcribed: \(formatDuration(summary.durationSeconds))",
            "Estimated OpenAI cost: \(formatCurrency(summary.estimatedCostUSD))",
            "Pricing estimate: gpt-4o-mini-transcribe $0.003/min, gpt-4o-transcribe $0.006/min"
        ].joined(separator: "\n")

        let rows = history.entries().map { entry in
            let metadata = [
                entry.model,
                entry.durationSeconds.map { formatDuration($0) },
                entry.audioBytes.map { formatBytes($0) },
                entry.estimatedCostUSD.map { formatCurrency($0) }
            ]
                .compactMap { $0 }
                .joined(separator: " | ")

            var parts = [
                "\(formatter.string(from: entry.date)) - \(entry.appName) - \(entry.status)" + (metadata.isEmpty ? "" : " - \(metadata)"),
                entry.transcript.isEmpty ? "[Transcript text not stored]" : entry.transcript
            ]
            if let error = entry.errorMessage, !error.isEmpty {
                parts.append("Error: \(error)")
            }
            return parts.joined(separator: "\n")
        }.joined(separator: "\n\n---\n\n")

        textView.string = rows.isEmpty ? header : "\(header)\n\n===\n\n\(rows)"
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }
        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.documentView = textView
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        content.addSubview(scroll)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: content.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
    }
}

private func formatCurrency(_ value: Double) -> String {
    if value < 0.01 {
        return String(format: "$%.4f", value)
    }
    return String(format: "$%.2f", value)
}

private func formatDuration(_ seconds: Double) -> String {
    let total = max(0, Int(seconds.rounded()))
    let minutes = total / 60
    let remainingSeconds = total % 60
    if minutes == 0 {
        return "\(remainingSeconds)s"
    }
    return "\(minutes)m \(remainingSeconds)s"
}

private func formatBytes(_ bytes: Int) -> String {
    let mb = Double(bytes) / 1_048_576
    if mb >= 1 {
        return String(format: "%.1f MiB", mb)
    }
    let kb = Double(bytes) / 1_024
    return String(format: "%.0f KiB", kb)
}
