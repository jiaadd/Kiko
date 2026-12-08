import Foundation

struct TripDraft: Codable, Equatable {
    enum Style: String, Codable, CaseIterable { case relaxed, culture, food, adventure }
    let destination: String
    let days: Int
    let budgetUSD: Int
    let style: Style
    let preferences: String
    enum CodingKeys: String, CodingKey { case destination, days, style, preferences; case budgetUSD = "budget_usd" }
    var normalized: TripDraft { .init(destination: destination.trimmingCharacters(in: .whitespacesAndNewlines), days: days, budgetUSD: budgetUSD, style: style, preferences: preferences.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var isValid: Bool {
        let value = normalized
        return (2...80).contains(value.destination.unicodeScalars.count) && (1...7).contains(days) && (1...100_000).contains(budgetUSD) && value.preferences.unicodeScalars.count <= 500 && !destination.contains("\0") && !preferences.contains("\0")
    }
}
struct TripDocument: Codable, Equatable {
    struct Day: Codable, Equatable {
        let day: Int
        var morning: String
        var afternoon: String
        var evening: String
        var transport: String
    }
    struct PackingItem: Codable, Equatable { let id: String; var text: String; var packed: Bool }
    var title: String
    var budgetSummary: String
    var days: [Day]
    var packing: [PackingItem]
    enum CodingKeys: String, CodingKey { case title, days, packing; case budgetSummary = "budget_summary" }
    func isValid(dayCount: Int) -> Bool {
        func text(_ value: String, _ bounds: ClosedRange<Int>) -> Bool {
            bounds.contains(value.unicodeScalars.count) && !value.contains("\0") && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard text(title, 1...100), text(budgetSummary, 1...1000), (1...7).contains(dayCount), days.count == dayCount, (1...20).contains(packing.count) else { return false }
        for (index, day) in days.enumerated() {
            guard day.day == index + 1, [day.morning, day.afternoon, day.evening, day.transport].allSatisfy({ text($0, 3...600) }) else { return false }
        }
        var ids: Set<String> = []
        for item in packing {
            guard (1...20).contains(Int(item.id.dropFirst(5)) ?? 0), item.id.hasPrefix("item-"), item.id == "item-\(Int(item.id.dropFirst(5)) ?? 0)", ids.insert(item.id).inserted, text(item.text, 1...160) else { return false }
        }
        guard let bytes = try? JSONEncoder().encode(self), bytes.count <= 24576 else { return false }
        return true
    }
}
struct TripValue: Decodable, AIIdentifiable {
    let id: UUID
    let destination: String
    let dayCount: Int
    let document: TripDocument
    let revision: Int
    let createdAt: String
    let updatedAt: String
    enum CodingKeys: String, CodingKey { case id, destination, document, revision; case dayCount = "day_count", createdAt = "created_at", updatedAt = "updated_at" }
}
struct TripSummary: Decodable, AIIdentifiable {
    let id: UUID
    let title: String
    let destination: String
    let dayCount: Int
    let createdAt: String
    enum CodingKeys: String, CodingKey { case id, title, destination; case dayCount = "day_count", createdAt = "created_at" }
}
struct TripRequest: Decodable {
    enum Status: String, Decodable { case pending, completed, failed }
    let requestID: UUID
    let status: Status
    let errorCode: String?
    let tripID: UUID?
    let draft: TripDraft?
    let createdAt: String
    let deleted: Bool
    enum CodingKeys: String, CodingKey { case status, draft, deleted; case requestID = "request_id", errorCode = "error_code", tripID = "trip_id", createdAt = "created_at" }
}
struct TripBootstrap: Decodable {
    var wallet: CommunityWallet
    let price: Int
    let provider: String
    let providerReady: Bool
    let consentVersion: String
    var consentAccepted: Bool
    let pendingRequest: TripRequest?
    var supportsSharingConsent: Bool { provider == "SiliconFlow" && consentVersion == "siliconflow-v1" && price == 20 }
    enum CodingKeys: String, CodingKey { case wallet, price, provider; case providerReady = "provider_ready", consentVersion = "consent_version", consentAccepted = "consent_accepted", pendingRequest = "pending_request" }
}
struct TripResult: Decodable { let request: TripRequest; let wallet: CommunityWallet }
struct TripSubmission: Equatable { let id: UUID; let draft: TripDraft }
struct TripEdit: Equatable { let operationID: UUID; let tripID: UUID; let revision: Int; let document: TripDocument }
struct TripServiceError: Error, LocalizedError {
    let code: String
    static func code(_ error: Error) -> String {
        if let value = error as? TripServiceError { return value.code }
        if let value = error as? AccountError {
            if case .server(let code, _, _) = value { return code }
            if value == .sessionExpired { return "invalid_session" }
        }
        return "trip_unavailable"
    }
    var errorDescription: String? {
        switch code {
        case "invalid_request": return "Check the city, 1–7 days, whole-dollar budget and trip details."
        case "insufficient_diamonds": return "You need 20 available Diamonds to create a trip."
        case "consent_required": return "Allow sharing your trip details with SiliconFlow before generating."
        case "provider_changed": return "AI sharing details changed. Refresh or update Kiko before generating. Saved trips are still readable."
        case "provider_unavailable": return "Trip generation is temporarily unavailable. Saved trips are still readable."
        case "generation_failed", "request_expired", "save_uncertain": return "No trip was saved. Your 20-Diamond reservation was released; refund debt is repaid first."
        case "revision_conflict": return "This trip changed on another device. Reload the latest version before editing."
        case "edit_conflict": return "This edit has different saved details. Reload the trip before editing."
        case "request_in_progress": return "Another trip is being generated. Refresh to recover its status."
        case "request_conflict": return "This request has different saved details. Check its status before continuing."
        case "not_found": return "This trip or request is unavailable."
        case "invalid_session": return "Your session expired. Please log in again."
        default: return "We couldn't confirm the result. Check status or retry the original request before starting another."
        }
    }
}
