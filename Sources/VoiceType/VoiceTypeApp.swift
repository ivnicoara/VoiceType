import SwiftUI

@main
struct VoiceTypeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller = DictationController()
    @ObservedObject private var permissions = PermissionMonitor.shared
    @AppStorage(Shortcut.defaultsKey) private var shortcutData = Data()
    @AppStorage(HotkeyMode.defaultsKey) private var hotkeyMode = HotkeyMode.hold.rawValue

    var body: some Scene {
        MenuBarExtra {
            Text(controller.status.label)
            if let hint = controller.status.hint {
                Text(hint)
            }
            if !permissions.accessibilityGranted {
                Button("⚠️ Accessibility is off: click to fix") {
                    PermissionMonitor.shared.openAccessibilitySettings()
                }
            }
            Divider()
            Text(hotkeyHint)
            Button("Open Dashboard") { DashboardWindow.show() }
                .keyboardShortcut("d")
            Button("Settings…") { DashboardWindow.show(page: .settings) }
                .keyboardShortcut(",")
            Divider()
            Button("Quit VoiceType") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            menuBarIcon
        }
    }

    private var menuBarIcon: Image {
        if !permissions.accessibilityGranted { return Image(systemName: "exclamationmark.triangle") }
        if controller.status == .recording { return Image(nsImage: Self.recordingIcon) }
        return Image(systemName: controller.status.symbol)
    }

    /// Red mic shown while listening. Menu bar icons are drawn monochrome unless the image opts out of template mode.
    private static let recordingIcon: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.systemRed]))
        let image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "Recording")?
            .withSymbolConfiguration(config) ?? NSImage()
        image.isTemplate = false
        return image
    }()

    private var hotkeyHint: String {
        let key = (Shortcut.decode(shortcutData) ?? .current).displayName
        return hotkeyMode == HotkeyMode.toggle.rawValue
            ? "Press \(key) to start and stop dictation"
            : "Hold \(key) to dictate"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditShortcuts()
        DashboardWindow.show()
    }

    /// A menu-bar-only app has no Edit menu, so ⌘C/⌘V/⌘X/⌘A/⌘Z do nothing in text fields
    /// (like the API key field) unless we route them ourselves.
    private func installEditShortcuts() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  let key = event.charactersIgnoringModifiers?.lowercased() else { return event }
            let action: Selector?
            switch key {
            case "c": action = #selector(NSText.copy(_:))
            case "v": action = #selector(NSText.paste(_:))
            case "x": action = #selector(NSText.cut(_:))
            case "a": action = #selector(NSText.selectAll(_:))
            case "z": action = Selector(("undo:"))
            default: action = nil
            }
            guard let action, NSApp.sendAction(action, to: nil, from: nil) else { return event }
            return nil
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DashboardWindow.show()
        return true
    }
}

/// The main window. The app lives only in the menu bar (LSUIElement), so it never shows a Dock icon.
@MainActor
enum DashboardWindow {
    private static var window: NSWindow?

    static func show(page: DashboardPage = .dashboard) {
        DashboardNavigation.shared.page = page
        if window == nil {
            let newWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            newWindow.contentViewController = NSHostingController(rootView: DashboardView())
            newWindow.setContentSize(NSSize(width: 1100, height: 760))
            newWindow.title = "VoiceType"
            newWindow.titlebarAppearsTransparent = true
            newWindow.titleVisibility = .hidden
            newWindow.isReleasedWhenClosed = false
            newWindow.center()
            window = newWindow
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @State private var apiKey = Keychain.read() ?? ""
    @State private var saved = false
    @AppStorage(Shortcut.defaultsKey) private var shortcutData = Data()
    @AppStorage(HotkeyMode.defaultsKey) private var hotkeyMode = HotkeyMode.hold.rawValue
    @AppStorage(SoundStyle.defaultsKey) private var soundStyle = SoundStyle.chime.rawValue

    private var shortcut: Shortcut { Shortcut.decode(shortcutData) ?? .current }

    var body: some View {
        Form {
            Section("Dictation shortcut") {
                LabeledContent("Shortcut") { ShortcutRecorder() }
                Picker("Mode", selection: $hotkeyMode) {
                    ForEach(HotkeyMode.allCases) { Text($0.name).tag($0.rawValue) }
                }
                LabeledContent("Sound") {
                    HStack {
                        Picker("Sound", selection: $soundStyle) {
                            ForEach(SoundStyle.allCases) { Text($0.name).tag($0.rawValue) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Button {
                            Chime.preview(SoundStyle(rawValue: soundStyle) ?? .chime)
                        } label: {
                            Image(systemName: "play.fill")
                        }
                        .help("Play")
                        .disabled(soundStyle == SoundStyle.off.rawValue)
                    }
                }
                .onChange(of: soundStyle) { _, newValue in
                    // Play the pair as soon as one is picked, so styles can be compared by ear.
                    Chime.preview(SoundStyle(rawValue: newValue) ?? .chime)
                }
                Text("Click Change, then press the key or key combination you want. Esc cancels.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if shortcut.isModifierOnly && shortcut.keyCode == 63 {
                    Text("For fn, set System Settings → Keyboard → \"Press 🌐 key to\" to \"Do Nothing\", or macOS will also react to it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if shortcut.blocksTyping {
                    Text("⚠️ \(shortcut.displayName) won't type anymore while VoiceType is running. Hold ⌃, ⌥ or ⌘ while recording to keep it free.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Anthropic API key (for text cleanup)") {
                SecureField("sk-ant-…", text: $apiKey)
                HStack {
                    Button("Save") {
                        Keychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                        saved = true
                    }
                    if saved { Text("Saved").foregroundStyle(.secondary) }
                }
                Text("Leave empty to paste the raw transcript without cleanup.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 40)
    }
}
