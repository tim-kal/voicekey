import AppKit
import Darwin
import Foundation

@main
struct VoiceKeyMain {
    @MainActor
    static func main() async {
        if let audioURL = parakeetTestAudioURL() {
            await runParakeetTest(audioURL: audioURL)
            return
        }

        let app = NSApplication.shared
        app.mainMenu = buildMainMenu()
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()

        withExtendedLifetime(delegate) {}
    }

    private static func parakeetTestAudioURL() -> URL? {
        let arguments = CommandLine.arguments
        guard let flagIndex = arguments.firstIndex(of: "--test-parakeet"),
              arguments.indices.contains(flagIndex + 1) else {
            return nil
        }
        return URL(fileURLWithPath: arguments[flagIndex + 1])
    }

    private static func runParakeetTest(audioURL: URL) async {
        do {
            let started = Date()
            let service = LocalParakeetTranscriptionService()
            let text = try await service.transcribe(fileURL: audioURL)
            let elapsed = Date().timeIntervalSince(started)
            print(String(format: "Parakeet transcript (%.2fs):", elapsed))
            print(text)
        } catch {
            fputs("Parakeet test failed: \(error)\n", stderr)
            Darwin.exit(1)
        }
    }

    private static func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "VoiceKey")
        appMenu.addItem(NSMenuItem(title: "Quit VoiceKey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: ""))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        main.addItem(editItem)

        return main
    }
}
