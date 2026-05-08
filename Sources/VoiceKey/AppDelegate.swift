import AppKit
import ApplicationServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu!
    private var todayUsageItem: NSMenuItem!
    private var weekUsageItem: NSMenuItem!
    private var totalUsageItem: NSMenuItem!
    private var retryLastRecordingItem: NSMenuItem!
    private var clearLastRecordingItem: NSMenuItem!
    private var coordinator: DictationCoordinator!
    private var hotkeyManager: HotkeyManager!
    private var overlay: VoiceOverlayController!
    private var settingsWindow: SettingsWindowController?
    private var historyWindow: HistoryWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = SettingsStore()
        let keychain = KeychainStore(service: "local.voicekey.app")
        keychain.harden(account: "openai-api-key")
        let history = HistoryStore()

        coordinator = DictationCoordinator(
            settings: settings,
            keychain: keychain,
            recorder: AudioRecorder(),
            transcription: OpenAITranscriptionService(),
            localParakeet: LocalParakeetTranscriptionService(),
            inserter: TextInserter(),
            history: history,
            lastRecordingStore: LastRecordingStore(),
            onStatusChange: { [weak self] status in
                self?.setStatus(status)
                self?.overlay?.update(status: status)
            },
            onFailure: { [weak self] failure in
                self?.setStatus("Failed")
                self?.overlay?.showFailure(
                    title: failure.title,
                    message: failure.message,
                    canRetry: failure.canRetry
                )
            }
        )
        overlay = VoiceOverlayController { [weak self] in
            self?.coordinator.normalizedLevel ?? 0
        } statusProvider: { [weak self] in
            self?.coordinator.recordingStatus
        } modelTitleProvider: { [weak self] in
            self?.coordinator.settings.overlayModelTitle ?? ""
        } retryHandler: { [weak self] in
            self?.coordinator.retryLastRecording()
        }

        configureStatusItem()

        hotkeyManager = HotkeyManager(
            settings: settings,
            onStart: { [weak self] in self?.coordinator.startDictation(trigger: "hotkey") },
            onStop: { [weak self] in self?.coordinator.stopDictation() }
        )
        let hotkeyInstalled = hotkeyManager.install()
        if !hotkeyInstalled {
            setStatus("Input Monitoring Needed")
        } else if !AXIsProcessTrusted() {
            setStatus("Accessibility Needed")
        } else {
            setStatus("Ready")
        }
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "VK"
        statusMenu = buildMenu()
        statusMenu.delegate = self
        statusItem.menu = statusMenu
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "VoiceKey", action: nil, keyEquivalent: ""))
        todayUsageItem = disabledMenuItem("Today: calculating...")
        weekUsageItem = disabledMenuItem("This week: calculating...")
        totalUsageItem = disabledMenuItem("Total: calculating...")
        menu.addItem(todayUsageItem)
        menu.addItem(weekUsageItem)
        menu.addItem(totalUsageItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Start Dictation", action: #selector(startDictation), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Stop Dictation", action: #selector(stopDictation), keyEquivalent: ""))
        retryLastRecordingItem = NSMenuItem(title: "Retry Last Recording", action: #selector(retryLastRecording), keyEquivalent: "r")
        retryLastRecordingItem.isEnabled = false
        menu.addItem(retryLastRecordingItem)
        clearLastRecordingItem = NSMenuItem(title: "Clear Last Recording", action: #selector(clearLastRecording), keyEquivalent: "")
        clearLastRecordingItem.isEnabled = false
        menu.addItem(clearLastRecordingItem)
        menu.addItem(NSMenuItem(title: "Preload Local Parakeet", action: #selector(preloadLocalParakeet), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Unload Local Parakeet", action: #selector(unloadLocalParakeet), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "History...", action: #selector(openHistory), keyEquivalent: "h"))
        menu.addItem(NSMenuItem(title: "Clear History...", action: #selector(clearHistory), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Open Accessibility Settings", action: #selector(openAccessibilitySettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Open Input Monitoring Settings", action: #selector(openInputMonitoringSettings), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        for item in menu.items where item.action != nil {
            item.target = self
        }
        return menu
    }

    private func disabledMenuItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func setStatus(_ status: String) {
        let short: String
        switch status {
        case "Recording":
            short = "REC"
        case "Transcribing":
            short = "..."
        case "Loading Parakeet":
            short = "ML"
        case "Ready":
            short = "VK"
        default:
            short = "VK!"
        }
        statusItem.button?.title = short
        statusItem.button?.toolTip = "VoiceKey: \(status)"
    }

    @objc private func startDictation() {
        coordinator.startDictation(trigger: "menu")
    }

    @objc private func stopDictation() {
        coordinator.stopDictation()
    }

    @objc private func retryLastRecording() {
        coordinator.retryLastRecording()
    }

    @objc private func clearLastRecording() {
        coordinator.lastRecordingStore.clear()
        retryLastRecordingItem.isEnabled = false
        clearLastRecordingItem.isEnabled = false
        setStatus("Ready")
    }

    @objc private func preloadLocalParakeet() {
        coordinator.preloadLocalParakeet()
    }

    @objc private func unloadLocalParakeet() {
        coordinator.unloadLocalParakeet()
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(
                settings: coordinator.settings,
                keychain: coordinator.keychain,
                downloadParakeet: { [weak self] in
                    try await self?.coordinator.preloadLocalParakeetForSettings()
                },
                unloadParakeet: { [weak self] in
                    self?.coordinator.unloadLocalParakeet()
                }
            )
        }
        settingsWindow?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openHistory() {
        if historyWindow == nil {
            historyWindow = HistoryWindowController(history: coordinator.history)
        }
        historyWindow?.refresh()
        historyWindow?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear VoiceKey history?"
        alert.informativeText = "This deletes local dictation history and usage summaries. It does not affect your OpenAI API key."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Clear History")
        alert.addButton(withTitle: "Cancel")

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        coordinator.history.clear()
        historyWindow?.refresh()
        updateUsageMenu()
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @objc private func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        updateUsageMenu()
    }

    private func updateUsageMenu() {
        todayUsageItem.title = usageTitle("Today", coordinator.history.summary(period: .today))
        weekUsageItem.title = usageTitle("This week", coordinator.history.summary(period: .week))
        totalUsageItem.title = usageTitle("Total", coordinator.history.summary(period: .total))
        retryLastRecordingItem.isEnabled = coordinator.canRetryLastRecording
        clearLastRecordingItem.isEnabled = coordinator.canRetryLastRecording
    }

    private func usageTitle(_ label: String, _ summary: UsageSummary) -> String {
        "\(label): \(formatCurrency(summary.estimatedCostUSD)) · \(formatDuration(summary.durationSeconds)) · \(formatBytes(summary.audioBytes))"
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
}
