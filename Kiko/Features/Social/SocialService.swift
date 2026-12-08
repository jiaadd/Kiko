import Foundation

@MainActor
final class SocialService {
    let support: SupportService?
    let userID: UUID
    private let account: AccountStore
    private let transport: APITransport
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID, support: SupportService? = nil) {
        self.support = support
        self.userID = userID; self.account = account; transport = APITransport(configuration: configuration)
    }
    func call<T: Decodable>(_ action: String, fields: [String: Any] = [:], allowRequest: (() -> Bool)? = nil) async throws -> T {
        var body = fields; body["action"] = action
        return try await account.authorized { token in
            try Task.checkCancellation()
            guard allowRequest?() ?? true else { throw CancellationError() }
            return try await self.transport.request("functions/v1/social", body: body, token: token)
        }
    }
    func fields(cursor: PageCursor?) -> [String: Any] {
        var fields: [String: Any] = ["limit": 20]; if let cursor { fields["cursor"] = cursor.json }; return fields
    }
    func profile(_ id: UUID) async throws -> SocialPerson {
        let value: SocialProfileEnvelope = try await call("profile", fields: ["author_id": id.uuidString]); return value.profile
    }
    func update(name: String, bio: String) async throws -> SocialPerson {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines), bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...40).contains(name.unicodeScalars.count), bio.unicodeScalars.count <= 300,
              !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              !bio.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { throw AccountError.validation("Use a name of 1–40 characters and a bio of up to 300 characters without control characters.") }
        let value: SocialProfileEnvelope = try await call("profile_update", fields: ["display_name": name, "bio": bio]); return value.profile
    }
    func avatar(_ data: Data, id: UUID) async throws -> SocialPerson {
        guard data.count <= 1_048_576 else { throw AccountError.validation("Choose a smaller photo.") }
        let value: SocialProfileEnvelope = try await call("avatar_update", fields: ["id": id.uuidString, "image_base64": data.base64EncodedString()]); return value.profile
    }
    func cover(_ data: Data, id: UUID) async throws -> SocialPerson {
        guard data.count <= 1_048_576 else { throw AccountError.validation("Choose a smaller photo.") }
        let value: SocialProfileEnvelope = try await call("cover_update", fields: ["id": id.uuidString, "image_base64": data.base64EncodedString()]); return value.profile
    }
    func follow(_ id: UUID, value: Bool) async throws -> SocialPerson {
        let result: SocialProfileEnvelope = try await call("follow", fields: ["author_id": id.uuidString, "value": value]); return result.profile
    }
    func block(_ id: UUID, value: Bool) async throws { let _: CommunityOK = try await call("block", fields: ["author_id": id.uuidString, "value": value]) }
    func friendRemark(_ id: UUID, remark: String) async throws -> SocialPerson {
        guard remark.unicodeScalars.count <= 40,
              !remark.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw AccountError.validation("Use up to 40 characters without control characters.")
        }
        let value: SocialProfileEnvelope = try await call("friend_remark_update", fields: ["author_id": id.uuidString, "remark": remark])
        return value.profile
    }
    func people(_ source: SocialPeopleSource, cursor: PageCursor?) async throws -> SocialPage<SocialPerson> {
        var values = fields(cursor: cursor); let action: String
        switch source { case .blocked: action = "blocked"; case .friends: action = "friends"; case .followers(let id): action = "followers"; values["author_id"] = id.uuidString; case .following(let id): action = "following"; values["author_id"] = id.uuidString }
        return try await call(action, fields: values)
    }
    func videos(_ id: UUID, cursor: PageCursor?) async throws -> VideoPage { var values = fields(cursor: cursor); values["author_id"] = id.uuidString; return try await call("profile_videos", fields: values) }
    func conversations(cursor: PageCursor?) async throws -> SocialPage<SocialConversation> { try await call("conversations", fields: fields(cursor: cursor)) }
    func open(_ id: UUID) async throws -> SocialConversation { let value: SocialConversationEnvelope = try await call("conversation_open", fields: ["author_id": id.uuidString]); return value.conversation }
    func messages(_ id: UUID, cursor: PageCursor?) async throws -> SocialMessagePage { var values = fields(cursor: cursor); values["conversation_id"] = id.uuidString; return try await call("messages", fields: values) }
    func send(_ pending: SocialPendingMessage, conversationID: UUID) async throws -> SocialMessage {
        guard pending.body.unicodeScalars.count <= 2000, !pending.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || pending.imageData != nil,
              (pending.imageData?.count ?? 0) <= 1_048_576 else { throw AccountError.validation("Write up to 2,000 characters or choose a photo under 1 MB.") }
        var values: [String: Any] = ["id": pending.id.uuidString, "conversation_id": conversationID.uuidString, "body": pending.body]
        if let data = pending.imageData { values["image_base64"] = data.base64EncodedString() }
        let value: SocialMessageEnvelope = try await call("send_message", fields: values); return value.message
    }
    func read(_ message: SocialMessage, allowRequest: (() -> Bool)? = nil) async throws {
        let _: CommunityOK = try await call("message_read", fields: ["conversation_id": message.conversationID.uuidString, "message_id": message.id.uuidString], allowRequest: allowRequest)
    }
    func startCall(id: UUID, conversationID: UUID, video: Bool) async throws -> SocialMessage {
        let value: SocialMessageEnvelope = try await call("call_start", fields: ["id": id.uuidString, "conversation_id": conversationID.uuidString, "call_type": video ? "video" : "voice"])
        return value.message
    }
    func finishCall(id: UUID, conversationID: UUID) async throws -> SocialMessage {
        let value: SocialMessageEnvelope = try await call("call_finish", fields: ["id": id.uuidString, "conversation_id": conversationID.uuidString])
        return value.message
    }
    func report(id: UUID, target: UUID, message: Bool, reason: String, details: String) async throws {
        let _: CommunityOK = try await call(message ? "report_message" : "report_user", fields: ["id": id.uuidString, message ? "message_id" : "author_id": target.uuidString, "reason": reason, "details": details])
    }
    func notifications(filter: String, cursor: PageCursor?) async throws -> SocialPage<SocialNotification> { var values = fields(cursor: cursor); values["filter"] = filter; return try await call("notifications", fields: values) }
    func notification(_ action: String, id: UUID? = nil) async throws { let _: CommunityOK = try await call(action, fields: id.map { ["id": $0.uuidString] } ?? [:]) }
    func readActivities(allowRequest: @escaping () -> Bool) async throws -> SocialActivityReadResult {
        try await call("notifications_read", allowRequest: allowRequest)
    }
    func unread() async throws -> SocialUnread { try await call("unread") }
}
