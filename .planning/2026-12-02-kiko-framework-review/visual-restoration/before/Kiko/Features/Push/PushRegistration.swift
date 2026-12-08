import Foundation

/// All state is process memory. Each suspension is fenced by identity, generation and token epoch.
@MainActor
final class PushRegistration {
    private(set) var userID: UUID?
    private var service: PushServing?
    private var generation = UUID()
    private var tokenEpoch = UUID()
    private var token: String?
    private var environment: PushEnvironment?
    private var attempt: PushAttempt?
    private var challenge: PushChallenge?
    private var receipt: UUID?
    private var operation = UUID()
    private(set) var registered = false
    private(set) var configured: Bool?
    private(set) var failed = false
    var onChange: (() -> Void)?
    func attach(userID: UUID?, service: PushServing?) {
        guard self.userID != userID else { return }
        end(); self.userID = userID; self.service = service
    }
    func end() {
        let old = service; let capability = attempt?.detachToken
        generation = UUID(); tokenEpoch = UUID(); operation = UUID(); userID = nil; service = nil
        token = nil; environment = nil; attempt = nil; challenge = nil; receipt = nil; registered = false; configured = nil; failed = false
        if let old, let capability { Task { await old.detach(capability) } }
        onChange?()
    }
    /// APNs callbacks invalidate an older token synchronously, before permission-read awaits.
    func updateToken(_ data: Data?) {
        let next = data.flatMap(PushAttempt.token)
        guard next != token else { return }
        let oldService = service; let cap = attempt?.detachToken
        token = next; tokenEpoch = UUID(); operation = UUID()
        attempt = nil; challenge = nil; receipt = nil; registered = false
        if let oldService, let cap { Task { await oldService.detach(cap) } }
        onChange?()
    }
    func reconcile(permission: PushPermission, token data: Data?, environment env: PushEnvironment?) async {
        guard let service, let userID, let env else { registered = false; failed = true; onChange?(); return }
        let next = data.flatMap(PushAttempt.token)
        if token != next || environment != env || permission != .allowed {
            let old = attempt?.detachToken
            tokenEpoch = UUID(); token = next; environment = env; attempt = nil; challenge = nil; receipt = nil; registered = false
            if let old { Task { await service.detach(old) } }
        }
        let epoch = tokenEpoch, gen = generation, op = UUID(); operation = op
        func current() -> Bool { self.generation == gen && self.userID == userID && self.tokenEpoch == epoch && self.operation == op && !Task.isCancelled }
        defer { if current() { onChange?() } }
        func cleanupIfObsolete(_ cap: String) {
            // A concurrent retry of the SAME immutable attempt owns the same capability.
            guard self.generation != gen || self.userID != userID || self.tokenEpoch != epoch || self.attempt?.detachToken != cap else { return }
            Task { await service.detach(cap) }
        }
        var sentCapability: String?
        do {
            let status = try await service.status(environment: env)
            guard current() else { return }; configured = status.configured; failed = false
            guard permission == .allowed else {
                registered = false
                if permission == .denied, let id = status.registrationID {
                    guard current() else { return }
                    try await service.unregister(id, allowRequest: current)
                    guard current() else { return }
                }
                return
            }
            guard status.configured, let next else { registered = false; failed = true; return }
            if receipt != nil, status.registrationID == receipt { registered = true; return }
            if attempt == nil { attempt = try PushAttempt.make(token: next, environment: env) }
            guard let frozen = attempt else { return }
            if challenge == nil {
                let value = try await service.prepare(frozen)
                guard current() else { return }; challenge = value
            }
            guard current(), let prepared = challenge else { return }
            // Keep an uncertain request immutable for retry, including capability and challenge.
            sentCapability = frozen.detachToken
            let id = try await service.register(frozen, challenge: prepared, allowRequest: current)
            guard current() else { cleanupIfObsolete(frozen.detachToken); return }
            receipt = id; registered = true
        } catch {
            guard current() else {
                if let cap = sentCapability { cleanupIfObsolete(cap) }
                return
            }; registered = false; failed = true
            if case .server(let code, _, _) = error as? AccountError, code == "registration_conflict" {
                let cap = attempt?.detachToken; attempt = nil; challenge = nil; receipt = nil
                if let cap { Task { await service.detach(cap) } }
            }
        }
    }
}
