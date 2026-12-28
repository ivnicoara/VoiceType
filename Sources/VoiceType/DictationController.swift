import AppKit
import ApplicationServices

enum DictationStatus: Equatable {
    case loadingModel
    case idle
    case recording
    case transcribing
    case error(String)

    var label: String {
        switch self {
        case .loadingModel: return "Preparing speech model…"
        case .idle: return "Ready"
        case .recording: return "Listening…"
        case .transcribing: return "Transcribing…"
        case .error(let message): return "Error: \(message)"
        }
    }

    /// Second menu line shown under the label. Loading looks stuck otherwise: the first run downloads
    /// ~630 MB, and after every macOS update CoreML recompiles the model for the Neural Engine
    /// (about 3 minutes on an M2 Pro). Quitting during that compile throws the work away.
    var hint: String? {
        switch self {
        case .loadingModel: return "This takes a few minutes on first run and after macOS updates. Keep VoiceType open."
        default: return nil
        }
    }

    var symbol: String {
        switch self {
        case .loadingModel: return "hourglass"
        case .idle: return "mic"
        case .recording: return "mic.fill"
        case .transcribing: return "ellipsis.circle"
        case .error: return "exclamationmark.triangle"
        }
    }
}

/// Wires the pieces together: hotkey -> recorder -> transcriber -> cleaner -> paster.
@MainActor
final class DictationController: ObservableObject {
    @Published var status: DictationStatus = .loadingModel

    private let hotkey = HotkeyMonitor()
    private let recorder = AudioRecorder()
    private let transcriber = Transcriber()
    private let cleaner = TextCleaner()

    init() {
        promptForAccessibility()

        hotkey.onStart = { [weak self] in self?.startRecording() }
        hotkey.onStop = { [weak self] in self?.stopAndTranscribe() }
        hotkey.onCancel = { [weak self] in self?.cancelRecording() }
        hotkey.start()
        // The key tap can't be created without the permission, so create it again once it's granted.
        PermissionMonitor.shared.onGranted = { [weak self] in self?.hotkey.restart() }

        Task {
            do {
                try await transcriber.load()
                status = .idle
            } catch {
                status = .error("model failed to load: \(error.localizedDescription)")
            }
        }
    }

    private func promptForAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private func startRecording() {
        guard status == .idle || isError else { return }
        do {
            try recorder.start()
            status = .recording
            Chime.play(.start)
        } catch {
            status = .error("mic: \(error.localizedDescription)")
        }
    }

    private func cancelRecording() {
        guard status == .recording else { return }
        _ = recorder.stop()
        status = .idle
    }

    private func stopAndTranscribe() {
        guard status == .recording else { return }
        let samples = recorder.stop()
        Chime.play(.stop)
        // Ignore taps shorter than ~0.3 s, and silence: Whisper tends to invent "Thank you." for it.
        guard samples.count > 16_000 * 3 / 10, recorder.peakLevel > 0.05 else {
            status = .idle
            return
        }
        status = .transcribing

        Task {
            do {
                let raw = try await transcriber.transcribe(samples)
                guard !raw.isEmpty else {
                    status = .idle
                    return
                }
                let app = NSWorkspace.shared.frontmostApplication?.localizedName
                let finalText = await cleaner.clean(raw, targetApp: app)
                Paster.paste(finalText)
                HistoryStore.shared.add(DictationEntry(
                    date: Date(),
                    text: finalText,
                    rawText: raw,
                    app: app,
                    duration: Double(samples.count) / 16_000
                ))
                status = .idle
            } catch {
                status = .error(error.localizedDescription)
            }
        }
    }

    private var isError: Bool {
        if case .error = status { return true }
        return false
    }
}
