import AppKit

enum HotkeyMode: String, CaseIterable, Identifiable {
    case hold
    case toggle

    static let defaultsKey = "hotkeyMode"
    static var current: HotkeyMode {
        HotkeyMode(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .hold
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .hold: return "Hold to talk, release to stop"
        case .toggle: return "Press to start, press again to stop"
        }
    }
}

private let tapCallback: CGEventTapCallBack = { _, type, event, refcon in
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
    return monitor.handle(type: type, event: event)
}

/// Watches the user's shortcut system-wide with a CGEvent tap. A tap (unlike an NSEvent monitor)
/// can swallow the key, so a shortcut like F5 or § doesn't also type into the focused app.
/// Creating the tap needs the Accessibility permission; `restart()` retries once it's granted.
final class HotkeyMonitor {
    var onStart: (() -> Void)?
    var onStop: (() -> Void)?
    /// The shortcut was a lone modifier that turned out to be part of a combo like ⌥K.
    var onCancel: (() -> Void)?

    /// Set while the Settings recorder is listening, so pressing the current shortcut there doesn't dictate.
    static var isRecording = false

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isDown = false
    private var isActive = false
    private var startedThisPress = false
    private var comboCancelled = false

    func start() {
        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: tapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }

        self.tap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func restart() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        tap = nil
        runLoopSource = nil
        isDown = false
        isActive = false
        start()
    }

    /// Returns nil to swallow the event, or the event to let it through.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        // macOS turns a tap off if it's slow or the user does something sensitive; turn it back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        if HotkeyMonitor.isRecording { return pass }

        let shortcut = Shortcut.current
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))

        if shortcut.isModifierOnly {
            if type == .keyDown && isDown && !comboCancelled {
                cancelCombo()
                return pass
            }
            guard type == .flagsChanged, keyCode == shortcut.keyCode, let flag = shortcut.modifierFlag else { return pass }
            let pressed = event.flags.contains(flag)
            if pressed && !isDown {
                isDown = true
                comboCancelled = false
                keyPressed()
            } else if !pressed && isDown {
                isDown = false
                if !comboCancelled { keyReleased() }
            }
            // Modifier changes always pass through, or other apps would think the key is stuck.
            return pass
        }

        guard type == .keyDown || type == .keyUp, keyCode == shortcut.keyCode else { return pass }
        if type == .keyDown {
            if isDown { return nil } // key repeat while held
            guard event.flags.rawValue & Shortcut.modifierMask == shortcut.modifiers else { return pass }
            isDown = true
            keyPressed()
            return nil
        }
        guard isDown else { return pass }
        isDown = false
        keyReleased()
        return nil
    }

    private func keyPressed() {
        switch HotkeyMode.current {
        case .hold:
            fire(start: true)
        case .toggle:
            fire(start: !isActive)
        }
    }

    private func keyReleased() {
        if HotkeyMode.current == .hold { fire(start: false) }
    }

    private func cancelCombo() {
        comboCancelled = true
        guard startedThisPress else { return }
        isActive = false
        startedThisPress = false
        DispatchQueue.main.async { self.onCancel?() }
    }

    private func fire(start: Bool) {
        isActive = start
        startedThisPress = start
        DispatchQueue.main.async { start ? self.onStart?() : self.onStop?() }
    }
}
