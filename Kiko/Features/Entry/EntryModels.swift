import Foundation
import Security
import CoreFoundation

enum UnmMmVVGL1jI {
    static func uL8JwLcrsSfbx0sxEt(_ YSXj3IVvqc1ewQ: String?) -> Bool {
        YSXj3IVvqc1ewQ == "im.seex.sao2" || YSXj3IVvqc1ewQ == "com.kiko.travelcommunity"
    }
}

struct ScinXhLy5RmI: Codable, Equatable {
    let userID: UUID
    let sessionID: UUID

    static func read(token: String, userID: UUID) -> Self? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var encoded = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        guard let data = Data(base64Encoded: encoded), let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let subject = claims["sub"] as? String, UUID(uuidString: subject) == userID,
              let raw = claims["session_id"] as? String, let sessionID = UUID(uuidString: raw) else { return nil }
        return Self(userID: userID, sessionID: sessionID)
    }
}

struct xvgXgL9dC: Codable {
    let identity: ScinXhLy5RmI
    let raw: Data
    var channel: String { fields["jjgktc1ku"] as! String }
    var socketURL: URL { URL(string: fields["scgbca9e70"] as! String)! }
    var supportURL: URL? { Self.https(fields["vsawn76f"]) }
    private var fields: [String: Any] { (try! JSONSerialization.jsonObject(with: raw) as! [String: Any])["data"] as! [String: Any] }

    static func nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: ScinXhLy5RmI, hRqBNjD9tNXN: Data) throws -> Self? {
        guard hRqBNjD9tNXN.count <= 262_144,
              let IZb31Jfw1 = try JSONSerialization.jsonObject(with: hRqBNjD9tNXN) as? [String: Any],
              let CrA5FZq3M = IZb31Jfw1["code"] as? NSNumber, CFGetTypeID(CrA5FZq3M) != CFBooleanGetTypeID(), CrA5FZq3M.doubleValue == 0,
              let n8GNjeL2AsraDkm3ddI = IZb31Jfw1["data"] as? [String: Any] else { throw AccountError.invalidResponse }
        if n8GNjeL2AsraDkm3ddI["vsawn76f"] as? String == "https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/terms#kiko-native-community" { return nil }
        return try Self(identity: IG2TDgVYrf7, raw: hRqBNjD9tNXN)
    }

    init(identity: ScinXhLy5RmI, raw: Data) throws {
        guard raw.count <= 262_144,
              let object = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let code = object["code"] as? NSNumber, CFGetTypeID(code) != CFBooleanGetTypeID(), code.doubleValue == 0,
              let fields = object["data"] as? [String: Any],
              let channel = fields["jjgktc1ku"] as? String, !channel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !channel.contains("#{"), channel.utf8.count <= 4096,
              let address = fields["scgbca9e70"] as? String, let url = URL(string: address),
              url.scheme?.lowercased() == "wss", url.host?.isEmpty == false, url.fragment == nil,
              !address.contains("#{") else { throw AccountError.invalidResponse }
        self.identity = identity; self.raw = raw
    }
    static func https(_ value: Any?) -> URL? {
        guard let text = value as? String, text == text.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.contains("#{"), let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
}

