import Foundation

struct PageCursor: Codable, Equatable {
    let timestamp: String
    let id: UUID
    var json: [String: String] { ["timestamp": timestamp, "id": id.uuidString.lowercased()] }
}

struct TravelDestination: Decodable, Equatable {
    let id: String
    let countryCode: String
    let countryName: String
    let cityName: String?
    let label: String
    enum CodingKeys: String, CodingKey { case id, label; case countryCode = "country_code", countryName = "country_name", cityName = "city_name" }
}

struct CommunityAuthor: Decodable, Equatable {
    let id: UUID
    let displayName: String
    let avatarURL: String?
    enum CodingKeys: String, CodingKey { case id; case displayName = "display_name", avatarURL = "avatar_url" }
}

struct CommunityVideo: Decodable, Equatable, Identifiable {
    let id: UUID
    let available: Bool
    var caption: String?
    let author: CommunityAuthor?
    let destination: TravelDestination?
    let status: String?
    let createdAt: String?
    let publishedAt: String?
    var likeCount: Int
    var commentCount: Int
    var isLiked: Bool
    var isSaved: Bool
    var isFollowing: Bool
    let isOwner: Bool
    let coverURL: URL?
    let videoURL: URL?
    let durationSeconds: Double?
    let rejectionReason: String?
    let mediaType: String?
    let imageURLs: [URL?]
    var isPhoto: Bool { available && mediaType == "image" }

    enum CodingKeys: String, CodingKey {
        case id, available, caption, author, destination, status
        case mediaType = "media_type", imageURLs = "image_urls"
        case createdAt = "created_at", publishedAt = "published_at", likeCount = "like_count", commentCount = "comment_count"
        case isLiked = "is_liked", isSaved = "is_saved", isFollowing = "is_following", isOwner = "is_owner"
        case coverURL = "cover_url", videoURL = "video_url", durationSeconds = "duration_seconds", rejectionReason = "rejection_reason"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        available = try c.decode(Bool.self, forKey: .available)
        // Tombstones deliberately discard all identity/media, even if an upstream response contains it.
        caption = available ? try c.decodeIfPresent(String.self, forKey: .caption) : nil
        author = available ? try c.decodeIfPresent(CommunityAuthor.self, forKey: .author) : nil
        destination = available ? try c.decodeIfPresent(TravelDestination.self, forKey: .destination) : nil
        status = available ? try c.decodeIfPresent(String.self, forKey: .status) : nil
        createdAt = available ? try c.decodeIfPresent(String.self, forKey: .createdAt) : nil
        publishedAt = available ? try c.decodeIfPresent(String.self, forKey: .publishedAt) : nil
        likeCount = available ? try c.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0 : 0
        commentCount = available ? try c.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0 : 0
        isLiked = available ? try c.decodeIfPresent(Bool.self, forKey: .isLiked) ?? false : false
        isSaved = available ? try c.decodeIfPresent(Bool.self, forKey: .isSaved) ?? false : false
        isFollowing = available ? try c.decodeIfPresent(Bool.self, forKey: .isFollowing) ?? false : false
        isOwner = available ? try c.decodeIfPresent(Bool.self, forKey: .isOwner) ?? false : false
        coverURL = available ? try c.decodeIfPresent(URL.self, forKey: .coverURL) : nil
        videoURL = available ? try c.decodeIfPresent(URL.self, forKey: .videoURL) : nil
        durationSeconds = available ? try c.decodeIfPresent(Double.self, forKey: .durationSeconds) : nil
        rejectionReason = available ? try c.decodeIfPresent(String.self, forKey: .rejectionReason) : nil
        mediaType = available ? try c.decodeIfPresent(String.self, forKey: .mediaType) ?? "video" : nil
        imageURLs = available ? try c.decodeIfPresent([URL?].self, forKey: .imageURLs) ?? [] : []
    }

    var statusLabel: String? {
        switch status {
        case "draft": return "Upload not completed"
        case "pending": return "In review"
        case "rejected": return "Not approved"
        case "failed": return "Submission expired"
        case "removed": return "Removed"
        default: return nil
        }
    }
}

