import Foundation

struct CompanionSettings: Decodable {
    let ageState: Bool?
    let consentVersion: String?
    let roleId: String?
    let displayName: String
    let timeZone: String
    let appearance: String
    let personality: [String: Double]
    let memoryEnabled: Bool
    let contextVersion: Int
    let memoryVersion: Int
    var canChat: Bool { ageState == true && consentVersion == "companion-v1" && roleId != nil }
}
struct CompanionRole: Decodable {
    let id: String, name: String, description: String, heroAsset: String
    let age: Int
    let tags: [String]
}
struct CompanionBalance: Decodable { let available: Int, reserved: Int; let refundDebt: Int? }
struct CompanionBootstrap: Decodable {
    let settings: CompanionSettings
    let roles: [CompanionRole]
    let wallet: CompanionBalance
    let pending: CompanionRequest?
    let ready: Bool
}
struct CompanionRequest: Decodable {
    let id: UUID, conversationId: UUID
    let status: String, question: String
    let answer: String?, error: String?
}
struct CompanionResult: Decodable { let request: CompanionRequest; let wallet: CompanionBalance }
struct CompanionConversation: Decodable { let id: UUID; let title: String; let createdAt: String }
struct CompanionEntry: Decodable {
    let id: UUID, conversationId: UUID
    let kind: String, roleId: String, createdAt: String
    let question: String?, answer: String?, audioUrl: URL?, audioDuration: Double?
    let photo: CompanionPhoto?
}
struct CompanionPhoto: Decodable {
    let id: UUID
    let roleId: String, title: String, previewAsset: String
    let tags: [String: String]
    let unlocked: Bool
    let url: URL?
    var tagLine: String { ["wearing", "where", "when", "mood", "hair"].compactMap { tags[$0] }.joined(separator: " · ") }
}
struct CompanionOffer: Decodable { let id: UUID; let count: Int, price: Int; let expiresAt: String; let photos: [CompanionPhoto] }
struct CompanionMemory: Decodable { let id: UUID; let body: String; let createdAt: String }
struct CompanionItems<T: Decodable>: Decodable { let items: [T] }
struct CompanionSettingsResult: Decodable { let settings: CompanionSettings }
struct CompanionPhotoResult: Decodable { let photo: CompanionPhoto }
struct CompanionPurchaseResult: Decodable { let items: [CompanionPhoto]; let wallet: CompanionBalance; let charged: Int }
struct CompanionAcknowledgement: Decodable { let ok: Bool? }
struct CompanionAudioUpload: Decodable { let path: String; let uploadUrl: URL }
struct CompanionSubmission {
    let id: UUID, conversationID: UUID
    let question: String
    let audioPath: String?, audioDuration: Double?
    var fields: [String: Any] {
        var value: [String: Any] = ["request_id": id.uuidString, "conversation_id": conversationID.uuidString, "question": question]
        if let audioPath, let audioDuration { value["audio_path"] = audioPath; value["audio_duration"] = audioDuration }
        return value
    }
}
enum CompanionFailure: LocalizedError {
    case code(String)
    var errorDescription: String? {
        switch self {
        case .code(let code):
            switch code {
            case "insufficient_diamonds": return "You need more available Diamonds. Open Diamonds Store to top up."
            case "age_required": return "Kiko companions are available to adults aged 18 and over."
            case "consent_required": return "Review AI data sharing in Privacy & Data to continue."
            case "role_required": return "Choose your companion to continue."
            case "quote_changed": return "These photos have changed or the offer expired. Refresh to see a new offer."
            case "request_in_progress": return "A reply is already in progress. Check its status before sending another message."
            case "not_found": return "This item is no longer available. Please refresh."
            case "invalid_audio": return "The recording could not be confirmed. Please record again or send text."
            case "provider_unavailable": return "Replies are temporarily unavailable. Please try again later."
            case "generation_failed", "request_expired", "context_changed", "save_uncertain": return "No reply was completed and no Diamonds were charged. You can try a new message."
            case "rate_limited": return "Please take a short break before sending more messages."
            case "invalid_session": return "Your session has expired. Please log in again."
            default: return "We couldn't confirm the result. Check its status or try again."
            }
        }
    }
    static func symbolic(_ error: Error) -> String {
        if case AccountError.server(let code, _, _) = error { return code }
        if case CompanionFailure.code(let code) = error { return code }
        return "companion_unavailable"
    }
}

struct CompanionConversationPage: Decodable { let items: [CompanionConversation]; let nextBefore: UUID? }
struct CompanionHistoryPage: Decodable { let items: [CompanionEntry]; let conversation: CompanionConversation }
struct CompanionAudioPlayback: Decodable { let audioUrl: URL?; let audioDuration: Double? }
struct CompanionPhotoPurchase {
    let id: UUID, photoID: UUID
    let conversationID: UUID?
    var fields: [String: Any] {
        var value: [String: Any] = ["request_id": id.uuidString, "photo_id": photoID.uuidString]
        if let conversationID { value["conversation_id"] = conversationID.uuidString }; return value
    }
}
enum CompanionNavigationDecision {
    static func requiresEntryRouting(initial: Bool, hasRole: Bool, hasChatRoot: Bool) -> Bool { initial || !hasRole || !hasChatRoot }
}

struct CompanionPhotoPurchaseStore {
    private var pending: [UUID: CompanionPhotoPurchase] = [:]
    mutating func request(photoID: UUID, conversationID: UUID?) -> CompanionPhotoPurchase {
        if let value = pending[photoID] { return value }
        let value = CompanionPhotoPurchase(id: UUID(), photoID: photoID, conversationID: conversationID); pending[photoID] = value; return value
    }
    mutating func remove(photoID: UUID) { pending[photoID] = nil }
}
