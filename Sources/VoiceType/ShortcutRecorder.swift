import SwiftUI

/// "Click Change, press a key": records the next key or key combination as the dictation shortcut.
/// A lone modifier (fn, right ⌥, …) counts once it's released without another key being pressed.
struct ShortcutRecorder: View {
    @AppStorage(Shortcut.defaultsKey) private var shortcutData = Data()
    @State private var recording = false
    @State private var monitor: Any?
    @State private var pendingModifier: UInt16?

    private var shortcut: Shortcut { Shortcut.decode(shortcutData) ?? .current }

    var body: some View {
        HStack(spacing: 10) {
            Text(recording ? "Press a key…" : shortcut.displayName)
                .font(.system(size: 13, design: .monospaced))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .frame(minWidth: 120)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(recording ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(recording ? Color.accentColor : .clear)
                )
            Button(recording ? "Cancel" : "Change") {
                recording ? stopRecording() : startRecording()
            }
        }
        .onDisappear { stopRecording() }
        // The recorder only hears keys while this window is key. Left listening after switching apps,
        // it kept the hotkey off and the shortcut typed into other apps instead of dictating.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if recording { stopRecording() }
        }
    }

    private func startRecording() {
        recording = true
        pendingModifier = nil
        HotkeyMonitor.isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            handle(event)
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        pendingModifier = nil
        HotkeyMonitor.isRecording = false
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .keyDown:
            let held = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && held.isEmpty { // Esc alone cancels
                stopRecording()
                return
            }
            save(Shortcut.fromKeyDown(event))
        case .flagsChanged:
            guard let candidate = Shortcut.modifierOnly(keyCode: event.keyCode),
                  let flag = candidate.modifierFlag else { return }
            let isDown = event.cgEvent?.flags.contains(flag) ?? false
            if isDown {
                pendingModifier = event.keyCode
            } else if pendingModifier == event.keyCode {
                save(candidate)
            }
        default:
            break
        }
    }

    private func save(_ newShortcut: Shortcut) {
        newShortcut.save()
        shortcutData = UserDefaults.standard.data(forKey: Shortcut.defaultsKey) ?? Data()
        stopRecording()
    }
}
