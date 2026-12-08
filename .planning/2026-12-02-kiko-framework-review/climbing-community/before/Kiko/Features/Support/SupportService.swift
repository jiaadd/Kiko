import Foundation

@MainActor
protocol SupportServing: AnyObject {
    func bootstrap() async throws -> SupportConfiguration
    func reports(cursor: SupportCursor?) async throws -> SupportPage
    func report(id: UUID, source: SupportSource) async throws -> SupportReport
}
@MainActor
final class SupportService: SupportServing {
    private let transport: APITransport
    private let account: AccountStore
    let userID: UUID
    private var ended = false
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) { transport = APITransport(configuration: configuration); self.account = account; self.userID = userID }
    var active: Bool { guard !ended, case .signedIn(let profile) = account.state else { return false }; return profile.id == userID }
    func end() { ended = true }
    private func call<T: Decodable>(_ action: String, fields: [String: Any] = [:]) async throws -> T {
        guard active else { throw AccountError.superseded }; var body = fields; body["action"] = action
        let result: T = try await account.authorized { token in
            try Task.checkCancellation(); guard self.active else { throw AccountError.superseded }
            return try await self.transport.request("functions/v1/support", body: body, token: token)
        }
        try Task.checkCancellation(); guard active else { throw AccountError.superseded }; return result
    }
    func bootstrap() async throws -> SupportConfiguration {
        let value: SupportConfiguration = try await call("bootstrap")
        guard value.valid else { throw AccountError.invalidResponse }; return value
    }
    func reports(cursor: SupportCursor?) async throws -> SupportPage {
        var fields: [String: Any] = ["limit": 20]; if let cursor { fields["cursor"] = cursor.json }; return try await call("reports", fields: fields)
    }
    func report(id: UUID, source: SupportSource) async throws -> SupportReport {
        let value: SupportReportEnvelope = try await call("report", fields: ["id": id.uuidString, "source": source.rawValue]); guard value.report.id == id, value.report.source == source else { throw AccountError.invalidResponse }; return value.report
    }
}
