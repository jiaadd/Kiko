import Foundation
import Security

enum PushEnvironment: String { case sandbox, production
    static var current: PushEnvironment? {
        switch Bundle.main.object(forInfoDictionaryKey: "KikoPushEnvironment") as? String {
        case "development": return .sandbox
        case "production": return .production
        default: return nil
        }
    }
}
enum PushPermission { case unknown, notDetermined, denied, allowed }
struct PushStatus: Decodable {
    let configured: Bool
    let registered: Bool
    let registrationID: UUID?
    enum CodingKeys: String, CodingKey { case configured, registered; case registrationID = "registration_id" }
    init(configured: Bool, registered: Bool, registrationID: UUID?) { self.configured = configured; self.registered = registered; self.registrationID = registrationID }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configured = try c.decode(Bool.self, forKey: .configured); registered = try c.decode(Bool.self, forKey: .registered)
        guard c.contains(.registrationID) else { throw AccountError.invalidResponse }
        registrationID = try c.decodeIfPresent(UUID.self, forKey: .registrationID)
        guard registered == (registrationID != nil) else { throw AccountError.invalidResponse }
    }
}
struct PushChallenge: Decodable {
    let challengeID: UUID
    let expiresAt: String
    enum CodingKeys: String, CodingKey { case challengeID = "challenge_id"; case expiresAt = "expires_at" }
}
struct PushTarget: Decodable, Equatable {
    enum Kind: String, Decodable { case conversation, profile, video }
    let kind: Kind
    let targetID: UUID
    enum CodingKeys: String, CodingKey { case kind; case targetID = "target_id" }
}
struct PushAttempt: Equatable {
    let requestID: UUID
    let token: String
    let environment: PushEnvironment
    let detachToken: String
    static func token(_ data: Data) -> String? { guard (1...1024).contains(data.count) else { return nil }; return data.map { String(format: "%02x", $0) }.joined() }
    static func make(token: String, environment: PushEnvironment) throws -> PushAttempt {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw AccountError.invalidResponse }
        return PushAttempt(requestID: UUID(), token: token, environment: environment, detachToken: bytes.map { String(format: "%02x", $0) }.joined())
    }
}
@MainActor
protocol PushServing: AnyObject {
    func status(environment: PushEnvironment) async throws -> PushStatus
    func prepare(_ attempt: PushAttempt) async throws -> PushChallenge
    func register(_ attempt: PushAttempt, challenge: PushChallenge, allowRequest: @escaping () -> Bool) async throws -> UUID
    func unregister(_ id: UUID, allowRequest: @escaping () -> Bool) async throws
    func detach(_ capability: String) async
    func resolve(_ event: UUID) async throws -> PushTarget
}
