import Foundation

struct AccountDeletionReceipt: Decodable, Equatable {
    enum Status: String, Decodable { case none, accepted, processing }
    let status: Status
    let requestID: UUID?
    let requestedAt: String?
    enum CodingKeys: String, CodingKey { case status, requestID = "request_id", requestedAt = "requested_at" }
    init(status: Status, requestID: UUID? = nil, requestedAt: String? = nil) {
        self.status = status; self.requestID = requestID; self.requestedAt = requestedAt
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        status = try values.decode(Status.self, forKey: .status)
        requestID = try values.decodeIfPresent(UUID.self, forKey: .requestID)
        requestedAt = try values.decodeIfPresent(String.self, forKey: .requestedAt)
        guard status == .none ? requestID == nil && requestedAt == nil : requestID != nil && requestedAt?.isEmpty == false else { throw AccountError.invalidResponse }
    }
    var isAccepted: Bool { status != .none && requestID != nil && requestedAt?.isEmpty == false }
}
enum AccountDeletionNotice: Equatable {
    case requested, unknown, sessionEnded
    var title: String {
        switch self {
        case .requested: return "Account deletion requested"
        case .unknown: return "Unable to confirm deletion"
        case .sessionEnded: return "Session ended"
        }
    }
    var message: String {
        if self == .sessionEnded { return "Your session has expired. Please log in again. We can't determine account deletion status from an expired session." }
        return self == .requested ? "Your account is unavailable. Private file cleanup continues in the background. Accepted requests cannot be cancelled." : "Your session has ended. We couldn't confirm whether your deletion request was accepted. Please log in again to check."
    }
}
