import Foundation

/// Owner-bound, in-memory recovery identifiers. Content is always fetched from the server.
@MainActor final class TripPlannerState {
    let service: TripServing
    private(set) var snapshot: TripBootstrap?
    private(set) var unresolved: [TripSubmission] = []
    private(set) var lastRequest: TripRequest?
    private(set) var message: String?
    private(set) var busy = false
    private(set) var ended = false
    private(set) var needsDiamonds = false
    var onChange: (() -> Void)?
    private var notFound: Set<UUID> = []
    private var epoch = 0
    var canGenerate: Bool { !ended && !busy && unresolved.isEmpty && snapshot?.supportsSharingConsent == true && snapshot?.providerReady == true && snapshot?.consentAccepted == true }
    var canRetryOriginal: Bool { !ended && !busy && unresolved.count == 1 && unresolved.first.map { notFound.contains($0.id) } == true && snapshot?.supportsSharingConsent == true && snapshot?.providerReady == true && snapshot?.consentAccepted == true }
    init(service: TripServing) { self.service = service }
    private func check(_ generation: Int) throws { if ended || epoch != generation || Task.isCancelled { throw CancellationError() } }
    private func show(_ error: Error) {
        let code = TripServiceError.code(error); needsDiamonds = code == "insufficient_diamonds"
        message = TripServiceError(code: code).localizedDescription
    }
    private func run(_ operation: (Int) async throws -> Void) async {
        guard !ended, !busy else { return }
        epoch += 1; let generation = epoch; busy = true; message = nil; needsDiamonds = false; onChange?()
        do { try await operation(generation) } catch { if !ended && epoch == generation && !Task.isCancelled { show(error) } }
        if !ended && epoch == generation && !Task.isCancelled { busy = false; onChange?() }
    }
    private func remember(_ request: TripRequest) throws {
        guard request.status == .pending, let draft = request.draft, draft.isValid else { throw AccountError.invalidResponse }
        let value = TripSubmission(id: request.requestID, draft: draft.normalized)
        if let existing = unresolved.first(where: { $0.id == value.id }) {
            guard existing == value else { throw TripServiceError(code: "request_conflict") }
        } else { unresolved.append(value) }
    }
    private func apply(_ result: TripResult, to value: TripSubmission) throws {
        let request = result.request
        guard request.requestID == value.id, request.draft == nil || request.draft?.normalized == value.draft else { throw TripServiceError(code: "request_conflict") }
        snapshot?.wallet = result.wallet; lastRequest = request
        notFound.remove(value.id)
        if request.status == .pending { try remember(request); message = "Your trip is being prepared. Check status for free; don't generate it again." }
        else {
            unresolved.removeAll { $0.id == value.id }
            if request.status == .failed { message = TripServiceError(code: request.errorCode ?? "generation_failed").localizedDescription }
            else if request.deleted { message = "This trip was deleted. The original generation request cannot recreate it." }
            else { message = "Your trip is saved in My Trips. Viewing and editing are free." }
        }
    }
    private func recover(_ generation: Int) async throws {
        for value in unresolved {
            do { let result = try await service.status(requestID: value.id); try check(generation); try apply(result, to: value) }
            catch {
                try check(generation)
                if TripServiceError.code(error) == "not_found" {
                    notFound.insert(value.id); message = "The original request isn't confirmed. Retry that same request when available; no new request ID will be created."
                } else { throw error }
            }
        }
    }
    func refresh() async {
        await run { generation in
            let boot = try await service.bootstrap(); try check(generation); snapshot = boot
            if let pending = boot.pendingRequest { try remember(pending) }
            try await recover(generation)
        }
    }
    private func perform(_ value: TripSubmission, generation: Int, retainingOriginal: Bool = false) async throws {
        do { let result = try await service.generate(value); try check(generation); try apply(result, to: value) }
        catch {
            try check(generation)
            let code = TripServiceError.code(error)
            if ["insufficient_diamonds", "consent_required", "provider_unavailable", "invalid_request", "request_in_progress"].contains(code) {
                // A rejection of a retry says nothing about a delayed original
                // send. Keep its identity until an observed terminal result.
                if !retainingOriginal { unresolved.removeAll { $0.id == value.id }; notFound.remove(value.id) }
                if code == "consent_required" { snapshot?.consentAccepted = false }
                show(error)
                if code == "request_in_progress" {
                    let boot = try await service.bootstrap(); try check(generation); snapshot = boot
                    if let pending = boot.pendingRequest { try remember(pending) }
                }
            } else {
                show(error)
                // The original draft and ID survive a timed-out send or save.
                try await recover(generation)
            }
        }
    }
    func generate(_ draft: TripDraft) async {
        guard draft.isValid else { show(TripServiceError(code: "invalid_request")); onChange?(); return }
        guard canGenerate else { return }
        await run { generation in
            let value = TripSubmission(id: UUID(), draft: draft.normalized)
            unresolved.append(value); lastRequest = nil; onChange?()
            try await perform(value, generation: generation)
        }
    }
    func checkStatus() async { guard !unresolved.isEmpty else { return }; await run { generation in try await recover(generation) } }
    func retryOriginal() async {
        guard canRetryOriginal, let value = unresolved.first else { return }
        await run { generation in notFound.remove(value.id); try await perform(value, generation: generation, retainingOriginal: true) }
    }
    func setConsent(_ accepted: Bool) async {
        guard let boot = snapshot else { return }
        guard !accepted || boot.supportsSharingConsent else { show(TripServiceError(code: "provider_changed")); onChange?(); return }
        await run { generation in
            let consent = try await service.consent(accept: accepted, version: boot.consentVersion); try check(generation)
            guard !accepted || consent.consentVersion == boot.consentVersion else { snapshot?.consentAccepted = false; throw TripServiceError(code: "provider_changed") }
            snapshot?.consentAccepted = consent.consentAccepted
            if !accepted { message = "Future AI sharing is stopped. Saved trips remain readable. Information already sent cannot be recalled."; try await recover(generation) }
        }
    }
    func pause() { epoch += 1; busy = false; snapshot = nil; lastRequest = nil; message = nil; needsDiamonds = false; onChange?() }
    func end() { pause(); ended = true; unresolved = []; notFound = []; onChange?(); onChange = nil }
}

