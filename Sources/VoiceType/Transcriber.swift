import Foundation
import WhisperKit

/// Local speech-to-text with WhisperKit. The model downloads on first launch and is cached after that.
actor Transcriber {
    // Whisper large-v3 turbo, quantized (~630 MB). Swap for "base.en" to test faster on a slow connection.
    private let modelName = "large-v3-v20240930_turbo_632MB"
    private var whisper: WhisperKit?

    func load() async throws {
        // Keep models in Application Support. WhisperKit's default (~/Documents/huggingface)
        // makes macOS ask for Documents access.
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceType/huggingface", isDirectory: true)
        let config = WhisperKitConfig(model: modelName, downloadBase: base)
        let kit = try await WhisperKit(config)
        // Warm up so the first real dictation doesn't pay the CoreML compile cost.
        _ = try? await kit.transcribe(audioArray: [Float](repeating: 0, count: 16_000))
        whisper = kit
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        guard let whisper else { return "" }
        let results = try await whisper.transcribe(audioArray: samples)
        return results
            .map(\.text)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
