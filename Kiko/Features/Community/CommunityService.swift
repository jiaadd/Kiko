import Foundation

@MainActor
final class CommunityService {
    private let transport: APITransport
    private let account: AccountStore
    let support: SupportService?
    init(configuration: AppConfiguration, account: AccountStore, support: SupportService? = nil) {
        self.support = support
        transport = APITransport(configuration: configuration)
        self.account = account
    }

    func call<T: Decodable>(_ action: String, fields: [String: Any] = [:]) async throws -> T {
        var body = fields
        body["action"] = action
        return try await account.authorized { token in
            try await self.transport.request("functions/v1/community", body: body, token: token)
        }
    }

    func detail(_ id: UUID) async throws -> CommunityVideo {
        let envelope: VideoEnvelope = try await call("detail", fields: ["id": id.uuidString])
        return envelope.video
    }
    func destinations() async throws -> [TravelDestination] { let page: DestinationPage = try await call("destinations"); return page.items }
    func set(_ action: String, id: UUID, value: Bool) async throws -> CommunityVideo {
        let result: VideoEnvelope = try await call(action, fields: ["id": id.uuidString, "value": value]); return result.video
    }
    func follow(_ authorID: UUID, value: Bool) async throws -> Bool {
        let result: FollowResult = try await call("follow", fields: ["author_id": authorID.uuidString, "value": value]); return result.following
    }
    func block(_ authorID: UUID) async throws { let _: CommunityOK = try await call("block", fields: ["author_id": authorID.uuidString, "value": true]) }
    func delete(_ id: UUID) async throws { let _: CommunityOK = try await call("delete_video", fields: ["id": id.uuidString]) }
    func edit(_ id: UUID, caption: String) async throws -> CommunityVideo {
        let result: VideoEnvelope = try await call("edit_caption", fields: ["id": id.uuidString, "caption": try CommunityValidation.caption(caption)]); return result.video
    }
}
