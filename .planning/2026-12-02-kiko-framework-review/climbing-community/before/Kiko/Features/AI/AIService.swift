import Foundation

@MainActor
protocol AIServing: AnyObject {
    func bootstrap() async throws -> AIBootstrap
    func consent(accept: Bool, version: String) async throws -> AIConsent
    func create(requestID: UUID) async throws -> AIConversation
    func conversations(cursor: AICursor?) async throws -> AIPage<AIConversation>
    func history(conversationID: UUID, cursor: AICursor?) async throws -> AIPage<AIRequest>
    func submit(_ value: AIUnresolved) async throws -> AIResult
    func status(requestID: UUID) async throws -> AIResult
}
@MainActor
final class AIService: AIServing {
    private let account: AccountStore
    private let transport: APITransport
    private let userID: UUID
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) {
        self.account = account; self.userID = userID; transport = APITransport(configuration: configuration)
    }
    private func call<T: Decodable>(_ action: String, fields: [String: Any] = [:]) async throws -> T {
        var body = fields; body["action"] = action
        do {
            return try await account.authorized { token in
                try Task.checkCancellation()
                guard case .signedIn(let profile) = self.account.state, profile.id == self.userID else { throw CancellationError() }
                return try await self.transport.request("functions/v1/assistant", body: body, token: token)
            }
        } catch is CancellationError { throw CancellationError() }
        catch { throw AIServiceError(code: AIServiceError.code(error)) }
    }
    func bootstrap() async throws -> AIBootstrap { try await call("bootstrap") }
    func consent(accept: Bool, version: String) async throws -> AIConsent {
        try await call(accept ? "accept_consent" : "revoke_consent", fields: accept ? ["version": version, "recipient": "SiliconFlow"] : [:])
    }
    func create(requestID: UUID) async throws -> AIConversation {
        struct Envelope: Decodable { let conversation: AIConversation }
        let result: Envelope = try await call("create_conversation", fields: ["request_id": requestID.uuidString])
        return result.conversation
    }
    func conversations(cursor: AICursor?) async throws -> AIPage<AIConversation> {
        var fields: [String: Any] = ["limit": 20]; if let cursor { fields["cursor"] = cursor.json }
        return try await call("conversations", fields: fields)
    }
    func history(conversationID: UUID, cursor: AICursor?) async throws -> AIPage<AIRequest> {
        var fields: [String: Any] = ["conversation_id": conversationID.uuidString, "limit": 20]
        if let cursor { fields["cursor"] = cursor.json }; return try await call("history", fields: fields)
    }
    func submit(_ value: AIUnresolved) async throws -> AIResult {
        try await call("submit", fields: ["request_id": value.id.uuidString, "conversation_id": value.conversationID.uuidString, "question": value.question])
    }
    func status(requestID: UUID) async throws -> AIResult { try await call("status", fields: ["request_id": requestID.uuidString]) }
}