struct VideoPage: Decodable { let items: [CommunityVideo]; let nextCursor: PageCursor?; enum CodingKeys: String, CodingKey { case items; case nextCursor = "next_cursor" } }
struct VideoEnvelope: Decodable { let video: CommunityVideo }
struct DestinationPage: Decodable { let items: [TravelDestination] }
struct CommunityOK: Decodable { let ok: Bool }
struct FollowResult: Decodable { let following: Bool }

struct VideoComment: Decodable, Identifiable {
    let id: UUID
    let videoID: UUID
    let author: CommunityAuthor
    let body: String
    let createdAt: String
    let isOwner: Bool
    enum CodingKeys: String, CodingKey { case id, author, body; case videoID = "video_id", createdAt = "created_at", isOwner = "is_owner" }
}
struct CommentPage: Decodable { let items: [VideoComment]; let nextCursor: PageCursor?; enum CodingKeys: String, CodingKey { case items; case nextCursor = "next_cursor" } }
struct CommentEnvelope: Decodable { let comment: VideoComment }

struct CommunityWallet: Decodable {
    let available: Int
    let reserved: Int
    let claimedToday: Bool
    let nextDay: Int
    let nextReward: Int
    let reward: Int?
    var refundDebt: Int? = nil
    var serverTime: String? = nil
    var nextResetAt: String? = nil
    enum CodingKeys: String, CodingKey { case available, reserved, reward; case claimedToday = "claimed_today", nextDay = "next_day", nextReward = "next_reward", refundDebt = "refund_debt", serverTime = "server_time", nextResetAt = "next_reset_at" }
}
struct UploadTarget: Decodable { let url: URL; let method: String; let headers: [String: String] }
struct UploadPreparation: Decodable {
    let id: UUID
    let videoUpload: UploadTarget?
    let coverUpload: UploadTarget?
    let videoUploaded: Bool
    let coverUploaded: Bool
    var imageUploads: [UploadTarget?] = []
    var imageUploaded: [Bool] = []
    enum CodingKeys: String, CodingKey {
        case id
        case imageUploads = "image_uploads", imageUploaded = "image_uploaded"
        case videoUpload = "video_upload", coverUpload = "cover_upload"
        case videoUploaded = "video_uploaded", coverUploaded = "cover_uploaded"
    }
}
extension UploadPreparation {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        videoUpload = try c.decodeIfPresent(UploadTarget.self, forKey: .videoUpload)
        coverUpload = try c.decodeIfPresent(UploadTarget.self, forKey: .coverUpload)
        videoUploaded = try c.decodeIfPresent(Bool.self, forKey: .videoUploaded) ?? false
        coverUploaded = try c.decodeIfPresent(Bool.self, forKey: .coverUploaded) ?? false
        imageUploads = try c.decodeIfPresent([UploadTarget?].self, forKey: .imageUploads) ?? []
        imageUploaded = try c.decodeIfPresent([Bool].self, forKey: .imageUploaded) ?? []
    }
}
struct VideoSubmission: Decodable { let video: CommunityVideo; let wallet: CommunityWallet }

struct VideoFeedQuery: Equatable {
    var text = ""
    var countryCode: String?
    var destinationID: String?
    var following = false
    var json: [String: Any] {
        var fields: [String: Any] = ["query": text, "following": following]
        if let countryCode { fields["country_code"] = countryCode }
        if let destinationID { fields["destination_id"] = destinationID }
        return fields
    }
}

enum VideoCollectionSource: Equatable { case home, saved, mine }

enum CommunityValidation {
    static func caption(_ value: String) throws -> String {
        guard value.unicodeScalars.count <= 500 else { throw AccountError.validation("Keep your caption to 500 characters.") }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func comment(_ value: String) throws -> String {
        let body = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, body.unicodeScalars.count <= 500 else { throw AccountError.validation("Write a comment of up to 500 characters.") }
        return body
    }
    static func merge(_ current: [CommunityVideo], _ incoming: [CommunityVideo]) -> [CommunityVideo] {
        var seen = Set<UUID>()
        return (current + incoming).filter { seen.insert($0.id).inserted }
    }
}
