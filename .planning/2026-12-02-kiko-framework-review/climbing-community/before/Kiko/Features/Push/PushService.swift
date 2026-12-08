import Foundation

@MainActor
final class PushService: PushServing {
    private let account: AccountStore
    private let userID: UUID
    private let submit: ([String: Any], String) async throws -> Data
    private let detachURL: URL
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID,
         submit: (([String: Any], String) async throws -> Data)? = nil) {
        self.account = account; self.userID = userID
        let transport = APITransport(configuration: configuration)
        self.submit = submit ?? { body, token in
            try await transport.send("functions/v1/push", body: body, token: token)
        }
        detachURL = configuration.supabaseURL.appendingPathComponent("functions/v1/push-detach")
    }
    private func check() throws {
        guard !Task.isCancelled, case .signedIn(let profile) = account.state, profile.id == userID else { throw AccountError.superseded }
    }
    private func call<T: Decodable>(_ body: [String: Any], allowRequest: @escaping () -> Bool = { true }) async throws -> T {
        try check()
        let value: T = try await account.authorized { token in
            try self.check()
            guard allowRequest() else { throw AccountError.superseded }
            let data = try await self.submit(body, token)
            do { return try JSONDecoder().decode(T.self, from: data) }
            catch { throw AccountError.invalidResponse }
        }
        try check(); return value
    }
    func status(environment: PushEnvironment) async throws -> PushStatus { try await call(["action": "status", "environment": environment.rawValue]) }
    private func fields(_ a: PushAttempt) -> [String: Any] { ["request_id": a.requestID.uuidString, "token": a.token, "environment": a.environment.rawValue] }
    func prepare(_ attempt: PushAttempt) async throws -> PushChallenge {
        var body = fields(attempt); body["action"] = "prepare"
        let value: PushChallenge = try await call(body)
        guard ISO8601DateFormatter().date(from: value.expiresAt) != nil || ISO8601DateFormatter.pushFractional.date(from: value.expiresAt) != nil else { throw AccountError.invalidResponse }
        return value
    }
    func register(_ attempt: PushAttempt, challenge: PushChallenge, allowRequest: @escaping () -> Bool) async throws -> UUID {
        struct Receipt: Decodable { let registration_id: UUID }
        var body = fields(attempt); body["action"] = "register"; body["challenge_id"] = challenge.challengeID.uuidString; body["detach_token"] = attempt.detachToken
        let receipt: Receipt = try await call(body, allowRequest: allowRequest); return receipt.registration_id
    }
    func unregister(_ id: UUID, allowRequest: @escaping () -> Bool) async throws {
        struct Receipt: Decodable { let unregistered: Bool }
        let result: Receipt = try await call(["action": "unregister", "registration_id": id.uuidString], allowRequest: allowRequest)
        guard result.unregistered else { throw AccountError.invalidResponse }
    }
    func resolve(_ event: UUID) async throws -> PushTarget { try await call(["action": "resolve", "event_id": event.uuidString]) }
    // Independent capability transport remains usable after AccountStore clears Auth.
    func detach(_ capability: String) async {
        let options = URLSessionConfiguration.ephemeral; options.urlCache = nil; options.httpCookieStorage = nil; options.httpShouldSetCookies = false
        options.timeoutIntervalForRequest = 5; options.timeoutIntervalForResource = 5
        let session = URLSession(configuration: options); defer { session.invalidateAndCancel() }
        var request = URLRequest(url: detachURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["detach_token": capability])
        _ = try? await session.data(for: request)
    }
}
private extension ISO8601DateFormatter {
    static var pushFractional: ISO8601DateFormatter { let formatter = ISO8601DateFormatter(); formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return formatter }
}
