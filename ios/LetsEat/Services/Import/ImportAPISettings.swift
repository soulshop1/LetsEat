import Foundation
import Security

/// The transcription and recipe key live in the keychain. Nothing here is committed to the repo.
enum ImportAPISettings {
    static let defaultBaseURL = "https://api.openai.com/v1"
    static let defaultTranscriptionModel = "whisper-1"
    static let defaultRecipeModel = "gpt-4o-mini"

    private static let service = "com.soulshop.letseat.import"
    private static let account = "api-key"
    private static let baseURLKey = "letseat.import.baseURL"
    private static let transcriptionModelKey = "letseat.import.transcriptionModel"
    private static let recipeModelKey = "letseat.import.recipeModel"

    static var baseURLString: String {
        get { stored(baseURLKey, fallback: defaultBaseURL) }
        set { UserDefaults.standard.set(newValue, forKey: baseURLKey) }
    }

    static var transcriptionModel: String {
        get { stored(transcriptionModelKey, fallback: defaultTranscriptionModel) }
        set { UserDefaults.standard.set(newValue, forKey: transcriptionModelKey) }
    }

    static var recipeModel: String {
        get { stored(recipeModelKey, fallback: defaultRecipeModel) }
        set { UserDefaults.standard.set(newValue, forKey: recipeModelKey) }
    }

    static var apiKey: String {
        get { KeychainStore.read(service: service, account: account) ?? "" }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                KeychainStore.delete(service: service, account: account)
            } else {
                KeychainStore.write(trimmed, service: service, account: account)
            }
        }
    }

    static var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// OpenAI-style URL. A private address is allowed here because the person typed it on purpose.
    static func endpoint(_ path: String) -> URL? {
        var base = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let suffix = path.hasPrefix("/") ? path : "/" + path
        guard let url = URL(string: base + suffix),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else { return nil }
        return url
    }

    private static func stored(_ key: String, fallback: String) -> String {
        let raw = UserDefaults.standard.string(forKey: key)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? fallback : raw
    }
}

enum KeychainStore {
    static func write(_ value: String, service: String, account: String) {
        let query = baseQuery(service: service, account: account)
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func read(service: String, account: String) -> String? {
        var query = baseQuery(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(service: String, account: String) {
        SecItemDelete(baseQuery(service: service, account: account) as CFDictionary)
    }

    private static func baseQuery(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