@MainActor final class TripDetailState {
    let service: TripServing
    let tripID: UUID
    private(set) var trip: TripValue?
    private(set) var pendingEdit: TripEdit?
    private(set) var message: String?
    private(set) var busy = false
    private(set) var ended = false
    private(set) var deleted = false
    private(set) var deletionPending = false
    private(set) var lastSavedOperationID: UUID?
    var onChange: (() -> Void)?
    private var epoch = 0
    init(service: TripServing, tripID: UUID, initial: TripValue? = nil) {
        self.service = service; self.tripID = tripID
        if let initial, initial.id == tripID, initial.document.isValid(dayCount: initial.dayCount) { trip = initial }
    }
    private func check(_ generation: Int) throws { if ended || epoch != generation || Task.isCancelled { throw CancellationError() } }
    private func run(_ operation: (Int) async throws -> Void) async {
        guard !ended, !busy, !deleted else { return }
        epoch += 1; let generation = epoch; busy = true; message = nil; onChange?()
        do { try await operation(generation) }
        catch { if !ended && epoch == generation && !Task.isCancelled { message = TripServiceError(code: TripServiceError.code(error)).localizedDescription } }
        if !ended && epoch == generation && !Task.isCancelled { busy = false; onChange?() }
    }
    private func accept(_ value: TripValue) throws {
        guard value.id == tripID, value.document.isValid(dayCount: value.dayCount), value.revision > 0 else { throw AccountError.invalidResponse }
        trip = value
    }
    private func performSave(_ generation: Int) async throws {
        guard let edit = pendingEdit else { return }
        do { let value = try await service.update(edit); try check(generation); try accept(value); lastSavedOperationID = edit.operationID; pendingEdit = nil; message = "Saved. Editing is free." }
        catch {
            try check(generation)
            if ["revision_conflict", "edit_conflict", "invalid_request", "not_found"].contains(TripServiceError.code(error)) { pendingEdit = nil; trip = nil }
            throw error
        }
    }
    func load() async {
        await run { generation in
            if deletionPending { try await service.delete(id: tripID); try check(generation); deleted = true; deletionPending = false; trip = nil; pendingEdit = nil; return }
            if pendingEdit != nil { try await performSave(generation) }
            let value = try await service.trip(id: tripID); try check(generation); try accept(value)
        }
    }
    func save(_ document: TripDocument) async {
        guard let trip, pendingEdit == nil, !deletionPending else { return }
        guard document.isValid(dayCount: trip.dayCount) else { message = TripServiceError(code: "invalid_request").localizedDescription; onChange?(); return }
        await run { generation in
            pendingEdit = TripEdit(operationID: UUID(), tripID: tripID, revision: trip.revision, document: document)
            try await performSave(generation)
        }
    }
    func retrySave() async { guard pendingEdit != nil else { return }; await run { generation in try await performSave(generation) } }
    func delete() async {
        await run { generation in
            deletionPending = true
            try await service.delete(id: tripID); try check(generation)
            deleted = true; deletionPending = false; trip = nil; pendingEdit = nil
        }
    }
    func pause() { epoch += 1; busy = false; trip = nil; message = nil; onChange?() }
    func end() { pause(); ended = true; pendingEdit = nil; deletionPending = false; lastSavedOperationID = nil; onChange?(); onChange = nil }
}