/// Only installation identity and server configuration; no profile/feed/message cache.
@MainActor
final class MW2Hcfz9ku {
    static let shared = MW2Hcfz9ku()
    private let service = "im.seex.sao2.entry.v1"
    private func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account, kSecAttrSynchronizable as String: false]
    }
    private func read(_ account: String) throws -> Data? {
        var input = query(account); input[kSecReturnData as String] = true; input[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(input as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw AccountError.secureStorage }
        return data
    }
    private func write(_ data: Data, account: String, insertOnly: Bool = false) throws {
        let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        if !insertOnly {
            let status = SecItemUpdate(query(account) as CFDictionary, attributes as CFDictionary)
            if status == errSecSuccess { return }
            guard status == errSecItemNotFound else { throw AccountError.secureStorage }
        }
        var item = query(account); attributes.forEach { item[$0.key] = $0.value }
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem, insertOnly { return }
        guard status == errSecSuccess else { throw AccountError.secureStorage }
    }
    func installationID() throws -> String {
        if let data = try read("installation") {
            guard let text = String(data: data, encoding: .utf8), UUID(uuidString: text) != nil else { throw AccountError.secureStorage }
            return text
        }
        try write(Data(UUID().uuidString.utf8), account: "installation", insertOnly: true)
        guard let data = try read("installation"), let text = String(data: data, encoding: .utf8), UUID(uuidString: text) != nil else { throw AccountError.secureStorage }
        return text
    }
    private func key(_ identity: ScinXhLy5RmI) -> String { "snapshot.\(identity.userID.uuidString).\(identity.sessionID.uuidString)" }
    func snapshot(for identity: ScinXhLy5RmI) throws -> xvgXgL9dC? {
        guard let data = try read(key(identity)) else { return nil }
        let saved = try JSONDecoder().decode(xvgXgL9dC.self, from: data)
        guard saved.identity == identity else { throw AccountError.secureStorage }
        return try xvgXgL9dC(identity: identity, raw: saved.raw)
    }
    func save(_ snapshot: xvgXgL9dC) throws { try write(JSONEncoder().encode(snapshot), account: key(snapshot.identity)) }
    func clear(_ identity: ScinXhLy5RmI) throws {
        let status = SecItemDelete(query(key(identity)) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw AccountError.secureStorage }
    }
}

@MainActor
final class xHS5PkPXq {
    private let account: AccountStore
    private let transport: APITransport
    private let TwimsRi0ncmYIsiyLTY: String?
    let identity: ScinXhLy5RmI
    init(account: AccountStore, configuration: AppConfiguration, identity: ScinXhLy5RmI,
         TwimsRi0ncmYIsiyLTY: String? = Bundle.main.bundleIdentifier) {
        self.account = account; self.identity = identity; self.TwimsRi0ncmYIsiyLTY = TwimsRi0ncmYIsiyLTY
        transport = APITransport(configuration: configuration)
    }
    func hkO0KzIJIw1P(_ R86wFccCrDIVVFg: [String: Any] = [:]) throws -> [String: Any] {
        guard let TwimsRi0ncmYIsiyLTY, UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(TwimsRi0ncmYIsiyLTY) else { throw AccountError.invalidResponse }
        var bOui9yccR = R86wFccCrDIVVFg
        bOui9yccR["bundleId"] = TwimsRi0ncmYIsiyLTY
        return bOui9yccR
    }
    private func call(_ path: String, body: [String: Any]) async throws -> Data {
        try await account.authorized { token in
            guard self.account.entryIdentity == self.identity else { throw AccountError.superseded }
            let data = try await self.transport.send(path, body: body, token: token)
            try Task.checkCancellation()
            guard self.account.entryIdentity == self.identity else { throw AccountError.superseded }
            return data
        }
    }
    func route() async throws -> String {
        let data = try await call("functions/v1/qa-routing", body: hkO0KzIJIw1P())
        guard let value = try JSONSerialization.jsonObject(with: data) as? [String: String], value["environment"] == "qa",
              let route = value["variant"], ["a", "b"].contains(route) else { throw AccountError.invalidResponse }
        return route
    }
    func startup() async throws -> xvgXgL9dC? {
        _ = try hkO0KzIJIw1P()
        let device = try MW2Hcfz9ku.shared.installationID()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let raw = try await call("functions/v1/local-entry-start", body: hkO0KzIJIw1P(["appVersion": version, "deviceNo": device]))
        return try xvgXgL9dC.nXqDWCYhaZve1JRVESC(IG2TDgVYrf7: identity, hRqBNjD9tNXN: raw)
    }
}
