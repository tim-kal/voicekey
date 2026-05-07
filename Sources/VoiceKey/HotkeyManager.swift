import AppKit
import ApplicationServices

final class HotkeyManager {
    private let settings: SettingsStore
    private let onStart: () -> Void
    private let onStop: () -> Void
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var eventMonitors: [Any] = []
    private var activeGesture: Gesture?
    private var lastFnDown = false

    private enum Gesture {
        case optionSpace
        case fnHold
        case fnSpaceLock
    }

    init(settings: SettingsStore, onStart: @escaping () -> Void, onStop: @escaping () -> Void) {
        self.settings = settings
        self.onStart = onStart
        self.onStop = onStop
    }

    @discardableResult
    func install() -> Bool {
        installAppKitMonitors()

        let mask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: HotkeyManager.handleEvent,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )

        guard let eventTap else { return !eventMonitors.isEmpty }
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        if let runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        CGEvent.tapEnable(tap: eventTap, enable: true)
        return true
    }

    private func installAppKitMonitors() {
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp]
        let globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleAppKitEvent(event)
        }
        let localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return event }
            return handleAppKitEvent(event) ? nil : event
        }

        if let globalMonitor {
            eventMonitors.append(globalMonitor)
        }
        if let localMonitor {
            eventMonitors.append(localMonitor)
        }
    }

    private static let handleEvent: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else { return Unmanaged.passUnretained(event) }
        let manager = Unmanaged<HotkeyManager>.fromOpaque(userInfo).takeUnretainedValue()
        return manager.handle(type: type, event: event)
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let flags = event.flags
        let optionDown = flags.contains(.maskAlternate)
        let fnDown = flags.contains(.maskSecondaryFn)
        let mode = settings.shortcutMode

        if mode.allowsFn, type == .keyDown, keyCode == 49, fnDown {
            guard !isRepeat else { return nil }
            if activeGesture == .fnSpaceLock {
                activeGesture = nil
                DispatchQueue.main.async { self.onStop() }
            } else if activeGesture == .fnHold {
                activeGesture = .fnSpaceLock
            } else if activeGesture == nil {
                activeGesture = .fnSpaceLock
                DispatchQueue.main.async { self.onStart() }
            }
            return nil
        }

        if mode.allowsFn, type == .keyUp, keyCode == 49, activeGesture == .fnSpaceLock {
            return nil
        }

        if mode.allowsOptionSpace, type == .keyDown, keyCode == 49, optionDown, activeGesture == nil {
            guard !isRepeat else { return nil }
            activeGesture = .optionSpace
            DispatchQueue.main.async { self.onStart() }
            return nil
        }

        if mode.allowsOptionSpace, type == .keyUp, keyCode == 49, activeGesture == .optionSpace {
            activeGesture = nil
            DispatchQueue.main.async { self.onStop() }
            return nil
        }

        if mode.allowsFn, type == .keyDown, keyCode == 63, activeGesture == nil {
            guard !isRepeat else { return nil }
            activeGesture = .fnHold
            DispatchQueue.main.async { self.onStart() }
            return nil
        }

        if mode.allowsFn, type == .keyUp, keyCode == 63, activeGesture == .fnHold {
            activeGesture = nil
            DispatchQueue.main.async { self.onStop() }
            return nil
        }

        if mode.allowsFn, type == .flagsChanged, fnDown != lastFnDown {
            lastFnDown = fnDown
            if fnDown, activeGesture == nil {
                activeGesture = .fnHold
                DispatchQueue.main.async { self.onStart() }
                return nil
            }
            if !fnDown, activeGesture == .fnHold {
                activeGesture = nil
                DispatchQueue.main.async { self.onStop() }
                return nil
            }
        }

        if !mode.allowsFn {
            lastFnDown = fnDown
        }

        return Unmanaged.passUnretained(event)
    }

    @discardableResult
    private func handleAppKitEvent(_ event: NSEvent) -> Bool {
        let keyCode = CGKeyCode(event.keyCode)
        let flags = event.modifierFlags
        let optionDown = flags.contains(.option)
        let fnDown = flags.contains(.function)
        let mode = settings.shortcutMode

        if mode.allowsFn, event.type == .keyDown, keyCode == 49, fnDown {
            guard !event.isARepeat else { return true }
            if activeGesture == .fnSpaceLock {
                activeGesture = nil
                DispatchQueue.main.async { self.onStop() }
            } else if activeGesture == .fnHold {
                activeGesture = .fnSpaceLock
            } else if activeGesture == nil {
                activeGesture = .fnSpaceLock
                DispatchQueue.main.async { self.onStart() }
            }
            return true
        }

        if mode.allowsFn, event.type == .keyUp, keyCode == 49, activeGesture == .fnSpaceLock {
            return true
        }

        if mode.allowsOptionSpace, event.type == .keyDown, keyCode == 49, optionDown, activeGesture == nil {
            guard !event.isARepeat else { return true }
            activeGesture = .optionSpace
            DispatchQueue.main.async { self.onStart() }
            return true
        }

        if mode.allowsOptionSpace, event.type == .keyUp, keyCode == 49, activeGesture == .optionSpace {
            activeGesture = nil
            DispatchQueue.main.async { self.onStop() }
            return true
        }

        if mode.allowsFn, event.type == .keyDown, keyCode == 63, activeGesture == nil {
            guard !event.isARepeat else { return true }
            activeGesture = .fnHold
            DispatchQueue.main.async { self.onStart() }
            return true
        }

        if mode.allowsFn, event.type == .keyUp, keyCode == 63, activeGesture == .fnHold {
            activeGesture = nil
            DispatchQueue.main.async { self.onStop() }
            return true
        }

        if mode.allowsFn, event.type == .flagsChanged, fnDown != lastFnDown {
            lastFnDown = fnDown
            if fnDown, activeGesture == nil {
                activeGesture = .fnHold
                DispatchQueue.main.async { self.onStart() }
                return true
            }
            if !fnDown, activeGesture == .fnHold {
                activeGesture = nil
                DispatchQueue.main.async { self.onStop() }
                return true
            }
        }

        if !mode.allowsFn {
            lastFnDown = fnDown
        }

        return false
    }
}
