import Foundation
import Security

/// Canonical payment evidence only. It is never cleared by logout or stored in a content cache.
/// Keeping the original binding and receipt in the same Keychain item avoids a split-write recovery window.
@MainActor
final class vV9L5QxA2E4pZ {
    private let f8J4pL6tR3: URL
    private let h7pR3kL8nQ: () throws -> Data?
    private let g4dJ9vS2mT: (Data) throws -> Void

    convenience init(f8J4pL6tR3: URL, service: String = "im.seex.sao2.entry.payment-evidence.v1") {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "ledger-v1",
            kSecAttrSynchronizable as String: false]
        self.init(f8J4pL6tR3: f8J4pL6tR3, h7pR3kL8nQ: {
            var input = query
            input[kSecReturnData as String] = true; input[kSecMatchLimit as String] = kSecMatchLimitOne
            var value: CFTypeRef?
            let status = SecItemCopyMatching(input as CFDictionary, &value)
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = value as? Data else { throw AccountError.secureStorage }
            return data
        }, g4dJ9vS2mT: { data in
            let attributes: [String: Any] = [kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            if status == errSecSuccess { return }
            guard status == errSecItemNotFound else { throw AccountError.secureStorage }
            let insert = query.merging(attributes) { _, new in new }
            let added = SecItemAdd(insert as CFDictionary, nil)
            guard added == errSecSuccess else { throw AccountError.secureStorage }
        })
    }

    // Only the OS boundary is replaceable; migration and validation always use the production path.
    init(f8J4pL6tR3: URL, h7pR3kL8nQ: @escaping () throws -> Data?, g4dJ9vS2mT: @escaping (Data) throws -> Void) {
        self.f8J4pL6tR3 = f8J4pL6tR3; self.h7pR3kL8nQ = h7pR3kL8nQ; self.g4dJ9vS2mT = g4dJ9vS2mT
    }

    func v9oJ4P0rYQ() throws -> Data? {
        if let current = try h7pR3kL8nQ() {
            _ = try OwEpRruTF4XLg5kwO.nL2rP9kV7d(current)
            return current // Never fall back to a stale file when the Keychain exists or is inaccessible.
        }
        let size: Int
        do { size = try f8J4pL6tR3.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile { return nil }
        guard size <= 64 * 1024 * 1024 else { throw AccountError.secureStorage }
        let legacy = try Data(contentsOf: f8J4pL6tR3)
        try j7TxP5kN2W(legacy)
        guard try h7pR3kL8nQ() == legacy else { throw AccountError.secureStorage }
        // If cleanup fails, the secure snapshot still takes precedence on every subsequent load.
        try? FileManager.default.removeItem(at: f8J4pL6tR3)
        return legacy
    }

    func j7TxP5kN2W(_ data: Data) throws {
        _ = try OwEpRruTF4XLg5kwO.nL2rP9kV7d(data)
        try g4dJ9vS2mT(data)
    }
}
