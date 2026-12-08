import Foundation

/// Account-owned, memory-only business state. No disk cache or automatic new paid request.
@MainActor
final class AIConversationState {
    let service: AIServing
    private(set) var snapshot: AIBootstrap?
    private(set) var conversation: AIConversation?
    private var pages = AIPagination<AIRequest>()
    var requests: [AIRequest] { Array(pages.items.reversed()) }
    var nextCursor: AICursor? { pages.nextCursor }
    private(set) var unresolved: AIUnresolved?
    private var primaryNotFound = false
    private var additionalPending: [AIUnresolved] = []
    var pendingRequests: [AIUnresolved] { (unresolved.map { [$0] } ?? []) + additionalPending }
    var canRetryUnknown: Bool { primaryNotFound && additionalPending.isEmpty && snapshot?.supportsSharingConsent == true && snapshot?.providerReady == true && snapshot?.consentAccepted == true }
    var hasUnresolvedCreation: Bool { creationID != nil }
    private(set) var busy = false
    private(set) var ended = false
    private(set) var message: String?
    private(set) var needsDiamonds = false
    var draft = ""
    var onChange: (() -> Void)?
    // Completion signal includes discarded generations so race regressions don't depend on scheduling.
    var onOperationFinished: (() -> Void)?
    var pollLimit = 3
    private var epoch = 0
    private var task: Task<Void, Never>?
    private var creationID: UUID?
    private var selectedConversation: AIConversation?
    init(service: AIServing) { self.service = service }
    var canSend: Bool { !ended && !busy && unresolved == nil && additionalPending.isEmpty && creationID == nil && snapshot?.supportsSharingConsent == true && snapshot?.providerReady == true && snapshot?.consentAccepted == true }
    private func valid(_ generation: Int) -> Bool { !ended && epoch == generation && !Task.isCancelled }
    private func check(_ generation: Int) throws { if !valid(generation) { throw CancellationError() } }
    private func run(_ operation: @escaping (Int) async throws -> Void) {
        guard !ended, !busy else { return }
        busy = true; message = nil; needsDiamonds = false; epoch += 1; let generation = epoch; onChange?()
        task = Task { [weak self] in
            guard let self else { return }
            do { try await operation(generation) }
            catch { if self.valid(generation) { self.show(error) } }
            if self.valid(generation) { self.busy = false; self.task = nil; self.onChange?() }
            self.onOperationFinished?()
        }
    }
    private func show(_ error: Error) {
        let code = AIServiceError.code(error)
        needsDiamonds = code == "insufficient_diamonds"
        message = creationID != nil ? "We couldn't confirm the new chat. Refresh for free to recover it before sending." : AIServiceError(code: code).localizedDescription
    }
    func refresh() {
        run { [self] generation in
            let boot = try await service.bootstrap(); try check(generation); snapshot = boot
            let hadOriginal = unresolved != nil
            if let pending = boot.pendingRequest { rememberPending(pending) }
            // Resolve a lost creation response using its original free idempotency key.
            // A bootstrap conversation alone does not establish which key produced it.
            var recoveredCreation: AIConversation?
            if let creationID {
                let value = try await service.create(requestID: creationID); try check(generation)
                self.creationID = nil; recoveredCreation = value; selectedConversation = value
            }
            if let pending = boot.pendingRequest {
                if !hadOriginal {
                    conversation = boot.latestConversation?.id == pending.conversationID ? boot.latestConversation : AIConversation(id: pending.conversationID, title: "Chat in progress", createdAt: pending.createdAt)
                    pages.reset(); pages.upsert(pending)
                } else if conversation?.id == pending.conversationID { pages.upsert(pending) }
            } else if unresolved == nil {
                conversation = recoveredCreation ?? selectedConversation ?? boot.latestConversation
            }
            if let unresolved {
                // A local uncertain submit is never replaced by bootstrap's newer empty conversation.
                if conversation == nil { conversation = AIConversation(id: unresolved.conversationID, title: "Recovering chat", createdAt: "") }
                try await recover(generation)
            }
            if let conversation {
                let page = try await service.history(conversationID: conversation.id, cursor: nil); try check(generation)
                pages.reset(); pages.merge(page); reconcileHistory()
                if let unresolved, !pages.items.contains(where: { $0.id == unresolved.id }) {
                    message = "A reply is still unconfirmed. Check status before starting another question."
                }
            }
            if !boot.supportsSharingConsent && message == nil { message = AIServiceError(code: "provider_changed").localizedDescription }
            else if !boot.providerReady && message == nil { message = AIServiceError(code: "provider_unavailable").localizedDescription }
        }
    }
    func loadOlder() {
        guard let conversation, let cursor = pages.nextCursor else { return }
        run { [self] generation in
            let page = try await service.history(conversationID: conversation.id, cursor: cursor); try check(generation)
            pages.merge(page); reconcileHistory()
            if pages.cycleDetected { message = "History pagination stopped. Refresh to reload." }
        }
    }
    private func rememberPending(_ request: AIRequest) {
        let value = AIUnresolved(request)
        guard !pendingRequests.contains(where: { $0.id == value.id }) else { return }
        if unresolved == nil { unresolved = value; primaryNotFound = false }
        else { additionalPending.append(value) }
    }
    private func retire(_ id: UUID) {
        if unresolved?.id == id {
            unresolved = additionalPending.isEmpty ? nil : additionalPending.removeFirst()
            primaryNotFound = false
        } else { additionalPending.removeAll { $0.id == id } }
    }
    private func reconcileHistory() {
        for pending in pendingRequests {
            guard let saved = pages.items.first(where: { $0.id == pending.id }),
                  saved.conversationID == pending.conversationID, saved.question == pending.question else { continue }
            if unresolved?.id == pending.id { primaryNotFound = false }
            if saved.status != .pending {
                retire(pending.id)
                message = saved.status == .failed ? AIServiceError(code: saved.errorCode ?? "generation_failed").localizedDescription : nil
            }
        }
    }
    func open(_ value: AIConversation) {
        guard !ended, !busy else { return }
        guard unresolved == nil, creationID == nil else { message = "Refresh to resolve the current request before changing chats."; onChange?(); return }
        selectedConversation = value; conversation = value; pages.reset(); draft = ""; refresh()
    }
    func newChat() {
        guard !ended, !busy else { return }
        guard unresolved == nil else { message = "Check the current reply's status before starting a new chat."; onChange?(); return }
        run { [self] generation in
            let id = creationID ?? UUID(); creationID = id
            let value = try await service.create(requestID: id); try check(generation)
            creationID = nil; selectedConversation = value; conversation = value; pages.reset(); draft = ""
        }
    }
    func send(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, question.count <= 2_000 else { message = AIServiceError(code: "invalid_request").localizedDescription; onChange?(); return }
        guard canSend else { return }
        run { [self] generation in
            if conversation == nil {
                let id = creationID ?? UUID(); creationID = id
                let value = try await service.create(requestID: id); try check(generation)
                creationID = nil; conversation = value; selectedConversation = value
            }
            guard let conversation else { return }
            let pending = AIUnresolved(conversationID: conversation.id, question: question)
            unresolved = pending; primaryNotFound = false; draft = ""; onChange?()
            try await performSubmit(pending, generation: generation)
        }
    }
    private func performSubmit(_ value: AIUnresolved, generation: Int) async throws {
        do {
            let result = try await service.submit(value); try check(generation); apply(result)
            if unresolved != nil { try await recover(generation) }
        } catch {
            try check(generation)
            let code = AIServiceError.code(error)
            // Definite rejections made no new request. Uncertain errors keep the immutable payload.
            if ["insufficient_diamonds", "consent_required", "provider_unavailable", "invalid_request", "request_in_progress"].contains(code) {
                unresolved = nil; draft = value.question
                if code == "consent_required" { snapshot?.consentAccepted = false }
                show(error)
                if code == "request_in_progress" {
                    let boot = try await service.bootstrap(); try check(generation); snapshot = boot
                    if let pending = boot.pendingRequest {
                        unresolved = AIUnresolved(pending); conversation = AIConversation(id: pending.conversationID, title: "Chat in progress", createdAt: pending.createdAt)
                        pages.reset(); pages.upsert(pending); try await recover(generation)
                    }
                }
            } else {
                try await recover(generation)
            }
        }
    }
    private func apply(_ result: AIResult) {
        guard let pending = pendingRequests.first(where: { $0.id == result.request.requestID }),
              result.request.conversationID == pending.conversationID, result.request.question == pending.question else {
            message = "The saved response couldn't be matched. Check status again."; return
        }
        if unresolved?.id == pending.id { primaryNotFound = false }
        snapshot?.wallet = result.wallet
        // Other-device recovery must not mix B's turn into A's conversation history.
        if conversation?.id == result.request.conversationID { pages.upsert(result.request) }
        if result.request.status != .pending {
            retire(pending.id)
            if result.request.status == .failed { message = AIServiceError(code: result.request.errorCode ?? "generation_failed").localizedDescription }
            else if conversation?.id != result.request.conversationID { message = "A reply in another chat is ready. Open History to read it for free." }
        }
    }
    private func recover(_ generation: Int) async throws {
        for attempt in 0..<max(1, pollLimit) {
            let targets = pendingRequests
            guard !targets.isEmpty else { return }
            var hadError = false
            for pending in targets {
                do {
                    let result = try await service.status(requestID: pending.id); try check(generation); apply(result)
                } catch {
                    try check(generation); hadError = true
                    if unresolved?.id == pending.id { primaryNotFound = AIServiceError.code(error) == "not_found" }
                    show(error)
                }
            }
            if unresolved == nil || hadError { return }
            if attempt + 1 < max(1, pollLimit) { try await Task.sleep(nanoseconds: 2_000_000_000); try check(generation) }
        }
        message = "A reply is still unconfirmed or in progress. Check status for free. Don't send it again."
    }
    func checkStatus() { guard unresolved != nil else { return }; run { [self] generation in try await recover(generation) } }
    func retryUnknown() {
        guard canRetryUnknown, let unresolved else { return }
        run { [self] generation in primaryNotFound = false; try await performSubmit(unresolved, generation: generation) }
    }
    func setConsent(accepted: Bool) {
        guard let snapshot else { return }
        guard !accepted || snapshot.supportsSharingConsent else {
            message = AIServiceError(code: "provider_changed").localizedDescription; onChange?(); return
        }
        if !accepted && busy { pause() }
        run { [self] generation in
            let consent = try await service.consent(accept: accepted, version: snapshot.consentVersion); try check(generation)
            guard !accepted || consent.consentVersion == snapshot.consentVersion else {
                self.snapshot?.consentAccepted = false
                throw AIServiceError(code: "provider_changed")
            }
            self.snapshot?.consentAccepted = consent.consentAccepted
            if !accepted {
                message = "Future sharing is stopped. Information already sent cannot be recalled. Saved chats remain readable."
                if unresolved != nil { try await recover(generation) }
            }
        }
    }
    /// Cancellation stops display work only. Reentry reconciles the server's pending request.
    func pause() { epoch += 1; task?.cancel(); task = nil; busy = false }
    func end() {
        pause(); ended = true; snapshot = nil; conversation = nil; selectedConversation = nil
        pages.reset(); unresolved = nil; additionalPending = []; creationID = nil; draft = ""; message = nil; primaryNotFound = false; needsDiamonds = false
        onChange?()
    }
}
