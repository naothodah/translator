import Foundation
import Security

struct KeychainStore {
    private let service: String
    private let account = "openrouter-api-key"

    init(service: String = "com.lapulya.translator") {
        self.service = service
    }

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    func loadAPIKey() throws -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            throw TranslationError.secureStorageUnavailable
        }
        return value
    }

    func saveAPIKey(_ key: String) throws {
        let cleaned = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw TranslationError.missingAPIKey }
        let data = Data(cleaned.utf8)
        let attributes: [String: Any] = [kSecValueData as String: data]
        let result = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if result == errSecSuccess { return }
        guard result == errSecItemNotFound else {
            throw TranslationError.secureStorageUnavailable
        }
        var newItem = query
        newItem[kSecValueData as String] = data
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess else {
            throw TranslationError.secureStorageUnavailable
        }
    }

    func removeAPIKey() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TranslationError.secureStorageUnavailable
        }
    }
}
