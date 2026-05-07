import AppKit
import ApplicationServices

enum InsertOutcome {
    case inserted
    case copiedFallback(String)
}

struct TextInserter {
    func insert(_ text: String, pressEnter: Bool) async throws -> InsertOutcome {
        let pasteboard = NSPasteboard.general
        let previousPasteboard = PasteboardSnapshot.capture(from: pasteboard)
        let before = FocusedTextSnapshot.capture()

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let trusted = AXIsProcessTrusted()
        guard trusted else {
            return .copiedFallback("Accessibility permission is missing; copied transcript to clipboard.")
        }

        sendCommandV()
        if pressEnter {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                sendKey(keyCode: 36)
            }
        }

        try? await Task.sleep(nanoseconds: pressEnter ? 260_000_000 : 180_000_000)

        if FocusedTextSnapshot.didInsert(text, comparedTo: before) {
            previousPasteboard.restore(to: pasteboard)
            return .inserted
        }

        return .copiedFallback("Could not confirm insertion; copied transcript to clipboard.")
    }

    private func sendCommandV() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let keyCode: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}

private struct PasteboardSnapshot {
    private let items: [[NSPasteboard.PasteboardType: Data]]

    static func capture(from pasteboard: NSPasteboard) -> PasteboardSnapshot {
        let items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.reduce(into: [NSPasteboard.PasteboardType: Data]()) { result, type in
                result[type] = item.data(forType: type)
            }
        }
        return PasteboardSnapshot(items: items)
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let pasteboardItems = items.map { values in
            let item = NSPasteboardItem()
            for (type, data) in values {
                item.setData(data, forType: type)
            }
            return item
        }
        if !pasteboardItems.isEmpty {
            pasteboard.writeObjects(pasteboardItems)
        }
    }
}

private struct FocusedTextSnapshot {
    let value: String?
    let selectedText: String?

    static func capture() -> FocusedTextSnapshot? {
        var focused: CFTypeRef?
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused else {
            return nil
        }

        let element = focused as! AXUIElement
        return FocusedTextSnapshot(
            value: stringAttribute(kAXValueAttribute, element: element),
            selectedText: stringAttribute(kAXSelectedTextAttribute, element: element)
        )
    }

    static func didInsert(_ text: String, comparedTo before: FocusedTextSnapshot?) -> Bool {
        guard let after = capture() else { return false }
        if let beforeValue = before?.value, let afterValue = after.value {
            return afterValue != beforeValue && afterValue.contains(text)
        }
        if before?.value == nil, let afterValue = after.value {
            return afterValue.contains(text)
        }
        if let selected = after.selectedText {
            return selected.contains(text)
        }
        return false
    }

    private static func stringAttribute(_ name: String, element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }
}

private func sendKey(keyCode: CGKeyCode) {
    guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
    CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)?.post(tap: .cghidEventTap)
    CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)?.post(tap: .cghidEventTap)
}

enum TextCommandParser {
    static func parse(_ raw: String) -> (text: String, pressEnter: Bool) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let command = "press enter"
        guard lower.hasSuffix(command) else {
            return (trimmed, false)
        }

        let endIndex = trimmed.index(trimmed.endIndex, offsetBy: -command.count)
        var text = String(trimmed[..<endIndex])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while text.last == "." || text.last == "," || text.last == ";" || text.last == ":" {
            text.removeLast()
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (text, true)
    }
}
