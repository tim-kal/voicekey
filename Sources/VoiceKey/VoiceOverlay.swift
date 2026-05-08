import AppKit

@MainActor
final class VoiceOverlayController: NSObject {
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let waveform = WaveformView()
    private let progress = NSProgressIndicator()
    private let retryButton = NSButton(title: "Retry", target: nil, action: nil)
    private let levelProvider: () -> Double
    private let statusProvider: () -> RecordingStatus?
    private let modelTitleProvider: () -> String
    private let retryHandler: () -> Void
    private var timer: Timer?
    private var hideWorkItem: DispatchWorkItem?

    init(
        levelProvider: @escaping () -> Double,
        statusProvider: @escaping () -> RecordingStatus?,
        modelTitleProvider: @escaping () -> String,
        retryHandler: @escaping () -> Void
    ) {
        self.levelProvider = levelProvider
        self.statusProvider = statusProvider
        self.modelTitleProvider = modelTitleProvider
        self.retryHandler = retryHandler
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 272, height: 56),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        buildContent()
    }

    func update(status: String) {
        switch status {
        case "Recording":
            showRecording()
        case "Transcribing", "Loading Parakeet", "Inserting":
            showProgress(status)
        case "Ready":
            hideSoon()
        case "Failed", "Recording failed":
            showMessage("Failed", detail: "", hideAfter: 1.6)
        case "Input Monitoring Needed":
            showMessage("Input Monitoring", detail: "", hideAfter: 2.2)
        case "Accessibility Needed":
            showMessage("Accessibility", detail: "", hideAfter: 2.2)
        default:
            hideSoon()
        }
    }

    func showFailure(title: String, message: String, canRetry: Bool) {
        hideWorkItem?.cancel()
        stopTimer()
        panel.setContentSize(NSSize(width: canRetry ? 384 : 332, height: 72))
        panel.ignoresMouseEvents = !canRetry
        label.stringValue = title
        detailLabel.stringValue = message
        waveform.isHidden = true
        progress.stopAnimation(nil)
        progress.isHidden = true
        retryButton.isHidden = !canRetry
        positionPanel()
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hide(after: canRetry ? 8.0 : 3.2)
    }

    private func buildContent() {
        let visual = NSVisualEffectView()
        visual.material = .hudWindow
        visual.blendingMode = .behindWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.layer?.cornerRadius = 14
        visual.layer?.masksToBounds = true
        visual.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 9
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.alignment = .left
        detailLabel.font = .systemFont(ofSize: 10, weight: .regular)
        detailLabel.textColor = NSColor.white.withAlphaComponent(0.62)
        detailLabel.alignment = .left
        detailLabel.maximumNumberOfLines = 2
        detailLabel.lineBreakMode = .byTruncatingTail

        waveform.translatesAutoresizingMaskIntoConstraints = false

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.spacing = 1
        textStack.alignment = .leading
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(label)
        textStack.addArrangedSubview(detailLabel)

        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        progress.translatesAutoresizingMaskIntoConstraints = false

        retryButton.target = self
        retryButton.action = #selector(retryClicked)
        retryButton.bezelStyle = .rounded
        retryButton.controlSize = .small
        retryButton.font = .systemFont(ofSize: 11, weight: .semibold)
        retryButton.isHidden = true
        retryButton.translatesAutoresizingMaskIntoConstraints = false

        stack.addArrangedSubview(waveform)
        stack.addArrangedSubview(progress)
        stack.addArrangedSubview(textStack)
        stack.addArrangedSubview(retryButton)

        panel.contentView = visual
        visual.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: visual.leadingAnchor, constant: 13),
            stack.trailingAnchor.constraint(equalTo: visual.trailingAnchor, constant: -13),
            stack.topAnchor.constraint(equalTo: visual.topAnchor, constant: 9),
            stack.bottomAnchor.constraint(equalTo: visual.bottomAnchor, constant: -9),
            waveform.widthAnchor.constraint(equalToConstant: 72),
            waveform.heightAnchor.constraint(equalToConstant: 26),
            progress.widthAnchor.constraint(equalToConstant: 18),
            progress.heightAnchor.constraint(equalToConstant: 18),
            retryButton.widthAnchor.constraint(equalToConstant: 66)
        ])
    }

    private func showRecording() {
        hideWorkItem?.cancel()
        setRecordingLabels()
        panel.setContentSize(NSSize(width: 272, height: 56))
        panel.ignoresMouseEvents = true
        retryButton.isHidden = true
        waveform.isHidden = false
        progress.stopAnimation(nil)
        progress.isHidden = true
        positionPanel()
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        startTimer()
    }

    private func showProgress(_ message: String) {
        hideWorkItem?.cancel()
        stopTimer()
        panel.setContentSize(NSSize(width: 272, height: 56))
        panel.ignoresMouseEvents = true
        retryButton.isHidden = true
        label.stringValue = message
        detailLabel.stringValue = modelTitleProvider()
        waveform.isHidden = true
        progress.isHidden = false
        progress.startAnimation(nil)
        positionPanel()
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    private func showMessage(_ message: String, detail: String, hideAfter delay: TimeInterval) {
        hideWorkItem?.cancel()
        stopTimer()
        panel.setContentSize(NSSize(width: 272, height: 56))
        panel.ignoresMouseEvents = true
        label.stringValue = message
        detailLabel.stringValue = detail
        waveform.isHidden = true
        progress.stopAnimation(nil)
        progress.isHidden = true
        retryButton.isHidden = true
        positionPanel()
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hide(after: delay)
    }

    private func hideSoon() {
        hide(after: 0.25)
    }

    private func hide(after delay: TimeInterval) {
        hideWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.stopTimer()
            self?.progress.stopAnimation(nil)
            self?.panel.ignoresMouseEvents = true
            self?.panel.orderOut(nil)
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    @objc private func retryClicked() {
        hideWorkItem?.cancel()
        panel.ignoresMouseEvents = true
        retryHandler()
    }

    private func positionPanel() {
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        let x = frame.midX - size.width / 2
        let y = frame.maxY - size.height - 18
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(
            timeInterval: 0.05,
            target: self,
            selector: #selector(updateWaveform),
            userInfo: nil,
            repeats: true
        )
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func updateWaveform() {
        waveform.level = levelProvider()
        setRecordingLabels()
    }

    private func setRecordingLabels() {
        guard let status = statusProvider() else {
            label.stringValue = "Listening"
            detailLabel.stringValue = ""
            return
        }

        let duration = formatDuration(status.durationSeconds)
        let size = formatBytes(status.estimatedBytes)
        let model = modelTitleProvider()

        label.stringValue = "Listening \(duration)"
        if status.isNearLimit {
            let remaining = formatDuration(status.remainingSeconds)
            detailLabel.stringValue = "\(model) · \(remaining) left · \(size)"
        } else {
            detailLabel.stringValue = "\(model) · \(size)"
        }
    }
}

private final class WaveformView: NSView {
    var level: Double = 0 {
        didSet {
            phase += 0.22
            needsDisplay = true
        }
    }

    private var phase: Double = 0

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard bounds.width > 0, bounds.height > 0 else { return }

        let bars = 9
        let spacing: CGFloat = 4
        let barWidth = (bounds.width - CGFloat(bars - 1) * spacing) / CGFloat(bars)
        let level = max(0.06, min(1, self.level))

        NSColor.white.withAlphaComponent(0.92).setFill()

        for index in 0..<bars {
            let wave = (sin(phase + Double(index) * 0.72) + 1) / 2
            let mixed = 0.18 + (level * 0.62) + (wave * level * 0.28)
            let height = max(6, bounds.height * CGFloat(min(1, mixed)))
            let x = CGFloat(index) * (barWidth + spacing)
            let y = bounds.midY - height / 2
            let rect = NSRect(x: x, y: y, width: barWidth, height: height)
            NSBezierPath(roundedRect: rect, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
        }
    }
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
