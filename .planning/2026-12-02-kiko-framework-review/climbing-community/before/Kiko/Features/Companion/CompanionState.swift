import Foundation

/// In-memory view state only. Requests and purchases are authoritative on the server.
@MainActor
final class CompanionState {
    let service: CompanionService
    private(set) var settings: CompanionSettings?
    private(set) var roles: [CompanionRole] = []
    private(set) var wallet: CompanionBalance?
    private(set) var conversation: CompanionConversation?
    private(set) var entries: [CompanionEntry] = []
    private(set) var pending: CompanionRequest?
    private(set) var unresolved: CompanionSubmission?
    private(set) var ended = false
    private(set) var generation = 0
    private var chatRevision = 0
    var onChange: (() -> Void)?
    var onSettings: ((CompanionSettings) -> Void)?
    var role: CompanionRole? { roles.first { $0.id == settings?.roleId } }
    init(service: CompanionService) { self.service = service }
    func accept(_ value: CompanionBootstrap) {
        guard !ended else { return }; settings = value.settings; roles = value.roles; wallet = value.wallet; pending = value.pending
        onSettings?(value.settings); onChange?()
    }
    func save(_ changes: [String: Any]) async throws {
        let epoch = generation; let value = try await service.preferences(changes)
        guard !ended, generation == epoch else { throw CancellationError() }
        settings = value; onSettings?(value); onChange?()
    }
    func acceptSettings(_ value: CompanionSettings) { guard !ended else { return }; settings = value; onSettings?(value); onChange?() }
    func start() async throws {
        guard !ended else { throw CancellationError() }; let epoch = generation, revision = chatRevision
        if let pending { try await open(id: pending.conversationId); return }
        let value: CompanionItems<CompanionConversation> = try await service.call("conversations")
        guard !ended, epoch == generation, revision == chatRevision else { throw CancellationError() }
        if let first = value.items.first { conversation = first; try await refresh() }
        else { try await newChat() }
    }
    func deletedCurrentChat() { chatRevision += 1; conversation = nil; entries = []; pending = nil; unresolved = nil; onChange?() }
    func newChat() async throws {
        guard pending == nil, unresolved == nil else { throw CompanionFailure.code("request_in_progress") }
        struct Result: Decodable { let conversation: CompanionConversation }
        chatRevision += 1; let revision = chatRevision
        let epoch = generation; let value: Result = try await service.call("new_chat", ["request_id": UUID().uuidString])
        guard !ended, epoch == generation, revision == chatRevision else { throw CancellationError() }
        conversation = value.conversation; entries = []; onChange?()
    }
    func open(id: UUID) async throws {
        chatRevision += 1; let revision = chatRevision, epoch = generation
        let value: CompanionHistoryPage = try await service.call("history", ["conversation_id": id.uuidString])
        guard !ended, epoch == generation, revision == chatRevision, value.conversation.id == id else { throw CancellationError() }
        conversation = value.conversation; entries = value.items; onChange?()
    }
    func refresh(older: Bool = false) async throws {
        guard let conversation else { return }; let epoch = generation, revision = chatRevision
        var fields: [String: Any] = ["conversation_id": conversation.id.uuidString]
        if older, let first = entries.first { fields["before"] = first.id.uuidString }
        let value: CompanionItems<CompanionEntry>
        do { value = try await service.call("history", fields) }
        catch { if CompanionFailure.symbolic(error) == "not_found", !ended, epoch == generation, revision == chatRevision { deletedCurrentChat() }; throw error }
        guard !ended, epoch == generation, revision == chatRevision, self.conversation?.id == conversation.id else { throw CancellationError() }
        let existing = Set(entries.map(\.id)); entries = older ? value.items.filter { !existing.contains($0.id) } + entries : value.items; onChange?()
    }
    func send(_ question: String, id: UUID = UUID(), audioPath: String? = nil, duration: Double? = nil) async throws {
        guard unresolved == nil, pending == nil, let conversation else { throw CompanionFailure.code("request_in_progress") }
        unresolved = CompanionSubmission(id: id, conversationID: conversation.id, question: question, audioPath: audioPath, audioDuration: duration)
        onChange?(); try await resolve(resubmit: true)
    }
    func resolve(resubmit: Bool = false) async throws {
        let epoch = generation; let value: CompanionResult
        if let unresolved {
            if resubmit {
                do { value = try await service.call("submit", unresolved.fields) }
                catch {
                    let definitive = ["insufficient_diamonds", "age_required", "consent_required", "role_required", "provider_unavailable", "rate_limited", "invalid_audio", "not_found", "invalid_request"]
                    if definitive.contains(CompanionFailure.symbolic(error)), !ended, epoch == generation { self.unresolved = nil; onChange?() }; throw error
                }
            }
            else {
                do { value = try await service.call("status", ["request_id": unresolved.id.uuidString]) }
                catch { if CompanionFailure.symbolic(error) == "not_found" { try await resolve(resubmit: true); return }; throw error }
            }
        } else if let pending { value = try await service.call("status", ["request_id": pending.id.uuidString]) }
        else { return }
        guard !ended, epoch == generation else { throw CancellationError() }
        wallet = value.wallet
        if value.request.status == "pending" { pending = value.request; onChange?(); return }
        unresolved = nil; pending = nil; onChange?(); try await refresh()
        if value.request.status == "failed" { throw CompanionFailure.code(value.request.error ?? "generation_failed") }
    }
    func acceptPurchase(_ value: CompanionPurchaseResult) { guard !ended else { return }; wallet = value.wallet; onChange?() }
    func shutdown() {
        ended = true; generation += 1; settings = nil; roles = []; wallet = nil; conversation = nil; entries = []; pending = nil; unresolved = nil; onChange = nil; onSettings = nil
    }
}
