import Foundation

struct DictationEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let text: String
    let rawText: String
    let app: String?
    /// Seconds the user spent speaking.
    let duration: TimeInterval

    var wordCount: Int { text.split(whereSeparator: \.isWhitespace).count }
}

/// Keeps every dictation in ~/Library/Application Support/VoiceType/history.json (on this Mac only).
@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    /// Average typing speed used to estimate time saved.
    static let typingWordsPerMinute = 40.0

    @Published private(set) var entries: [DictationEntry] = []
    private let fileURL: URL

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceType", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("history.json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([DictationEntry].self, from: data) {
            entries = decoded
        }
    }

    func add(_ entry: DictationEntry) {
        entries.insert(entry, at: 0)
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: Stats

    var totalWords: Int { entries.reduce(0) { $0 + $1.wordCount } }
    var totalSpeakingTime: TimeInterval { entries.reduce(0) { $0 + $1.duration } }

    /// Time it would have taken to type the same words, minus the time spent speaking them.
    var timeSaved: TimeInterval {
        max(0, Double(totalWords) / Self.typingWordsPerMinute * 60 - totalSpeakingTime)
    }

    /// How many times faster speaking was than typing.
    var productivity: Double? {
        guard totalSpeakingTime > 0, totalWords > 0 else { return nil }
        let speakingWPM = Double(totalWords) / (totalSpeakingTime / 60)
        return speakingWPM / Self.typingWordsPerMinute
    }
}
