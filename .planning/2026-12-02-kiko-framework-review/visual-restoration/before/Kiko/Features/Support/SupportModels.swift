import Foundation

enum SupportSource: String, Codable { case video, social }
struct SupportCursor: Codable, Hashable {
    let timestamp: String
    let id: UUID
    let source: SupportSource
    var json: [String: Any] { ["timestamp": timestamp, "id": id.uuidString, "source": source.rawValue] }
}
struct SupportReport: Decodable {
    let id: UUID
    let source: SupportSource
    let targetType: String
    let reason: String
    let details: String?
    let createdAt: String
    let status: String
    let reviewedAt: String?
    let outcome: String?
    var identity: String { source.rawValue + ":" + id.uuidString }
    enum CodingKeys: String, CodingKey { case id, source, reason, details, status, outcome; case targetType = "target_type", createdAt = "created_at", reviewedAt = "reviewed_at" }
}
struct SupportPage: Decodable {
    let items: [SupportReport]
    let nextCursor: SupportCursor?
    enum CodingKeys: String, CodingKey { case items; case nextCursor = "next_cursor" }
}
struct SupportReportEnvelope: Decodable { let report: SupportReport }
struct SupportFAQ: Decodable { let id: String; let title: String; let body: String }
struct SupportConfiguration: Decodable {
    let supportEmail: String
    let supportURL: String?
    let faqs: [SupportFAQ]
    enum CodingKeys: String, CodingKey { case supportEmail = "support_email", supportURL = "support_url", faqs }
    var valid: Bool { Self.mailURL(supportEmail) != nil && (supportURL == nil || Self.website(supportURL!) != nil) && !faqs.isEmpty && faqs.count <= 30 && Set(faqs.map(\.id)).count == faqs.count && faqs.allSatisfy { !$0.id.isEmpty && !$0.title.isEmpty && !$0.body.isEmpty && $0.title.count <= 200 && $0.body.count <= 6000 } }
    static func mailURL(_ email: String) -> URL? {
        guard email.count <= 254, !email.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.union(.controlCharacters).contains($0) }), email.range(of: "^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$", options: .regularExpression) != nil else { return nil }
        var c = URLComponents(); c.scheme = "mailto"; c.path = email; c.queryItems = [URLQueryItem(name: "subject", value: "Kiko Support")]; return c.url
    }
    static func website(_ value: String) -> URL? {
        guard let c = URLComponents(string: value), c.scheme == "https", let host = c.host, !host.isEmpty, c.user == nil, c.password == nil, !value.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.union(.controlCharacters).contains($0) }) else { return nil }; return c.url
    }
}
