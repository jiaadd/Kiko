import Foundation

struct ClimbTopic: Decodable, Identifiable {
    let id: String; let title: String; let artwork: String; let postCount: Int
    enum CodingKeys: String, CodingKey { case id, title, artwork; case postCount = "post_count" }
}
struct ClimbLesson: Decodable, Identifiable {
    let id: String; let category: String; let title: String; let summary: String; let body: String; let artwork: String
    let videoURL: URL; let posterURL: URL?; let durationSeconds: Int; let credit: String; let sourceURL: URL; let licenseURL: URL
    let completed: Bool; let resumePosition: Int; let views: Int
    enum CodingKeys: String, CodingKey { case id, category, title, summary, body, artwork, credit, completed, views; case videoURL = "video_url", posterURL = "poster_url", durationSeconds = "duration_seconds", sourceURL = "source_url", licenseURL = "license_url", resumePosition = "resume_position" }
    var durationLabel: String { String(format: "%d:%02d", durationSeconds / 60, durationSeconds % 60) }
}
struct ClimbCatalog: Decodable { let topics: [ClimbTopic]; let lessons: [ClimbLesson] }
struct ClimbAchievement: Decodable, Identifiable { let id: String; let title: String; let description: String; let earned: Bool; let progress: Int; let target: Int }
struct ClimbSummary: Decodable {
    let climbs: Int; let fans: Int; let following: Int; let friends: Int; let lessonsCompleted: Int?; let age: Int?; let achievements: [ClimbAchievement]
    enum CodingKeys: String, CodingKey { case climbs, fans, following, friends, age, achievements; case lessonsCompleted = "lessons_completed" }
}
struct ClimbProgress: Decodable { let completed: Bool; let position: Int; let sessionID: UUID; enum CodingKeys: String, CodingKey { case completed, position; case sessionID = "session_id" } }

@MainActor
final class ClimbService {
    let community: CommunityService
    init(community: CommunityService) { self.community = community }
    func catalog() async throws -> ClimbCatalog { try await community.call("climb_catalog") }
    func summary(_ person: UUID? = nil) async throws -> ClimbSummary { try await community.call("climb_summary", fields: person.map { ["author_id": $0.uuidString] } ?? [:]) }
    func updateAge(_ age: Int?) async throws -> ClimbSummary { try await community.call("climb_profile", fields: ["age": age.map { $0 as Any } ?? NSNull()]) }
    func page(source: String = "feed", topic: String? = nil, author: UUID? = nil, following: Bool = false, cursor: PageCursor? = nil) async throws -> VideoPage {
        var fields: [String: Any] = ["source": source, "limit": 20, "following": following]
        if let topic { fields["topic_id"] = topic }; if let author { fields["author_id"] = author.uuidString }; if let cursor { fields["cursor"] = cursor.json }
        return try await community.call("climb_feed", fields: fields)
    }
    func begin(_ lesson: String, session: UUID) async throws -> ClimbProgress { try await community.call("climb_progress_start", fields: ["lesson_id": lesson, "session_id": session.uuidString]) }
    func checkpoint(_ lesson: String, session: UUID, position: Int) async throws -> ClimbProgress { try await community.call("climb_progress", fields: ["lesson_id": lesson, "session_id": session.uuidString, "position": position]) }
}

/// Cursor metadata only. A screen retains the current server page, never prior post images.
struct ClimbPageWindow {
    private(set) var index = 0
    private var starts: [PageCursor?] = [nil]
    var hasPrevious: Bool { index > 0 }
    var currentStart: PageCursor? { starts[index] }
    var previousStart: PageCursor? { hasPrevious ? starts[index - 1] : nil }
    mutating func reset() { index = 0; starts = [nil] }
    mutating func advance(to cursor: PageCursor) { starts = Array(starts.prefix(index + 1)); starts.append(cursor); index += 1 }
    mutating func retreat() { if hasPrevious { index -= 1 } }
}
