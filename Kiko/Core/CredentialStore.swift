import Foundation
import Security

@MainActor
protocol CredentialStoring {
    var requiresSignIn: Bool { get }
    func read() throws -> SessionCredentials?
    func save(_ credentials: SessionCredentials) throws
    func clear() throws
}

extension CredentialStoring {
    var requiresSignIn: Bool { false }
}

/// Identity tokens only. Profile/content/password data never enters this store.
@MainActor
final class KeychainCredentialStore: CredentialStoring {
    private let items: CredentialStoring
    private let defaults: UserDefaults
    private let removalKey: String
    var requiresSignIn: Bool { defaults.bool(forKey: removalKey) }

    init(items: CredentialStoring? = nil, defaults: UserDefaults = .standard,
         removalKey: String = "session.removal.pending") {
        self.items = items ?? KeychainSessionItems()
        self.defaults = defaults
        self.removalKey = removalKey
    }

    func read() throws -> SessionCredentials? {
        // A logout fence takes precedence over a temporarily unavailable Keychain.
        if defaults.bool(forKey: removalKey) {
            try? items.clear()
            return nil
        }
        return try items.read()
    }

    func save(_ credentials: SessionCredentials) throws {
        try items.save(credentials)
        defaults.removeObject(forKey: removalKey)
        defaults.synchronize()
    }

    func clear() throws {
        defaults.set(true, forKey: removalKey)
        guard defaults.synchronize() else { throw AccountError.secureStorage }
        try items.clear()
        // Retain the fence until a new authenticated session is saved.
    }
}

@MainActor
private final class KeychainSessionItems: CredentialStoring {
    private let service = "com.kiko.app.session"
    private let account = "supabase"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }

    func read() throws -> SessionCredentials? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw AccountError.secureStorage }
        do { return try JSONDecoder().decode(SessionCredentials.self, from: data) }
        catch { try clear(); return nil }
    }

    func save(_ credentials: SessionCredentials) throws {
        let data = try JSONEncoder().encode(credentials)
        let attributes: [String: Any] = [kSecValueData as String: data,
                                       kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw AccountError.secureStorage }
        } else if status != errSecSuccess { throw AccountError.secureStorage }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw AccountError.secureStorage }
    }
}
