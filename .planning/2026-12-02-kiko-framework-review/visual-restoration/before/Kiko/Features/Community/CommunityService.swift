import Foundation

@MainActor
protocol VideoPageServing {
    func page(source: VideoCollectionSource, query: VideoFeedQuery, cursor: PageCursor?) async throws -> VideoPage
}

@MainActor
final class CommunityService: VideoPageServing {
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

    func page(source: VideoCollectionSource, query: VideoFeedQuery, cursor: PageCursor?) async throws -> VideoPage {
        var fields = source == .home ? query.json : [:]
        fields["limit"] = 20
        if let cursor { fields["cursor"] = cursor.json }
        let action: String = source == .home ? "feed" : source == .mine ? "mine" : "saved"
        return try await call(action, fields: fields)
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
    func wallet() async throws -> CommunityWallet { try await call("wallet") }
    func checkin() async throws -> CommunityWallet { try await call("checkin") }
}

@MainActor
final class VideoFeedModel {
    private let service: any VideoPageServing
    let source: VideoCollectionSource
    var query = VideoFeedQuery()
    private(set) var items: [CommunityVideo] = []
    private(set) var loading = false
    private(set) var error: Error?
    private var cursor: PageCursor?
    private var hasLoaded = false
    private var generation = 0
    private var loadedAt = Date.distantPast
    private var operation: Task<Void, Never>?
    private var activeResetQuery: VideoFeedQuery?
    var onChange: (() -> Void)?
    var canLoadMore: Bool { cursor != nil }
    var activeRequest: Task<Void, Never>? { operation }

    init(service: any VideoPageServing, source: VideoCollectionSource) { self.service = service; self.source = source }
    func reload() {
        // Coalesce only a still-running request for the same first page.
        if loading, activeResetQuery == query { return }
        cancel()
        items = []; cursor = nil; hasLoaded = false
        fetch(reset: true)
    }
    func loadMore() { guard hasLoaded, cursor != nil, !loading else { return }; fetch(reset: false) }
    func refreshExpiredMedia() {
        guard !loading, Date().timeIntervalSince(loadedAt) > 45 else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.loading, Date().timeIntervalSince(self.loadedAt) > 45 else { return }
            self.reload()
        }
    }
    func cancel() { generation += 1; operation?.cancel(); operation = nil; activeResetQuery = nil; loading = false }
    func clear() { cancel(); items = []; cursor = nil; error = nil; onChange?() }

    private func fetch(reset: Bool) {
        guard !loading else { return }
        let value = generation
        let query = query
        let cursor = reset ? nil : cursor
        // Appending a page must not extend earlier pages' 60-second media signatures.
        if reset { loadedAt = Date() }
        loading = true; activeResetQuery = reset ? query : nil; error = nil; onChange?()
        operation = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.service.page(source: self.source, query: query, cursor: cursor)
                guard value == self.generation, !Task.isCancelled else { return }
                self.items = CommunityValidation.merge(reset ? [] : self.items, page.items)
                self.cursor = page.nextCursor; self.hasLoaded = true
            } catch {
                guard value == self.generation, !Task.isCancelled else { return }
                self.error = error
            }
            self.loading = false; self.activeResetQuery = nil; self.operation = nil; self.onChange?()
        }
    }
}
