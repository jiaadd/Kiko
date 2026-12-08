import Foundation

@MainActor protocol TripServing: AnyObject {
    func bootstrap() async throws -> TripBootstrap
    func consent(accept: Bool, version: String) async throws -> AIConsent
    func generate(_ value: TripSubmission) async throws -> TripResult
    func status(requestID: UUID) async throws -> TripResult
    func trips(cursor: AICursor?) async throws -> AIPage<TripSummary>
    func trip(id: UUID) async throws -> TripValue
    func update(_ edit: TripEdit) async throws -> TripValue
    func delete(id: UUID) async throws
}

@MainActor final class TripService: TripServing {
    private let account: AccountStore
    private let transport: APITransport
    private let userID: UUID
    private let ai: AIService
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) {
        self.account = account; self.userID = userID
        transport = APITransport(configuration: configuration, requestTimeout: 90, resourceTimeout: 120)
        ai = AIService(configuration: configuration, account: account, userID: userID)
    }
    private func call<T: Decodable>(_ action: String, fields: [String: Any] = [:]) async throws -> T {
        var body = fields; body["action"] = action
        do {
            return try await account.authorized { token in
                try Task.checkCancellation()
                guard case .signedIn(let profile) = self.account.state, profile.id == self.userID else { throw CancellationError() }
                return try await self.transport.request("functions/v1/trip-planner", body: body, token: token)
            }
        } catch is CancellationError { throw CancellationError() }
        catch { throw TripServiceError(code: TripServiceError.code(error)) }
    }
    private func json<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) }
    func bootstrap() async throws -> TripBootstrap { try await call("bootstrap") }
    func consent(accept: Bool, version: String) async throws -> AIConsent { try await ai.consent(accept: accept, version: version) }
    func generate(_ value: TripSubmission) async throws -> TripResult { try await call("generate", fields: ["request_id": value.id.uuidString, "draft": try json(value.draft)]) }
    func status(requestID: UUID) async throws -> TripResult { try await call("status", fields: ["request_id": requestID.uuidString]) }
    func trips(cursor: AICursor?) async throws -> AIPage<TripSummary> {
        var fields: [String: Any] = ["limit": 20]; if let cursor { fields["cursor"] = cursor.json }
        return try await call("trips", fields: fields)
    }
    func trip(id: UUID) async throws -> TripValue {
        struct Envelope: Decodable { let trip: TripValue }
        let result: Envelope = try await call("trip", fields: ["trip_id": id.uuidString]); return result.trip
    }
    func update(_ edit: TripEdit) async throws -> TripValue {
        struct Envelope: Decodable { let trip: TripValue }
        let result: Envelope = try await call("update_trip", fields: ["trip_id": edit.tripID.uuidString, "operation_id": edit.operationID.uuidString, "revision": edit.revision, "document": try json(edit.document)])
        return result.trip
    }
    func delete(id: UUID) async throws {
        struct Envelope: Decodable { let ok: Bool }
        let result: Envelope = try await call("delete_trip", fields: ["trip_id": id.uuidString])
        guard result.ok else { throw AccountError.invalidResponse }
    }
}
