import Foundation

/// In-memory only. Transport and AccountStore each fence a request across identity changes.
@MainActor
final class AccountDeletionService {
    typealias Sender = ([String: Any], String) async throws -> AccountDeletionReceipt
    let userID: UUID
    private let account: AccountStore
    private let send: Sender
    private var generation = 0
    private var ended = false
    private(set) var attemptID: UUID?
    private(set) var receipt: AccountDeletionReceipt?
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) {
        self.account = account; self.userID = userID
        let transport = APITransport(configuration: configuration)
        send = { body, token in try await transport.request("functions/v1/account-deletion", body: body, token: token) }
    }
    init(account: AccountStore, userID: UUID, send: @escaping Sender) {
        self.account = account; self.userID = userID; self.send = send
    }
    private func check(_ epoch: Int) throws {
        guard !ended, epoch == generation, !Task.isCancelled,
              case .signedIn(let profile) = account.state, profile.id == userID else { throw AccountError.superseded }
    }
    func status() async throws -> AccountDeletionReceipt { try await call(["action": "status"]) }
    func submit() async throws -> AccountDeletionReceipt {
        try check(generation)
        if attemptID == nil { attemptID = UUID() }
        let result = try await call(["action": "request", "request_id": attemptID!.uuidString, "confirmation": "DELETE"])
        guard result.isAccepted else { throw AccountError.invalidResponse }
        return result
    }
    private func call(_ body: [String: Any]) async throws -> AccountDeletionReceipt {
        let epoch = generation; try check(epoch)
        do {
            let value = try await account.authorized { token in
                try self.check(epoch)
                return try await self.send(body, token)
            }
            try check(epoch)
            receipt = value
            return value
        } catch let error as AccountError {
            // APITransport intentionally does not expose deletion endpoint upstream copy.
            if case .server(let code, _, let status) = error {
                if code == "invalid_session", status == 401 { throw AccountError.sessionExpired }
                let message: String
                switch code {
                case "invalid_session": message = "Please log in again."
                case "operation_conflict": message = "This request could not be accepted. Please try again."
                case "invalid_request": message = "Check the request fields."
                default: message = "Account deletion is temporarily unavailable. Please try again."
                }
                throw AccountError.server(code: code, message: message, status: status)
            }
            throw error
        }
    }
    func suspend() { generation += 1; receipt = nil }
    func end() { suspend(); ended = true; attemptID = nil }
}
