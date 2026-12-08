import Foundation

struct SocialPerson: Decodable, Equatable, Identifiable {
    let id: UUID
    let displayName: String
    let avatarURL: URL?
    let bio: String
    let coverURL: URL?
    let friendCount: Int
    let followerCount: Int
    let followingCount: Int
    let isFollowing: Bool
    let isSelf: Bool
    let isFriend: Bool
    let remark: String?
    var preferredName: String { remark ?? displayName }
    enum CodingKeys: String, CodingKey {
        case id, bio
        case coverURL = "cover_url", friendCount = "friend_count"
        case displayName = "display_name", avatarURL = "avatar_url", followerCount = "follower_count", followingCount = "following_count", isFollowing = "is_following", isSelf = "is_self"
        case remark, isFriend = "is_friend"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id); displayName = try c.decode(String.self, forKey: .displayName)
        avatarURL = try c.decodeIfPresent(URL.self, forKey: .avatarURL); bio = try c.decode(String.self, forKey: .bio)
        coverURL = try c.decodeIfPresent(URL.self, forKey: .coverURL); friendCount = try c.decodeIfPresent(Int.self, forKey: .friendCount) ?? 0
        followerCount = try c.decode(Int.self, forKey: .followerCount); followingCount = try c.decode(Int.self, forKey: .followingCount)
        isFollowing = try c.decode(Bool.self, forKey: .isFollowing); isSelf = try c.decode(Bool.self, forKey: .isSelf)
        isFriend = try c.decodeIfPresent(Bool.self, forKey: .isFriend) ?? false
        let privateName = try c.decodeIfPresent(String.self, forKey: .remark)?.trimmingCharacters(in: .whitespacesAndNewlines)
        remark = isFriend && !isSelf && privateName?.isEmpty == false ? privateName : nil
    }

}
struct SocialMessage: Decodable, Equatable, Identifiable {
    let id: UUID
    let conversationID: UUID
    let senderID: UUID
    let body: String
    let imageURL: URL?
    let createdAt: String
    let isOwner: Bool
    let readByPeer: Bool
    enum CodingKeys: String, CodingKey {
        case id, body
        case conversationID = "conversation_id", senderID = "sender_id", imageURL = "image_url", createdAt = "created_at", isOwner = "is_owner", readByPeer = "read_by_peer"
    }
}
struct SocialConversation: Decodable, Equatable, Identifiable {
    let id: UUID
    let peer: SocialPerson?
    let available: Bool
    let readOnly: Bool
    var canOpenHistory: Bool { (available && peer != nil) || readOnly }
    func visibleHistory(_ items: [SocialMessage], userID: UUID) -> [SocialMessage] {
        guard canOpenHistory else { return [] }
        return readOnly ? items.filter { $0.isOwner && $0.senderID == userID && $0.conversationID == id } : items
    }
    let lastMessage: SocialMessage?
    let unreadCount: Int
    let updatedAt: String
    enum CodingKeys: String, CodingKey { case id, peer, available; case readOnly = "read_only"; case lastMessage = "last_message", unreadCount = "unread_count", updatedAt = "updated_at" }
    private init(unavailableID: UUID, updatedAt: String) {
        id = unavailableID; available = false; readOnly = false; peer = nil; lastMessage = nil; unreadCount = 0; self.updatedAt = updatedAt
    }
    func redacted() -> SocialConversation { SocialConversation(unavailableID: id, updatedAt: updatedAt) }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id); available = try c.decode(Bool.self, forKey: .available)
        // Only the server's physically absent peer contract admits readonly history.
        let serverReadOnly = try c.decodeIfPresent(Bool.self, forKey: .readOnly) ?? false
        let nullPeer = c.contains(.peer) ? try c.decodeNil(forKey: .peer) : false
        readOnly = !available && serverReadOnly && nullPeer
        peer = available ? try c.decodeIfPresent(SocialPerson.self, forKey: .peer) : nil
        let preview = available || readOnly ? try c.decodeIfPresent(SocialMessage.self, forKey: .lastMessage) : nil
        lastMessage = readOnly && preview?.isOwner != true ? nil : preview
        unreadCount = available ? try c.decode(Int.self, forKey: .unreadCount) : 0
        updatedAt = try c.decode(String.self, forKey: .updatedAt)
    }
}
struct SocialNotification: Decodable, Equatable, Identifiable {
    let id: UUID
    let kind: String
    let actor: SocialPerson?
    let videoID: UUID?
    let body: String
    let createdAt: String
    let isRead: Bool
    enum CodingKeys: String, CodingKey { case id, kind, actor, body; case videoID = "video_id", createdAt = "created_at", isRead = "is_read" }
}
struct SocialPage<Item: Decodable>: Decodable {
    let items: [Item]
    let nextCursor: PageCursor?
    enum CodingKeys: String, CodingKey { case items; case nextCursor = "next_cursor" }
}
struct SocialMessagePage: Decodable {
    let conversation: SocialConversation
    let items: [SocialMessage]
    let nextCursor: PageCursor?
    enum CodingKeys: String, CodingKey { case conversation, items; case nextCursor = "next_cursor" }
}
struct SocialProfileEnvelope: Decodable { let profile: SocialPerson }
struct SocialConversationEnvelope: Decodable { let conversation: SocialConversation }
struct SocialMessageEnvelope: Decodable { let message: SocialMessage }
struct SocialUnread: Decodable { let messages: Int; let notifications: Int }
struct SocialActivityReadResult: Decodable {
    let ok: Bool
    let updatedCount: Int
    enum CodingKeys: String, CodingKey { case ok, updatedCount = "updated_count" }
}
enum SocialPeopleSource { case followers(UUID), following(UUID), friends, blocked }

// A retry owns exactly the same immutable payload until acknowledged or session end.
struct SocialPendingMessage: Equatable, Identifiable {
    let id: UUID
    let body: String
    let imageData: Data?
    init(id: UUID = UUID(), body: String, imageData: Data?) { self.id = id; self.body = body; self.imageData = imageData }
}
enum SocialOrder {
    static func messages(_ values: [SocialMessage]) -> [SocialMessage] {
        var seen = Set<UUID>()
        return values.filter { seen.insert($0.id).inserted }.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }
    static func later(_ lhs: SocialMessage, than rhs: SocialMessage) -> Bool { (lhs.createdAt, lhs.id.uuidString) > (rhs.createdAt, rhs.id.uuidString) }
}

// Authorization failures share one redaction policy across every screen operation.
enum SocialAccessError: Error { case unavailable }
enum SocialAuthorization {
    static func isDenied(_ error: Error) -> Bool {
        if error is SocialAccessError { return true }
        guard let account = error as? AccountError, case .server(_, _, let status) = account else { return false }
        return [403, 404, 410].contains(status)
    }
}
struct SocialReadVisibility {
    let applicationActive: Bool
    let sceneActive: Bool
    let attachedToWindow: Bool
    let selectedTab: Bool
    let navigationTop: Bool
    let unobscured: Bool
    var canSubmit: Bool { applicationActive && sceneActive && attachedToWindow && selectedTab && navigationTop && unobscured }
}


enum MessageInboxActivity {
    static func standalone(_ activities: [SocialNotification], chatPeers: Set<UUID>) -> [SocialNotification] {
        var seen = chatPeers
        return activities.sorted {
            if $0.createdAt == $1.createdAt { return $0.id.uuidString > $1.id.uuidString }
            return $0.createdAt > $1.createdAt
        }.filter { activity in
            guard let person = activity.actor?.id else { return true }
            return seen.insert(person).inserted
        }
    }
}
