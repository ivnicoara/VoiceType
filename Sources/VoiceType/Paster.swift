import AppKit

/// Types text into the focused app by putting it on the clipboard and sending Cmd+V,
/// then restores whatever was on the clipboard before.
enum Paster {
    static func paste(_ text: String) {
        let pasteboard = NSPasteboard.general
        let previous = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let ourChange = pasteboard.changeCount

        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)

        // Apps read the clipboard when they handle Cmd+V, not when it's posted. Electron apps like
        // Claude take up to ~1.1 s, so restoring sooner made them paste the old clipboard.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            // Skip if the user copied something new in the meantime.
            guard let previous, pasteboard.changeCount == ourChange else { return }
            pasteboard.clearContents()
            pasteboard.setString(previous, forType: .string)
        }
    }
}
