import Foundation

struct AICursor: Codable, Hashable {
    let timestamp: String
    let id: UUID
    var json: [String: Any] { ["timestamp": timestamp, "id": id.uuidString] }
}
protocol AIIdentifiable { var id: UUID { get } }
struct AIConversation: Decodable, AIIdentifiable {
    let id: UUID
    let title: String
    let createdAt: String
    enum CodingKeys: String, CodingKey { case id, title; case createdAt = "created_at" }
}
struct AIRequest: Decodable, AIIdentifiable {
    enum Status: String, Decodable { case pending, completed, failed }
    let requestID: UUID
    let conversationID: UUID
    let question: String
    let answer: String?
    let status: Status
    let errorCode: String?
    let createdAt: String
    let completedAt: String?
    var id: UUID { requestID }
    enum CodingKeys: String, CodingKey {
        case question, answer, status
        case requestID = "request_id", conversationID = "conversation_id", errorCode = "error_code", createdAt = "created_at", completedAt = "completed_at"
    }
}
struct AIPage<Item: Decodable>: Decodable {
    let items: [Item]
    let nextCursor: AICursor?
    enum CodingKeys: String, CodingKey { case items; case nextCursor = "next_cursor" }
}
/// Each reload owns a new chain. The server timestamp stays opaque, including fractional seconds.
struct AIPagination<Item: Decodable & AIIdentifiable> {
    private(set) var items: [Item] = []
    private(set) var nextCursor: AICursor?
    private(set) var cycleDetected = false
    private var seen: Set<AICursor> = []
    mutating func reset() { self = Self() }
    mutating func upsert(_ item: Item) {
        if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = item }
        else { items.insert(item, at: 0) }
    }
    mutating func merge(_ page: AIPage<Item>) {
        for item in page.items {
            if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = item }
            else { items.append(item) }
        }
        nextCursor = page.nextCursor
        if let cursor = nextCursor, !seen.insert(cursor).inserted { cycleDetected = true; nextCursor = nil }
    }
}
struct AIBootstrap: Decodable {
    var wallet: CommunityWallet
    let price: Int
    let provider: String
    let providerReady: Bool
    let consentVersion: String
    var consentAccepted: Bool
    let latestConversation: AIConversation?
    let pendingRequest: AIRequest?
    // The bundled permission text describes exactly this recipient and version.
    // Unknown or stale server terms must not authorize sharing under different text.
    var supportsSharingConsent: Bool { provider == "SiliconFlow" && consentVersion == "siliconflow-v1" }
    enum CodingKeys: String, CodingKey {
        case wallet, price, provider
        case providerReady = "provider_ready", consentVersion = "consent_version", consentAccepted = "consent_accepted", latestConversation = "latest_conversation", pendingRequest = "pending_request"
    }
}
struct AIConsent: Decodable {
    let consentAccepted: Bool
    let consentVersion: String
    enum CodingKeys: String, CodingKey { case consentAccepted = "consent_accepted", consentVersion = "consent_version" }
}
struct AIResult: Decodable { let request: AIRequest; let wallet: CommunityWallet }
struct AIUnresolved: Equatable {
    let id: UUID
    let conversationID: UUID
    let question: String
    init(id: UUID = UUID(), conversationID: UUID, question: String) { self.id = id; self.conversationID = conversationID; self.question = question }
    init(_ request: AIRequest) { self.init(id: request.requestID, conversationID: request.conversationID, question: request.question) }
}
struct AIServiceError: Error, LocalizedError {
    let code: String
    var errorDescription: String? {
        switch code {
        case "provider_unavailable": return "SiliconFlow isn't available yet. Your saved chats are still readable. No new reply was charged."
        case "provider_changed": return "AI sharing details have changed. Refresh the chat or update Kiko before sending. Your saved chats are still readable."
        case "consent_required": return "Allow sharing with SiliconFlow in China before sending a question."
        case "insufficient_diamonds": return "You need 5 available Diamonds for a saved reply. Open Recharge to add Diamonds."
        case "request_in_progress": return "Another reply is in progress. Refresh to recover its status."
        case "request_conflict": return "This request has different saved details. Check its status before continuing."
        case "not_found": return "No saved request was found. Retry the original question with the same request ID."
        case "invalid_session": return "Your session has expired. Please log in again."
        case "generation_failed": return "No reply was saved. The reservation was released; refund debt is repaid first."
        case "request_expired": return "The reply expired. The reservation was released; refund debt is repaid first."
        case "invalid_request": return "Enter a question of 1–2,000 characters."
        default: return "We couldn't confirm the result. Check status before sending again."
        }
    }
    static func code(_ error: Error) -> String {
        if let error = error as? AIServiceError { return error.code }
        if let error = error as? AccountError {
            if case .server(let code, _, _) = error { return code }
            if error == .sessionExpired { return "invalid_session" }
        }
        return "assistant_unavailable"
    }
}
