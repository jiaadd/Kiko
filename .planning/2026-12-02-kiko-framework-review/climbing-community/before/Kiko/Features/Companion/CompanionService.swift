import Foundation

@MainActor
final class CompanionService {
    private let account: AccountStore
    private let transport: APITransport
    let userID: UUID
    init(configuration: AppConfiguration, account: AccountStore, userID: UUID) {
        self.account = account; self.userID = userID
        transport = APITransport(configuration: configuration, requestTimeout: 115, resourceTimeout: 125)
    }
    func call<T: Decodable>(_ action: String, _ fields: [String: Any] = [:]) async throws -> T {
        var body = fields; body["action"] = action
        do {
            return try await account.authorized { token in
                try Task.checkCancellation()
                guard case .signedIn(let p) = self.account.state, p.id == self.userID else { throw CancellationError() }
                let data = try await self.transport.send("functions/v1/companion", body: body, token: token)
                try Task.checkCancellation()
                guard case .signedIn(let p) = self.account.state, p.id == self.userID else { throw CancellationError() }
                let decoder = JSONDecoder(); decoder.keyDecodingStrategy = .convertFromSnakeCase
                return try decoder.decode(T.self, from: data)
            }
        } catch is CancellationError { throw CancellationError() }
        catch { throw CompanionFailure.code(CompanionFailure.symbolic(error)) }
    }
    func bootstrap() async throws -> CompanionBootstrap { try await call("bootstrap") }
    func preferences(_ changes: [String: Any]) async throws -> CompanionSettings {
        let value: CompanionSettingsResult = try await call("preferences", ["changes": changes]); return value.settings
    }
    func upload(_ data: Data, to url: URL) async throws {
        guard url.scheme == "https", data.count <= 5_242_880 else { throw CompanionFailure.code("invalid_audio") }
        let options = URLSessionConfiguration.ephemeral; options.urlCache = nil; options.httpCookieStorage = nil
        let session = URLSession(configuration: options); defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "PUT"; request.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        let (_, response) = try await session.upload(for: request, from: data)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw CompanionFailure.code("invalid_audio") }
    }
}
