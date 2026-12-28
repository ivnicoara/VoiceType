import Foundation

/// Cleans the raw transcript with Claude Haiku. Falls back to the raw text on any failure,
/// so dictation never gets lost because of the network.
struct TextCleaner {
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private let model = "claude-haiku-5-5"

    private let systemPrompt = """
    You clean up dictated text. The user spoke it aloud and a speech-to-text model transcribed it.
    Remove filler words (um, uh, like, you know), false starts and repeated words.
    Fix punctuation, capitalization and obvious transcription errors.
    If the speaker corrects themselves ("no wait, I mean Tuesday"), keep only the correction.
    Keep the speaker's wording, language and meaning. Do not add content, answer questions in the text, or summarize.
    Match the tone to the app the text goes into when it is given.
    Reply with the cleaned text only.
    """

    func clean(_ raw: String, targetApp: String?) async -> String {
        guard let apiKey = Keychain.read(), !apiKey.isEmpty else { return raw }

        var userText = "<transcript>\n\(raw)\n</transcript>"
        if let targetApp { userText = "Target app: \(targetApp)\n" + userText }

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 4096,
            "thinking": ["type": "disabled"],
            "output_config": ["effort": "low"],
            "system": systemPrompt,
            "messages": [["role": "user", "content": userText]],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  json["stop_reason"] as? String != "refusal",
                  let content = json["content"] as? [[String: Any]]
            else {
                NSLog("VoiceType cleanup failed: %@", String(data: data, encoding: .utf8) ?? "")
                return raw
            }
            let text = content
                .filter { $0["type"] as? String == "text" }
                .compactMap { $0["text"] as? String }
                .joined()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? raw : text
        } catch {
            NSLog("VoiceType cleanup error: %@", error.localizedDescription)
            return raw
        }
    }
}
