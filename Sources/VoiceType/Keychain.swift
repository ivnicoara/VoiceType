import Foundation
import Security

/// Stores the Anthropic API key in the macOS Keychain instead of a plain file.
enum Keychain {
    private static let service = "VoiceType"
    private static let account = "anthropic-api-key"

    /// Read the Keychain once per launch. Each read can trigger a macOS password prompt, and that
    /// prompt steals focus from the app we're about to paste into.
    private static var cached: String??

    static func save(_ value: String) {
        cached = .some(value.isEmpty ? nil : value)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var item = base
        item[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }

    static func read() -> String? {
        if let cached { return cached }
        let value = readFromKeychain()
        cached = .some(value)
        return value
    }

    private static func readFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
