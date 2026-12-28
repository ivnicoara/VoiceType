import AppKit
import ApplicationServices

/// Tracks whether macOS lets us listen for the hotkey and paste (the Accessibility permission).
/// macOS ties that permission to the app's signature, so it can silently disappear after a rebuild.
@MainActor
final class PermissionMonitor: ObservableObject {
    static let shared = PermissionMonitor()

    @Published private(set) var accessibilityGranted = AXIsProcessTrusted()
    /// Called when the permission flips from missing to granted, so listeners can re-register.
    var onGranted: (() -> Void)?

    private var timer: Timer?

    private init() {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            Task { @MainActor in PermissionMonitor.shared.refresh() }
        }
    }

    func refresh() {
        let granted = AXIsProcessTrusted()
        guard granted != accessibilityGranted else { return }
        accessibilityGranted = granted
        if granted { onGranted?() }
    }

    func openAccessibilitySettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
